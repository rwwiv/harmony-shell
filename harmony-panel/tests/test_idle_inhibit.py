"""Offline unit tests for the logind idle-inhibitor helper.

The helper is deliberately exercised with a fake Gio/GLib stack.  These tests
never ask for the system bus and use pipes only to model the lock FD that
logind would transfer.
"""

import contextlib
import errno
import importlib.util
import io
import os
import signal
import unittest
from pathlib import Path
from unittest.mock import patch


PANEL = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("idle_inhibit", PANEL / "idle_inhibit.py")
idle_inhibit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(idle_inhibit)


class Variant:
    def __init__(self, signature, value):
        self.signature = signature
        self.value = value

    def unpack(self):
        return self.value


class FakeLoop:
    def __init__(self):
        self.quit_calls = 0
        self.on_run = None

    def quit(self):
        self.quit_calls += 1

    def run(self):
        if self.on_run:
            self.on_run()


class FakeCancellable:
    def __init__(self):
        self.cancel_calls = 0

    def cancel(self):
        self.cancel_calls += 1


class FakeGLib:
    IO_IN = 1
    IO_HUP = 2
    IO_ERR = 4
    PRIORITY_DEFAULT = 0

    def __init__(self):
        self.loop = FakeLoop()
        self.watches = []
        self.signal_handlers = {}
        self.removed = []

    def MainLoop(self):
        return self.loop

    Variant = Variant

    class VariantType:
        @staticmethod
        def new(signature):
            return signature

    def io_add_watch(self, fd, conditions, callback):
        self.watches.append((fd, conditions, callback))
        return len(self.watches)

    def unix_signal_add(self, priority, signum, callback):
        self.signal_handlers[signum] = callback
        return 10 + len(self.signal_handlers)

    def timeout_add(self, milliseconds, callback):
        self.timeout = (milliseconds, callback)
        return 99

    class MainContext:
        @staticmethod
        def default():
            return FakeGLib.MainContext()

        @staticmethod
        def find_source_by_id(source):
            return None

    def source_remove(self, source):
        self.removed.append(source)


class FakeFDList:
    def __init__(self, fd):
        self.fd = fd
        self.indices = []

    def get(self, index):
        self.indices.append(index)
        return self.fd


class FakeBus:
    def __init__(self, fd=None, finish_error=None):
        self.fd_list = FakeFDList(fd) if fd is not None else None
        self.finish_error = finish_error
        self.calls = []
        self.closed_handler = None
        self.owner_changed_handler = None
        self.unsubscribed = []
        self.exit_on_close = []

    def set_exit_on_close(self, enabled):
        self.exit_on_close.append(enabled)

    def connect(self, name, callback):
        self.closed_handler = callback

    def signal_subscribe(self, *args):
        self.owner_changed_handler = args[-2]
        self.subscription_args = args
        return 17

    def call_with_unix_fd_list(self, *args):
        self.calls.append(args)
        self.acquire_callback = args[-2]

    def call_with_unix_fd_list_finish(self, result):
        if self.finish_error:
            raise self.finish_error
        return Variant("(h)", (0,)), self.fd_list

    def signal_unsubscribe(self, subscription):
        self.unsubscribed.append(subscription)


class FakeGio:
    class BusType:
        SYSTEM = "system"

    class DBusSignalFlags:
        NONE = "none"

    class DBusCallFlags:
        NO_AUTO_START = "no-auto-start"

    Cancellable = FakeCancellable

    def __init__(self, bus=None, connect_error=None):
        self.bus = bus
        self.connect_error = connect_error
        self.bus_get_calls = []

    def bus_get(self, bus_type, cancellable, callback, data):
        self.bus_get_calls.append((bus_type, cancellable, callback, data))

    def bus_get_finish(self, result):
        if self.connect_error:
            raise self.connect_error
        return self.bus


