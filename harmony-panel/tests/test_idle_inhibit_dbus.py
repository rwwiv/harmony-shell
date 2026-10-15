"""Private-bus integration tests for idle_inhibit; never use a host D-Bus."""

import errno
import json
import os
import queue
import select
import shutil
import signal
import subprocess
import tempfile
import threading
import time
import unittest
from pathlib import Path


try:
    import gi

    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib
except (ImportError, ValueError):
    Gio = GLib = None


PANEL = Path(__file__).resolve().parents[1]
LOGIN = "org.freedesktop.login1"
MANAGER = LOGIN + ".Manager"
PATH = "/org/freedesktop/login1"
XML = """<node><interface name="org.freedesktop.login1.Manager">
<method name="Inhibit"><arg type="s" direction="in"/><arg type="s" direction="in"/>
<arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="h" direction="out"/>
</method></interface></node>"""


@unittest.skipUnless(Gio is not None and shutil.which("dbus-daemon"),
                     "PyGObject Gio and dbus-daemon are required")
class IdleInhibitPrivateBusTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="idle-inhibit-bus-", dir="/tmp/opencode")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.address = "unix:path=" + str(self.root / "bus")
        self.daemon = subprocess.Popen(
            ["dbus-daemon", "--session", "--nofork", "--print-address=1",
             "--address=" + self.address],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        )
        self.addCleanup(self.cleanup)
        self.assertTrue(select.select([self.daemon.stdout], [], [], 3)[0],
                        "Private bus did not start")
        address = self.daemon.stdout.readline().strip()
        self.assertTrue(address.startswith(self.address + ",guid="), address)
        self.address = address
        self.loop = GLib.MainLoop()
        self.thread = threading.Thread(target=self.loop.run, daemon=True)
        self.thread.start()
        flags = (Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT
                 | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION)
        self.connection = Gio.DBusConnection.new_for_address_sync(self.address, flags, None, None)
        self.connection.set_exit_on_close(False)
        interface = Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0]
        self.registration = self.connection.register_object(PATH, interface, self.inhibit, None, None)
        self.requests = []
        self.message_flags = []
        self.lock_write = None
        self.processes = []
        self.readers = []
        self.name_call("RequestName", "(su)", (LOGIN, 0))

    def name_call(self, method, signature, values):
        return self.connection.call_sync(
            "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", method,
            GLib.Variant(signature, values), None, Gio.DBusCallFlags.NO_AUTO_START, 2000, None,
        )

    def inhibit(self, connection, sender, path, interface, method, parameters, invocation):
        self.requests.append(parameters.unpack())
        self.message_flags.append(invocation.get_message().get_flags())
        read_fd, self.lock_write = os.pipe()
        fd_list = Gio.UnixFDList.new()
        try:
            index = fd_list.append(read_fd)
            invocation.return_value_with_unix_fd_list(GLib.Variant("(h)", (index,)), fd_list)
        finally:
            os.close(read_fd)

    def start_helper(self):
        process = subprocess.Popen(
            ["python3", "-B", str(PANEL / "idle_inhibit.py")],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            env={"PATH": os.environ.get("PATH", "/usr/bin"), "DBUS_SYSTEM_BUS_ADDRESS": self.address},
        )
        self.processes.append(process)
        events = queue.Queue()
        reader = threading.Thread(target=lambda: [events.put(line) for line in process.stdout], daemon=True)
        reader.start()
        self.readers.append(reader)
        return process, events, reader

    def active_helper(self):
        process, events, reader = self.start_helper()
        try:
            line = events.get(timeout=5)
        except queue.Empty:
            process.kill()
            process.wait(timeout=3)
            self.fail("helper did not acquire private logind lock: " + process.stderr.read())
        self.assertEqual(json.loads(line), {"version": 1, "active": True})
        deadline = time.monotonic() + 2
        while not self.requests and time.monotonic() < deadline:
            time.sleep(0.01)
        self.assertEqual(self.requests, [("idle", "Harmony", "Keep awake enabled", "block")])
        self.assertTrue(all(flag & Gio.DBusMessageFlags.NO_AUTO_START for flag in self.message_flags))
        return process, reader

    def assert_lock_held(self):
        self.assertIsNotNone(self.lock_write)
        os.write(self.lock_write, b"x")

    def assert_lock_released(self):
        deadline = time.monotonic() + 3
        while time.monotonic() < deadline:
            try:
                os.write(self.lock_write, b"x")
            except OSError as error:
                if error.errno == errno.EPIPE:
                    return
                raise
            time.sleep(0.02)
        self.fail("inhibitor did not close transferred lock FD")

    def test_eof_releases_real_transferred_lock_fd(self):
        process, reader = self.active_helper()
        self.assert_lock_held()
        process.stdin.close()
        self.assertEqual(process.wait(timeout=4), 0)
        reader.join(timeout=1)
        self.assert_lock_released()

    def test_sigterm_releases_real_transferred_lock_fd(self):
        process, reader = self.active_helper()
        self.assert_lock_held()
        process.send_signal(signal.SIGTERM)
        self.assertEqual(process.wait(timeout=4), 0)
        reader.join(timeout=1)
        self.assert_lock_released()

    def test_logind_owner_disappearance_fails_and_releases_lock(self):
        process, reader = self.active_helper()
        self.assert_lock_held()
        self.name_call("ReleaseName", "(s)", (LOGIN,))
        self.assertEqual(process.wait(timeout=4), 1)
        reader.join(timeout=1)
        self.assertIn("owner changed", process.stderr.read())
        self.assert_lock_released()

    def cleanup(self):
        for process in getattr(self, "processes", []):
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait(timeout=3)
            for reader in getattr(self, "readers", []):
                reader.join(timeout=2)
            for stream in (process.stdin, process.stdout, process.stderr):
                if stream and not stream.closed:
                    stream.close()
        if getattr(self, "lock_write", None) is not None:
            os.close(self.lock_write)
            self.lock_write = None
        if hasattr(self, "connection") and not self.connection.is_closed():
            self.connection.unregister_object(self.registration)
            self.connection.close_sync(None)
        if hasattr(self, "loop"):
            self.loop.quit()
        if hasattr(self, "thread"):
            self.thread.join(timeout=2)
        if hasattr(self, "daemon"):
            if self.daemon.poll() is None:
                self.daemon.terminate()
            self.daemon.wait(timeout=3)
            self.daemon.stdout.close()
            self.daemon.stderr.close()


if __name__ == "__main__":
    unittest.main()
