"""Desired-state behavior and private-bus lifecycle; never contact desktop services."""

import importlib.util
import json
import os
from pathlib import Path
import queue
import subprocess
import tempfile
import threading
import time
import unittest
from unittest.mock import Mock

PANEL = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("toggle_monitor", PANEL / "toggle_monitor.py")
bridge = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bridge)


class MetadataTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="dnd-metadata-", dir="/tmp/opencode")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.fake = self.root / "pw-metadata"
        self.fake.write_text("#!/usr/bin/python3\nimport json,pathlib,sys,time\n"
                             "p=pathlib.Path(__file__).parent\n"
                             "(p/'calls').write_text(json.dumps(sys.argv[1:]))\n"
                             "time.sleep(float((p/'delay').read_text()) if (p/'delay').exists() else 0)\n"
                             "print((p/'output').read_text() if (p/'output').exists() else '')\n"
                             "print('fixture failure',file=sys.stderr)\n"
                             "sys.exit(1 if (p/'fail').exists() else 0)\n")
        self.fake.chmod(0o700)

    def run_helper(self, *args):
        return subprocess.run([os.sys.executable, "-B", str(PANEL / "toggle_monitor.py"), *args],
                              env=os.environ | {"PATH": str(self.root)}, capture_output=True,
                              text=True, timeout=5)

    def test_dnd_metadata_get_reports_true_only_for_the_string_true(self):
        for key, value, expected in [("dnd-mode", "true", True), ("dnd-mode", "false", False),
                                     ("dnd-mode", "yes", False), ("other", "true", False),
                                     (None, None, False)]:
            (self.root / "output").write_text(
                f"update: id:0 key:'{key}' value:'{value}' type:'(null)'" if key else 'Found "default" metadata')
            result = self.run_helper("dnd-metadata", "get")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(json.loads(result.stdout), {"enabled": expected})

    def test_dnd_metadata_get_failure_exits_1_with_stderr_and_no_json(self):
        for failure in ["fail", "delay", "missing"]:
            with self.subTest(failure=failure):
                if failure == "missing":
                    self.fake.unlink()
                else:
                    (self.root / failure).write_text("4" if failure == "delay" else "")
                result = self.run_helper("dnd-metadata", "get")
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stdout, "")
                self.assertIn("pw-metadata:", result.stderr)
                if failure != "missing":
                    (self.root / failure).unlink()

    def test_dnd_metadata_set_runs_the_exact_argv(self):
        for value in ["true", "false"]:
            result = self.run_helper("dnd-metadata", "set", value)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(json.loads((self.root / "calls").read_text()),
                             ["-n", "default", "0", "dnd-mode", value])
        (self.root / "fail").touch()
        result = self.run_helper("dnd-metadata", "set", "true")
        self.assertEqual(result.returncode, 1)
        self.assertIn("pw-metadata: fixture failure", result.stderr)

    def test_dnd_metadata_rejects_other_arguments_before_running_anything(self):
        for args in [("dnd-metadata", "set", "maybe"), ("dnd-metadata", "get", "extra"),
                     ("dnd-metadata",), ("set",), ()]:
            result = self.run_helper(*args)
            self.assertEqual(result.returncode, 2)
            self.assertEqual(result.stderr.strip(), "Usage: toggle_monitor.py dnd|idle | dnd-metadata get | dnd-metadata set true|false")
            self.assertFalse((self.root / "calls").exists())