class InhibitorTests(unittest.TestCase):
    def make_inhibitor(self, *, fd=None, connect_error=None, finish_error=None):
        self.read_fd, self.write_fd = os.pipe() if fd is None else (fd, None)
        self.addCleanup(self.close_fds, self.read_fd, self.write_fd)
        self.glib = FakeGLib()
        self.bus = FakeBus(self.read_fd, finish_error)
        self.gio = FakeGio(self.bus, connect_error)
        return idle_inhibit.Inhibitor(self.gio, self.glib)

    @staticmethod
    def close_fds(*fds):
        for fd in fds:
            if fd is not None:
                try:
                    os.close(fd)
                except OSError:
                    pass

    def assert_lock_released(self):
        with self.assertRaises(OSError) as error:
            os.write(self.write_fd, b"x")
        self.assertEqual(error.exception.errno, errno.EPIPE)

    def acquire(self, inhibitor):
        inhibitor.connected(None, object(), None)
        self.bus.acquire_callback(self.bus, object(), None)

    def test_acquires_idle_block_lock_with_exact_logind_request(self):
        inhibitor = self.make_inhibitor()
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            self.acquire(inhibitor)

        call = self.bus.calls[0]
        self.assertEqual(call[:4], (idle_inhibit.LOGIN, idle_inhibit.PATH, idle_inhibit.MANAGER, "Inhibit"))
        self.assertEqual(call[4].signature, "(ssss)")
        self.assertEqual(call[4].unpack(), ("idle", "Harmony", "Keep awake enabled", "block"))
        self.assertEqual(call[6], self.gio.DBusCallFlags.NO_AUTO_START)
        self.assertEqual(call[7], idle_inhibit.CALL_TIMEOUT_MS)
        self.assertEqual(self.bus.fd_list.indices, [0])
        self.assertFalse(os.get_inheritable(self.read_fd))
        self.assertEqual(stdout.getvalue().strip(), '{"version": 1, "active": true}')

    def test_stdin_eof_releases_transferred_lock_fd(self):
        inhibitor = self.make_inhibitor()
        self.acquire(inhibitor)

        with patch.object(idle_inhibit.os, "read", return_value=b""):
            self.assertFalse(inhibitor.input_ready(None, self.glib.IO_IN))

        self.assertTrue(inhibitor.stopped)
        self.assert_lock_released()

    def test_sigterm_handler_releases_transferred_lock_fd(self):
        inhibitor = self.make_inhibitor()

        def terminate_after_acquiring():
            self.gio.bus_get_calls[0][2](None, object(), None)
            self.bus.acquire_callback(self.bus, object(), None)
            self.glib.signal_handlers[signal.SIGTERM]()

        self.glib.loop.on_run = terminate_after_acquiring
        self.assertEqual(inhibitor.run(), 0)
        self.assert_lock_released()

    def test_owner_change_and_bus_close_release_lock_and_fail(self):
        for event in ("owner changed", "bus closed"):
            with self.subTest(event=event):
                inhibitor = self.make_inhibitor()
                self.acquire(inhibitor)
                if event == "owner changed":
                    self.bus.owner_changed_handler()
                else:
                    self.bus.closed_handler()
                self.assertTrue(inhibitor.failed)
                self.assert_lock_released()

    def test_connection_acquisition_and_timeout_failures_are_reported(self):
        cases = [
            ("connection failure", {"connect_error": RuntimeError("no system bus")}, "connected", "no system bus"),
            ("acquisition failure", {"finish_error": RuntimeError("logind denied")}, "acquired", "logind denied"),
            ("acquisition timeout", {}, "deadline", "Timed out acquiring logind idle lock"),
        ]
        for name, kwargs, action, expected in cases:
            with self.subTest(name=name):
                inhibitor = self.make_inhibitor(**kwargs)
                stderr = io.StringIO()
                with contextlib.redirect_stderr(stderr):
                    if action == "connected":
                        inhibitor.connected(None, object(), None)
                    elif action == "acquired":
                        inhibitor.connected(None, object(), None)
                        self.bus.acquire_callback(self.bus, object(), None)
                    else:
                        inhibitor.deadline()
                self.assertTrue(inhibitor.failed)
                self.assertTrue(inhibitor.stopped)
                self.assertIn(expected, stderr.getvalue())

    def test_late_acquisition_callback_after_cancellation_closes_its_fd(self):
        inhibitor = self.make_inhibitor()
        inhibitor.connected(None, object(), None)
        inhibitor.stop()
        self.bus.acquire_callback(self.bus, object(), None)

        self.assertTrue(inhibitor.stopped)
        self.assertIsNone(inhibitor.fd)
        self.assert_lock_released()

    def test_closed_output_pipes_cannot_orphan_lock(self):
        inhibitor = self.make_inhibitor()
        broken = unittest.mock.Mock()
        broken.write.side_effect = BrokenPipeError("Owner exited")
        with contextlib.redirect_stdout(broken), contextlib.redirect_stderr(broken):
            self.acquire(inhibitor)
        self.assertTrue(inhibitor.failed)
        self.assertTrue(inhibitor.stopped)
        self.assertGreater(self.glib.loop.quit_calls, 0)
        self.assert_lock_released()


if __name__ == "__main__":
    unittest.main()