class BackendTests(unittest.TestCase):
    def test_dnd_preserves_other_modes_and_sets_desired_state_idempotently(self):
        modes = ["default", "presentation", "not-do-not-disturb"]
        writes, metadata = [], []

        def call(path, interface, method, signature=None, args=()):
            if method == "ListModes":
                return (modes.copy(),)
            self.assertEqual(method, "SetModes")
            modes[:] = args[0]
            writes.append(modes.copy())
            return ()

        backend = bridge.Backend("dnd", call, Mock(), metadata.append)
        self.assertEqual(backend.collect(), (False, "", ""))
        self.assertEqual(metadata, [])
        self.assertEqual(backend.collect(True), (True, "", ""))
        self.assertEqual(backend.collect(True), (True, "", ""))
        self.assertEqual(len(writes), 1)
        self.assertEqual(backend.collect(False), (False, "", ""))
        self.assertEqual(modes, ["default", "presentation", "not-do-not-disturb"])
        self.assertEqual(metadata, [True, True, False])

    def test_dnd_metadata_failure_keeps_confirmed_mako_state(self):
        backend = bridge.Backend("dnd", Mock(return_value=([bridge.MODE],)), Mock(),
                                 Mock(side_effect=subprocess.TimeoutExpired("pw-metadata", 3)))
        enabled, status, error = backend.collect(True)
        self.assertTrue(enabled)
        self.assertEqual(status, "")
        self.assertIn("metadata sync failed", error)

    def test_read_failure_and_malformed_modes_block_writes(self):
        for value in [None, "do-not-disturb", [12]]:
            call = Mock(return_value=(value,))
            metadata = Mock()
            backend = bridge.Backend("dnd", call, Mock(), metadata)
            enabled, status, action = backend.collect(True)
            self.assertIsNone(enabled)
            self.assertTrue(status)
            self.assertTrue(action)
            self.assertTrue(all(c.args[2] == "ListModes" for c in call.call_args_list))
            metadata.assert_not_called()

    def test_failed_set_reads_back_partial_success_and_syncs_actual_state(self):
        call = Mock(side_effect=[([],), ([],), RuntimeError("reply lost"), ([bridge.MODE],)])
        metadata = Mock()
        result = bridge.Backend("dnd", call, Mock(), metadata).collect(True)
        self.assertTrue(result[0])
        self.assertIn("reply lost", result[2])
        metadata.assert_called_once_with(True)

    def test_unconfirmed_dnd_syncs_actual_state_not_requested_state(self):
        call = Mock(side_effect=[([],), ([],), (), ([],)])
        metadata = Mock()
        result = bridge.Backend("dnd", call, Mock(), metadata).collect(True)
        self.assertFalse(result[0])
        self.assertIn("not confirmed", result[2])
        metadata.assert_called_once_with(False)

    def test_idle_subscribes_once_and_waits_for_job_before_readback(self):
        active = "active"
        methods = []

        def call(path, interface, method, signature=None, args=()):
            nonlocal active
            methods.append(method)
            if method == "Subscribe":
                return ()
            if method == "GetUnit":
                return ("/unit",)
            if method == "GetAll":
                return ({"LoadState": "loaded", "ActiveState": active},)
            self.assertIn(method, ("StopUnit", "StartUnit"))
            self.assertEqual(args, ("hypridle.service", "replace"))
            active = "deactivating" if method == "StopUnit" else "activating"
            return ("/job/1",)

        def wait(job):
            nonlocal active
            self.assertEqual(job, "/job/1")
            active = "inactive" if active == "deactivating" else "active"

        backend = bridge.Backend("idle", call, wait)
        self.assertEqual(backend.collect(True), (True, "", ""))
        self.assertEqual(backend.collect(True), (True, "", ""))
        self.assertEqual(backend.collect(False), (False, "", ""))
        self.assertEqual(methods.count("Subscribe"), 1)
        self.assertEqual(methods.count("StopUnit"), 1)
        self.assertEqual(methods.count("StartUnit"), 1)

    def test_idle_unknown_states_block_start_and_stop(self):
        for load, active in [("not-found", "inactive"), ("loaded", "failed"),
                             ("loaded", "activating"), ("loaded", "deactivating")]:
            call = Mock(side_effect=[(), ("/unit",), ({"LoadState": load, "ActiveState": active},),
                                     ("/unit",), ({"LoadState": load, "ActiveState": active},)])
            result = bridge.Backend("idle", call, Mock()).collect(True)
            self.assertIsNone(result[0])
            self.assertTrue(result[2])
            self.assertNotIn("StopUnit", [c.args[2] for c in call.call_args_list])

    def test_metadata_command_is_bounded_and_has_no_shell_or_waybar(self):
        from unittest.mock import patch
        with patch.object(bridge.subprocess, "run") as run:
            bridge.sync_metadata(False)
        self.assertEqual(run.call_args.args[0],
                         ["pw-metadata", "-n", "default", "0", "dnd-mode", "false"])
        self.assertEqual(run.call_args.kwargs["timeout"], 3)
        self.assertTrue(run.call_args.kwargs["check"])

    def test_metadata_failure_surfaces_process_stderr(self):
        from unittest.mock import patch
        failure = subprocess.CalledProcessError(1, "pw-metadata", stderr=b"connection refused")
        with patch.object(bridge.subprocess, "run", side_effect=failure):
            with self.assertRaisesRegex(RuntimeError, "pw-metadata: connection refused"):
                bridge.sync_metadata(True)


XML = """<node>
<interface name="fr.emersion.Mako">
 <method name="ListModes"><arg type="as" direction="out"/></method>
 <method name="SetModes"><arg type="as" direction="in"/></method>
</interface>
<interface name="org.freedesktop.systemd1.Manager">
 <method name="Subscribe"/>
 <method name="GetUnit"><arg type="s" direction="in"/><arg type="o" direction="out"/></method>
 <method name="StopUnit"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="o" direction="out"/></method>
 <method name="StartUnit"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="o" direction="out"/></method>
 <signal name="JobRemoved"><arg type="u"/><arg type="o"/><arg type="s"/><arg type="s"/></signal>
 <signal name="UnitNew"><arg type="s"/><arg type="o"/></signal>
 <signal name="UnitRemoved"><arg type="s"/><arg type="o"/></signal>
</interface>
<interface name="org.freedesktop.DBus.Properties">
 <method name="GetAll"><arg type="s" direction="in"/><arg type="a{sv}" direction="out"/></method>
 <signal name="PropertiesChanged"><arg type="s"/><arg type="a{sv}"/><arg type="as"/></signal>
</interface>
</node>"""


class PrivateBusTests(unittest.TestCase):
    def setUp(self):
        import gi
        gi.require_version("Gio", "2.0")
        from gi.repository import Gio, GLib
        self.gio, self.glib = Gio, GLib
        self.temp = tempfile.TemporaryDirectory(prefix="toggle-bus-", dir="/tmp/opencode")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.address = "unix:path=" + str(self.root / "bus")
        self.daemon = None
        self.connection = None
        self.processes = []
        self.connections = []
        self.addCleanup(self.cleanup)
        self.start_bus()
        self.loop = GLib.MainLoop()
        self.thread = threading.Thread(target=self.loop.run)
        self.thread.start()
        self.modes = ["default", "presentation"]
        self.active = "active"
        self.calls = []
        self.flags = []
        self.job_result = "done"
        self.fail_set = False
        self.subscribe_error = ""
        self.hold_jobs = False
        self.hold_reads = False
        self.held = []
        metadata = self.root / "pw-metadata"
        metadata.write_text("#!/usr/bin/python3\nimport pathlib,sys\np=pathlib.Path(__file__).parent\n"
                            "(p/'metadata').write_text(sys.argv[-1])\n"
                            "sys.exit(1 if (p/'fail-metadata').exists() else 0)\n")
        metadata.chmod(0o700)
        self.service()

    def start_bus(self):
        self.daemon = subprocess.Popen(
            ["dbus-daemon", "--session", "--nofork", "--print-address=1", "--address=" + self.address],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        # Read readiness without relying on socket creation timing.
        address = self.daemon.stdout.readline().strip()
        self.assertTrue(address.startswith(self.address), address)

    def service(self):
        Gio, GLib = self.gio, self.glib
        self.connection = Gio.DBusConnection.new_for_address_sync(
            self.address, Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT |
            Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None)
        self.connection.set_exit_on_close(False)
        self.connections.append(self.connection)
        infos = Gio.DBusNodeInfo.new_for_xml(XML).interfaces
        for path, index in [(bridge.MAKO_PATH, 0), (bridge.SYSTEMD_PATH, 1),
                            (bridge.SYSTEMD_PATH + "/unit/hypridle_2eservice", 2)]:
            self.connection.register_object(path, infos[index], self.method, None, None)
        for name in ("org.freedesktop.Notifications", bridge.SYSTEMD):
            self.name_call("RequestName", "(su)", (name, 0))

    def name_call(self, method, signature, values):
        return self.connection.call_sync(bridge.DBUS, "/org/freedesktop/DBus", bridge.DBUS,
            method, self.glib.Variant(signature, values), None,
            self.gio.DBusCallFlags.NO_AUTO_START, 2000, None)

    def method(self, connection, sender, path, interface, method, parameters, invocation):
        GLib = self.glib
        self.calls.append(method)
        self.flags.append(invocation.get_message().get_flags())
        if method == "ListModes":
            if self.hold_reads:
                self.held.append(invocation)
                return
            value = GLib.Variant("(as)", (self.modes,))
        elif method == "SetModes":
            self.modes = parameters.unpack()[0]
            self.changed("dnd")
            if self.fail_set:
                invocation.return_dbus_error("test.Failed", "write reply failed")
                return
            value = GLib.Variant("()", ())
        elif method == "Subscribe":
            if self.subscribe_error:
                invocation.return_dbus_error(self.subscribe_error, "subscription rejected")
                return
            value = GLib.Variant("()", ())
        elif method == "GetUnit":
            value = GLib.Variant("(o)", (bridge.SYSTEMD_PATH + "/unit/hypridle_2eservice",))
        elif method == "GetAll":
            value = GLib.Variant("(a{sv})", ({"LoadState": GLib.Variant("s", "loaded"),
                "ActiveState": GLib.Variant("s", self.active)},))
        else:
            self.active = "inactive" if method == "StopUnit" else "active"
            job = bridge.SYSTEMD_PATH + "/job/1"
            # Deliberately emit before replying: exercise the completion race.
            if not self.hold_jobs:
                connection.emit_signal(None, bridge.SYSTEMD_PATH, bridge.MANAGER, "JobRemoved",
                    GLib.Variant("(uoss)", (1, job, bridge.SERVICE, self.job_result)))
            self.changed("idle")
            value = GLib.Variant("(o)", (job,))
        invocation.return_value(value)

    def changed(self, kind):
        path = bridge.MAKO_PATH if kind == "dnd" else bridge.SYSTEMD_PATH + "/unit/hypridle_2eservice"
        self.connection.emit_signal(None, path, bridge.PROPERTIES, "PropertiesChanged",
            self.glib.Variant("(sa{sv}as)", (bridge.MAKO if kind == "dnd" else bridge.UNIT,
                {}, ["Modes"] if kind == "dnd" else ["ActiveState"])))

    def monitor(self, kind):
        process = subprocess.Popen(["python3", "-B", str(PANEL / "toggle_monitor.py"), kind],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            env=os.environ | {"DBUS_SESSION_BUS_ADDRESS": self.address,
                              "PATH": str(self.root) + ":/usr/bin"})
        events = queue.Queue()
        reader = threading.Thread(target=lambda: [events.put(json.loads(line)) for line in process.stdout])
        reader.start()
        self.processes.append((process, reader))
        return process, events

    def expect(self, process, events, predicate, timeout=8):
        deadline = time.monotonic() + timeout
        seen = []
        while time.monotonic() < deadline:
            try:
                value = events.get(timeout=0.1)
            except queue.Empty:
                if process.poll() is not None:
                    self.fail("Bridge exited: " + process.stderr.read())
                continue
            seen.append(value)
            if predicate(value):
                return value
        self.fail("Expected snapshot missing: " + repr(seen))

    def ready(self, process, events, enabled):
        return self.expect(process, events, lambda v: v["enabled"] is enabled and not v["busy"])

    def request(self, process, desired):
        process.stdin.write(json.dumps({"enabled": desired}) + "\n")
        process.stdin.flush()

    def test_dnd_events_actions_partial_failure_persistence_and_retry(self):
        process, events = self.monitor("dnd")
        self.ready(process, events, False)
        self.assertFalse((self.root / "metadata").exists())
        count = self.calls.count("ListModes")
        time.sleep(0.15)
        self.assertEqual(self.calls.count("ListModes"), count)
        self.modes.append(bridge.MODE)
        self.changed("dnd")
        self.ready(process, events, True)
        self.assertFalse((self.root / "metadata").exists())
        (self.root / "fail-metadata").touch()
        self.request(process, False)
        failed = self.expect(process, events, lambda v: not v["busy"] and bool(v["actionError"]))
        self.assertFalse(failed["enabled"])
        self.assertEqual(self.modes, ["default", "presentation"])
        self.assertIn("metadata", failed["actionError"])
        self.changed("dnd")
        self.assertEqual(self.ready(process, events, False)["actionError"], failed["actionError"])
        (self.root / "fail-metadata").unlink()
        self.request(process, True)
        self.expect(process, events, lambda v: v["busy"])
        recovered = self.ready(process, events, True)
        self.assertEqual(recovered["actionError"], "")
        self.assertEqual((self.root / "metadata").read_text(), "true")

    def test_idle_already_subscribed_still_reads_and_observes_status(self):
        self.subscribe_error = bridge.SYSTEMD + ".AlreadySubscribed"
        process, events = self.monitor("idle")
        result = self.ready(process, events, False)
        self.assertEqual(result["error"], "")
        self.active = "inactive"
        self.changed("idle")
        result = self.ready(process, events, True)
        self.assertEqual(result["error"], "")
        self.assertEqual(self.calls.count("Subscribe"), 1)
        self.assertGreaterEqual(self.calls.count("GetAll"), 2)
        self.assertNotIn("StopUnit", self.calls)
        self.assertNotIn("StartUnit", self.calls)

    def test_idle_other_subscription_errors_remain_visible_and_block_reads(self):
        self.subscribe_error = "org.freedesktop.DBus.Error.AccessDenied"
        process, events = self.monitor("idle")
        result = self.expect(process, events, lambda v: self.subscribe_error in v["error"])
        self.assertIsNone(result["enabled"])
        self.assertNotIn("GetUnit", self.calls)
        self.assertNotIn("GetAll", self.calls)

    def test_idle_job_signals_both_directions_and_failed_jobs(self):
        process, events = self.monitor("idle")
        self.ready(process, events, False)
        self.request(process, True)
        self.ready(process, events, True)
        self.assertEqual(self.calls.count("Subscribe"), 1)
        self.assertEqual(self.calls.count("StopUnit"), 1)
        self.job_result = "failed"
        self.request(process, False)
        result = self.expect(process, events, lambda v: not v["busy"] and bool(v["actionError"]))
        self.assertFalse(result["enabled"])
        self.assertIn("job failed", result["actionError"])
        self.active = "failed"
        self.changed("idle")
        result = self.ready(process, events, None)
        self.assertTrue(result["error"])
        self.active = "active"
        self.changed("idle")
        self.ready(process, events, False)
        self.assertFalse((self.root / "metadata").exists())

    def test_owner_loss_unknown_then_new_owner_recovers_without_activation(self):
        process, events = self.monitor("dnd")
        self.ready(process, events, False)
        self.name_call("ReleaseName", "(s)", ("org.freedesktop.Notifications",))
        self.ready(process, events, None)
        self.request(process, True)
        result = self.expect(process, events, lambda v: bool(v["actionError"]))
        self.assertIn("unknown", result["actionError"])
        self.assertNotIn("SetModes", self.calls)
        self.name_call("RequestName", "(su)", ("org.freedesktop.Notifications", 0))
        self.ready(process, events, False)
        self.assertTrue(all(flags & self.gio.DBusMessageFlags.NO_AUTO_START for flags in self.flags))

    def test_owner_replacement_discards_inflight_results_and_does_not_replay_action(self):
        process, events = self.monitor("dnd")
        self.ready(process, events, False)
        self.hold_reads = True
        self.request(process, True)
        self.expect(process, events, lambda v: v["busy"])
        deadline = time.monotonic() + 2
        while not self.held and time.monotonic() < deadline:
            time.sleep(.01)
        self.assertTrue(self.held)
        self.name_call("ReleaseName", "(s)", ("org.freedesktop.Notifications",))
        result = self.ready(process, events, None)
        self.assertIn("disconnected", result["actionError"])
        self.hold_reads = False
        self.service()
        for invocation in self.held:
            invocation.return_value(self.glib.Variant("(as)", ([bridge.MODE],)))
        result = self.ready(process, events, False)
        self.assertIn("disconnected", result["actionError"])
        self.assertNotIn("SetModes", self.calls)
        self.assertFalse((self.root / "metadata").exists())

    def test_job_timeout_and_sigterm_while_waiting_are_bounded(self):
        process, events = self.monitor("idle")
        self.ready(process, events, False)
        self.hold_jobs = True
        self.request(process, True)
        result = self.expect(process, events, lambda v: not v["busy"] and bool(v["actionError"]), timeout=13)
        self.assertIn("timed out", result["actionError"])
        self.assertTrue(result["enabled"])
        self.request(process, False)
        self.expect(process, events, lambda v: v["busy"])
        process.terminate()
        self.assertEqual(process.wait(timeout=3), 0)

    def test_broken_stdout_terminates_and_releases_connection(self):
        process = subprocess.Popen(["python3", "-B", str(PANEL / "toggle_monitor.py"), "dnd"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            env=os.environ | {"DBUS_SESSION_BUS_ADDRESS": self.address})
        try:
            process.stdout.close()
            self.assertEqual(process.wait(timeout=3), 0)
        finally:
            if process.poll() is None:
                process.kill()
                process.wait(timeout=3)
            process.stdin.close()
            process.stderr.close()

    def test_bus_disconnect_reconnect_and_stdin_eof_cleanup(self):
        process, events = self.monitor("idle")
        self.ready(process, events, False)
        self.daemon.terminate()
        self.daemon.wait(timeout=3)
        self.daemon.stdout.close()
        self.daemon.stderr.close()
        self.ready(process, events, None)
        self.start_bus()
        self.service()
        self.ready(process, events, False)
        process.stdin.close()
        self.assertEqual(process.wait(timeout=4), 0)

    def test_method_timeout_recovers_and_malformed_input_keeps_process_alive(self):
        self.hold_reads = True
        process, events = self.monitor("dnd")
        self.expect(process, events, lambda v: "Timeout" in v["error"])
        self.hold_reads = False
        self.ready(process, events, False)
        process.stdin.write('{"enabled":"bad"}\n')
        process.stdin.flush()
        self.expect(process, events, lambda v: v["actionError"] == "Invalid bridge request")
        self.assertIsNone(process.poll())
        self.request(process, True)
        self.ready(process, events, True)

    def cleanup(self):
        for process, reader in self.processes:
            if process.poll() is None:
                process.terminate()
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=3)
            reader.join(timeout=2)
            if not process.stdin.closed:
                process.stdin.close()
            process.stdout.close()
            process.stderr.close()
        for connection in self.connections:
            if not connection.is_closed():
                connection.close_sync(None)
        if hasattr(self, "loop"):
            self.loop.quit()
            self.thread.join(timeout=2)
        if self.daemon is not None:
            if self.daemon.poll() is None:
                self.daemon.terminate()
            self.daemon.wait(timeout=3)
            self.daemon.stdout.close()
            self.daemon.stderr.close()


if __name__ == "__main__":
    unittest.main()
