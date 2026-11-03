"""Per-test fake Gio; subprocess lifecycle checks use only a private bus."""

import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import select
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from types import SimpleNamespace
import unittest
from unittest.mock import patch

HELPER = Path(__file__).parents[1] / "portal_notice.py"
spec = importlib.util.spec_from_file_location("portal_notice", HELPER)
notice = importlib.util.module_from_spec(spec)
spec.loader.exec_module(notice)


def payload(**changes):
    return {"summary": "Wi-Fi needs sign-in", "body": "secret-SSID & <cafe>",
            "icon": "/fake/notice-wifi.svg", "action": True, "replaces": 0, **changes}


class Variant:
    def __init__(self, signature, value):
        self.signature, self.value = signature, value

    def unpack(self):
        return self.value


class Error(Exception):
    def __init__(self, timeout=False):
        super().__init__("secret-SSID http://secret.example/ 192.0.2.1")
        self.timeout = timeout

    def matches(self, *_args):
        return self.timeout


class Fake:
    def __init__(self):
        self.sources, self.calls, self.subscriptions = {}, [], {}
        self.events = []
        self.next_source = 0
        self.failure = None
        self.reply = 41
        self.cancelled = False
        self.running = True
        self.bus_mode = "ok"
        self.glib = SimpleNamespace(
            MainLoop=lambda: self, Error=Error, IO_IN=1, IO_HUP=2, IO_ERR=4,
            PRIORITY_DEFAULT=0, Variant=Variant, VariantType=SimpleNamespace(new=lambda x: x),
            io_add_watch=lambda fd, cond, callback: self.source("io", callback),
            signal_add=lambda priority, sig, callback: self.source(sig, callback),
            timeout_add=lambda ms, callback: self.source(ms, callback),
            source_remove=lambda ident: self.sources.pop(ident),
            MainContext=SimpleNamespace(default=lambda: SimpleNamespace(
                find_source_by_id=lambda ident: ident in self.sources)))
        self.gio = SimpleNamespace(
            Cancellable=lambda: SimpleNamespace(cancel=self.cancel),
            BusType=SimpleNamespace(SESSION=2),
            DBusCallFlags=SimpleNamespace(NO_AUTO_START=4),
            DBusSignalFlags=SimpleNamespace(NONE=0),
            IOErrorEnum=SimpleNamespace(TIMED_OUT=1), io_error_quark=lambda: 0,
            bus_get=self.bus_get, bus_get_finish=self.finish_connect)

    def source(self, kind, callback):
        self.next_source += 1
        self.sources[self.next_source] = kind, callback
        return self.next_source

    def cancel(self):
        self.cancelled = True

    def bus_get(self, kind, cancel, callback, data):
        self.bus_args = kind, cancel
        if self.bus_mode == "timeout":
            self.events.append(lambda: self.fire(2000))
        else:
            self.events.append(lambda: callback(None, None, data))

    def finish_connect(self, _result):
        if self.bus_mode == "error":
            raise Error()
        return self

    def set_exit_on_close(self, value):
        self.exit_on_close = value

    def connect(self, name, callback):
        self.disconnect_callback = callback

    def signal_subscribe(self, *args):
        ident = len(self.subscriptions) + 1
        self.subscriptions[ident] = args
        return ident

    def signal_unsubscribe(self, ident):
        del self.subscriptions[ident]

    def call(self, *args):
        self.calls.append(args)
        if self.failure == "dispatch":
            raise Error()
        self.events.append(lambda: args[-2](self, None, args[-1]))

    def call_finish(self, _result):
        if self.failure in ("notify", "timeout"):
            raise Error(self.failure == "timeout")
        return Variant("(u)", (self.reply,))

    def call_sync(self, *args):
        self.calls.append(args)
        if self.failure == "close":
            raise Error()
        return Variant("()", ())

    def fire(self, kind):
        ident, callback = next((ident, cb) for ident, (key, cb) in self.sources.items()
                               if key == kind)
        if not callback() and ident in self.sources:
            del self.sources[ident]

    def run(self):
        while self.running and self.events:
            self.events.pop(0)()

    def quit(self):
        self.running = False


class PortalNoticeTests(unittest.TestCase):
    def setUp(self):
        self.fake = Fake()
        self.owner = notice.Notice(self.fake.gio, self.fake.glib, self.fake.glib)
        self.output, self.errors = io.StringIO(), io.StringIO()
        self.enterContext(contextlib.redirect_stdout(self.output))
        self.enterContext(contextlib.redirect_stderr(self.errors))
        self.enterContext(patch.object(notice.select, "poll", return_value=SimpleNamespace(
            register=lambda *_: None, poll=lambda _: [])))

    def connect(self):
        self.owner.connect_timer = self.fake.source(2000, self.owner.expired)
        self.owner.connected(None, None, None)

    def feed(self, value):
        data = value if isinstance(value, bytes) else (json.dumps(value) + "\n").encode()
        with patch.object(notice.os, "read", return_value=data):
            return self.owner.input_ready(0, self.fake.glib.IO_IN)

    def finish(self):
        self.fake.events.pop(0)()

    def test_notify_exact_arguments_timeouts_and_markup(self):
        self.connect()
        self.feed(payload())
        args = self.fake.calls[0]
        self.assertEqual(args[:4], (notice.SERVICE, notice.PATH, notice.SERVICE, "Notify"))
        self.assertEqual(args[4].signature, "(susssasa{sv}i)")
        values = args[4].unpack()
        self.assertEqual(values[:6], ("Harmony", 0, "/fake/notice-wifi.svg", "Wi-Fi needs sign-in",
                                         "secret-SSID &amp; &lt;cafe&gt;", ["default", "Open sign-in page"]))
        self.assertEqual(set(values[6]), {"urgency"})
        self.assertEqual((values[6]["urgency"].signature, values[6]["urgency"].value), ("y", 1))
        self.assertEqual(values[7], 0)
        self.assertEqual(args[5:9], ("(u)", 4, 3000, None))
        self.finish()
        self.assertEqual(json.loads(self.output.getvalue()), {"event": "posted", "id": 41})
        self.assertFalse(self.fake.exit_on_close)
        self.assertEqual(len(self.fake.subscriptions), 2)
        for args in self.fake.subscriptions.values():
            self.assertEqual(args[:2], (notice.SERVICE, notice.SERVICE))
            self.assertEqual(args[3:6], (notice.PATH, None, 0))

    def test_replacement_is_serialized_and_has_no_action_under_exit_node(self):
        self.connect()
        self.feed(payload(action=False, body="secret-SSID\nTurn off Tailscale's exit node to sign in."))
        self.feed(payload(replaces=41))
        self.assertEqual(len(self.fake.calls), 1)
        self.assertEqual(self.fake.calls[0][4].value[5], [])
        self.finish()
        self.assertEqual(self.fake.calls[1][4].value[1], 41)
        self.finish()
        self.assertEqual([json.loads(line) for line in self.output.getvalue().splitlines()],
                         [{"event": "posted", "id": 41}] * 2)

    def test_signals_filter_other_ids_and_keys_and_map_events(self):
        self.connect()
        self.owner.id = 41
        def send(name, ident, value):
            self.owner.received(None, None, None, None, name, Variant("", (ident, value)), None)
        send("ActionInvoked", 99, "default")
        send("ActionInvoked", 41, "secret-SSID")
        send("NotificationClosed", 99, 2)
        send("NotificationClosed", 41, "http://secret.example/")
        self.assertEqual(self.output.getvalue(), "")
        send("ActionInvoked", 41, "default")
        self.assertEqual(self.fake.calls[-1][3], "CloseNotification")
        self.assertEqual(self.fake.calls[-1][4].value, (41,))
        self.assertEqual(self.owner.id, 0)
        # NotificationClosed is a separate server-driven exit, not a synthetic
        # event invented by the helper after it sends CloseNotification.
        self.owner.id = 41
        send("NotificationClosed", 41, 2)
        self.assertEqual([json.loads(line) for line in self.output.getvalue().splitlines()],
                         [{"event": "action", "key": "default"}, {"event": "closed", "reason": 2}])
        self.assertEqual(self.owner.id, 0)
        self.assertEqual(len(self.fake.calls), 1)

    def test_gate_holds_until_release_times_out_and_allows_retry(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode", prefix="portal-gate-") as directory:
            path = str(Path(directory) / "notice.lock")
            with patch.object(notice.select, "poll", return_value=SimpleNamespace(
                    register=lambda *_: None, poll=lambda _: [])):
                fd = notice.acquire_gate(path)
                try:
                    self.assertEqual(Path(path).stat().st_mode & 0o777, 0o600)
                    with patch.object(notice, "LOCK_WAIT_MS", 0):
                        with self.assertRaises(notice.GateError) as raised:
                            notice.acquire_gate(path)
                    self.assertEqual(raised.exception.code, "bus-unavailable")
                finally:
                    os.close(fd)
                fd = notice.acquire_gate(path)
                os.close(fd)
                self.assertEqual(Path(path).read_bytes(), b"")

    def test_waiting_gate_stops_on_eof_without_connecting_or_logging_private_data(self):
        repository = SimpleNamespace(Gio=self.fake.gio, GLib=self.fake.glib, GLibUnix=self.fake.glib)
        with tempfile.TemporaryDirectory(dir="/tmp/opencode", prefix="portal-gate-") as directory:
            path = str(Path(directory) / "notice.lock")
            with patch.dict(sys.modules, {"gi": SimpleNamespace(repository=repository),
                                          "gi.repository": repository}), \
                    patch.object(notice.select, "poll", return_value=SimpleNamespace(
                        register=lambda *_: None, poll=lambda _: [(0, select.POLLHUP)])):
                self.assertEqual(notice.worker(path), 0)
            self.assertEqual(Path(path).read_bytes(), b"")
            self.assertFalse(self.errors.getvalue())
            self.assertEqual(self.output.getvalue(), "")
            self.assertFalse(hasattr(self.fake, "bus_args"))

    def test_worker_ready_precedes_bus_and_notify_while_retaining_gate(self):
        repository = SimpleNamespace(Gio=self.fake.gio, GLib=self.fake.glib, GLibUnix=self.fake.glib)
        with tempfile.TemporaryDirectory(dir="/tmp/opencode", prefix="portal-gate-") as directory:
            path = str(Path(directory) / "notice.lock")
            original_connect, original_call = self.fake.bus_get, self.fake.call
            def start(kind, cancel, callback, data):
                self.assertEqual(self.output.getvalue(), '{"event": "ready"}\n')
                with patch.object(notice, "LOCK_WAIT_MS", 0):
                    with self.assertRaises(notice.GateError):
                        notice.acquire_gate(path)
                callback.__self__.queue.append(payload())
                original_connect(kind, cancel, callback, data)
            def post(*args):
                self.assertEqual(self.output.getvalue(), '{"event": "ready"}\n')
                original_call(*args)
                self.fake.events.append(lambda: self.fake.fire(signal.SIGTERM))
            self.fake.gio.bus_get, self.fake.call = start, post
            with patch.dict(sys.modules, {"gi": SimpleNamespace(repository=repository),
                                          "gi.repository": repository}):
                self.assertEqual(notice.worker(path), 0)
            self.assertEqual([json.loads(line) for line in self.output.getvalue().splitlines()],
                             [{"event": "ready"}, {"event": "posted", "id": 41}])
            self.assertEqual([args[3] for args in self.fake.calls], ["Notify", "CloseNotification"])
            os.close(notice.acquire_gate(path))

    def test_cancellation_after_gate_acquisition_suppresses_late_ready(self):
        repository = SimpleNamespace(Gio=self.fake.gio, GLib=self.fake.glib, GLibUnix=self.fake.glib)
        checks = iter(([], [], [(0, select.POLLHUP)]))
        with tempfile.TemporaryDirectory(dir="/tmp/opencode", prefix="portal-gate-") as directory:
            path = str(Path(directory) / "notice.lock")
            with patch.dict(sys.modules, {"gi": SimpleNamespace(repository=repository),
                                          "gi.repository": repository}), \
                    patch.object(notice.select, "poll", return_value=SimpleNamespace(
                        register=lambda *_: None, poll=lambda _: next(checks))):
                self.assertEqual(notice.worker(path), 0)
            self.assertEqual(self.output.getvalue(), "")
            self.assertFalse(hasattr(self.fake, "bus_args"))
            self.assertFalse(self.fake.calls)
            self.assertFalse(self.fake.sources)
            self.assertTrue(self.fake.cancelled)
            os.close(notice.acquire_gate(path))

    def test_direct_worker_checks_eof_before_ready_without_gate(self):
        repository = SimpleNamespace(Gio=self.fake.gio, GLib=self.fake.glib, GLibUnix=self.fake.glib)
        with patch.dict(sys.modules, {"gi": SimpleNamespace(repository=repository),
                                      "gi.repository": repository}), \
                patch.object(notice.select, "poll", return_value=SimpleNamespace(
                    register=lambda *_: None, poll=lambda _: [(0, select.POLLHUP)])), \
                patch.object(notice, "acquire_gate", side_effect=AssertionError("unexpected gate")):
            self.assertEqual(notice.worker(), 0)
        self.assertEqual(self.output.getvalue(), "")
        self.assertFalse(hasattr(self.fake, "bus_args"))
        self.assertFalse(self.fake.calls)
        self.assertFalse(self.fake.sources)

    def test_direct_worker_without_gate_emits_ready_before_bus_and_posts(self):
        repository = SimpleNamespace(Gio=self.fake.gio, GLib=self.fake.glib, GLibUnix=self.fake.glib)
        original_connect, original_call = self.fake.bus_get, self.fake.call
        def start(kind, cancel, callback, data):
            self.assertEqual(self.output.getvalue(), '{"event": "ready"}\n')
            callback.__self__.queue.append(payload())
            original_connect(kind, cancel, callback, data)
        def post(*args):
            original_call(*args)
            self.fake.events.append(lambda: self.fake.fire(signal.SIGTERM))
        self.fake.gio.bus_get, self.fake.call = start, post
        with patch.dict(sys.modules, {"gi": SimpleNamespace(repository=repository),
                                      "gi.repository": repository}), \
                patch.object(notice, "acquire_gate", side_effect=AssertionError("unexpected gate")):
            self.assertEqual(notice.worker(), 0)
        self.assertEqual([json.loads(line) for line in self.output.getvalue().splitlines()],
                         [{"event": "ready"}, {"event": "posted", "id": 41}])
        self.assertEqual([args[3] for args in self.fake.calls], ["Notify", "CloseNotification"])
        self.assertFalse(self.fake.sources)
        self.assertFalse(self.fake.subscriptions)

    def test_broken_ready_output_cleans_up_without_bus_or_notify_with_or_without_gate(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode", prefix="portal-gate-") as directory:
            path = str(Path(directory) / "notice.lock")
            for lock_path in (None, path):
                with self.subTest(lock_path=lock_path):
                    fake = Fake()
                    repository = SimpleNamespace(Gio=fake.gio, GLib=fake.glib, GLibUnix=fake.glib)
                    with patch.dict(sys.modules, {"gi": SimpleNamespace(repository=repository),
                                                  "gi.repository": repository}), \
                            patch("builtins.print", side_effect=BrokenPipeError()), \
                            patch.object(notice.os, "dup2"):
                        self.assertEqual(notice.worker(lock_path), 0)
                    self.assertFalse(hasattr(fake, "bus_args"))
                    self.assertFalse(fake.calls)
                    self.assertFalse(fake.sources)
                    self.assertTrue(fake.cancelled)
            os.close(notice.acquire_gate(path))

    def test_cancellation_during_ready_cannot_start_bus_or_post_queued_input(self):
        self.owner.queue.append(payload())
        original = self.owner.emit
        def emit(**value):
            original(**value)
            self.owner.stop()
        with patch.object(self.owner, "emit", side_effect=emit):
            self.assertEqual(self.owner.run(), 0)
        self.assertEqual(self.output.getvalue(), '{"event": "ready"}\n')
        self.assertFalse(hasattr(self.fake, "bus_args"))
        self.assertFalse(self.fake.calls)
        self.assertFalse(self.owner.queue)
        self.assertFalse(self.fake.sources)

    def test_connection_failure_without_a_post_leaves_gate_reusable(self):
        fake = self.fake
        fake.bus_mode = "error"
        repository = SimpleNamespace(Gio=fake.gio, GLib=fake.glib, GLibUnix=fake.glib)
        with tempfile.TemporaryDirectory(dir="/tmp/opencode", prefix="portal-gate-") as directory:
            path = str(Path(directory) / "notice.lock")
            with patch.dict(sys.modules, {"gi": SimpleNamespace(repository=repository),
                                          "gi.repository": repository}), \
                    patch.object(notice.select, "poll", return_value=SimpleNamespace(
                        register=lambda *_: None, poll=lambda _: [])):
                self.assertEqual(notice.worker(path), 1)
            self.assertEqual(Path(path).read_bytes(), b"")
            self.assertEqual(self.output.getvalue(), '{"event": "ready"}\n')

    def test_failed_close_is_logged_but_next_association_can_retry(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode", prefix="portal-gate-") as directory:
            path = str(Path(directory) / "notice.lock")
            for failure, result in (("close", 1), (None, 0)):
                fake = Fake()
                fake.failure = failure
                original_connect, original_call = fake.bus_get, fake.call
                def start(kind, cancel, callback, data):
                    callback.__self__.queue.append(payload())
                    original_connect(kind, cancel, callback, data)
                def post(*args):
                    original_call(*args)
                    fake.events.append(lambda: fake.fire(signal.SIGTERM))
                fake.gio.bus_get, fake.call = start, post
                repository = SimpleNamespace(Gio=fake.gio, GLib=fake.glib, GLibUnix=fake.glib)
                with patch.dict(sys.modules, {"gi": SimpleNamespace(repository=repository),
                                              "gi.repository": repository}), \
                        patch.object(notice.select, "poll", return_value=SimpleNamespace(
                            register=lambda *_: None, poll=lambda _: [])):
                    self.assertEqual(notice.worker(path), result)
                self.assertEqual([args[3] for args in fake.calls], ["Notify", "CloseNotification"])
                self.assertEqual(Path(path).read_bytes(), b"")
            self.assertTrue(all(json.loads(line)["code"] == "close-failed"
                                for line in self.errors.getvalue().splitlines()))
            self.assertNotIn("secret", self.errors.getvalue())
            self.assertEqual([json.loads(line) for line in self.output.getvalue().splitlines()],
                             [{"event": "ready"}, {"event": "posted", "id": 41}] * 2)

    def test_invalid_lock_arguments_never_fork(self):
        with patch.object(notice.os, "fork", side_effect=AssertionError("unexpected fork")):
            for args in (["--bad"], ["--lock", "relative"], ["--lock", "/secret\0"],
                         ["--lock", "/fake", "secret-SSID"]):
                self.assertEqual(notice.main(args), 2)
        self.assertNotIn("secret", self.errors.getvalue())

    def test_eof_and_sigterm_close_exact_current_id_and_exit_zero(self):
        for kind in ("eof", "sigterm"):
            with self.subTest(kind=kind):
                fake = Fake()
                owner = notice.Notice(fake.gio, fake.glib, fake.glib)
                def shutdown():
                    owner.id = 77
                    if kind == "eof":
                        with patch.object(notice.os, "read", return_value=b""):
                            owner.input_ready(0, fake.glib.IO_HUP)
                    else:
                        fake.fire(signal.SIGTERM)
                fake.events.append(shutdown)
                # bus connection must finish first.
                original = fake.bus_get
                def start(*args):
                    original(*args)
                    fake.events.reverse()
                fake.gio.bus_get = start
                self.assertEqual(owner.run(), 0)
                args = fake.calls[-1]
                self.assertEqual(args[:4], (notice.SERVICE, notice.PATH, notice.SERVICE, "CloseNotification"))
                self.assertEqual((args[4].signature, args[4].value), ("(u)", (77,)))
                self.assertEqual(args[5:], ("()", 4, 2000, None))
                self.assertFalse(fake.sources)
                self.assertFalse(fake.subscriptions)
        self.assertEqual([json.loads(line) for line in self.output.getvalue().splitlines()],
                         [{"event": "ready"}, {"event": "ready"}])

    def test_shutdown_during_notify_closes_new_id_not_cancelled_request(self):
        self.connect()
        self.feed(payload())
        self.owner.stop()
        self.assertFalse(self.fake.cancelled)
        self.finish()
        self.assertEqual(self.fake.calls[-1][4].value, (41,))
        self.assertTrue(self.fake.cancelled)

    def test_broken_output_closes_new_id(self):
        self.connect()
        self.feed(payload())
        with patch("builtins.print", side_effect=BrokenPipeError()), \
                patch.object(notice.os, "open", side_effect=OSError()):
            self.finish()
        self.assertEqual(self.fake.calls[-1][3], "CloseNotification")
        self.assertTrue(self.owner.output_broken)

    def test_bad_input_is_sanitized_and_never_posts(self):
        inputs = [b"secret-SSID\n", b"[]\n", b"\xff\n", b"{}\n",
                  b"[" * 2000 + b"]" * 2000 + b"\n",
                  b"x" * (notice.MAX_INPUT + 1),
                  payload(replaces=True), payload(replaces=-1), payload(replaces=2**32),
                  payload(action=1), payload(body=None), payload(icon="relative"),
                  payload(summary="secret-SSID\0"), payload(extra="http://secret.example/")]
        for value in inputs:
            with self.subTest(value=type(value)):
                self.owner = notice.Notice(self.fake.gio, self.fake.glib, self.fake.glib)
                self.assertFalse(self.feed(value))
                self.assertTrue(self.owner.failed)
        self.assertEqual(self.fake.calls, [])
        for line in self.errors.getvalue().splitlines():
            self.assertEqual(json.loads(line)["code"], "bad-input")
        self.assertNotIn("secret", self.errors.getvalue())

    def test_partial_input_and_truncated_eof(self):
        self.connect()
        line = (json.dumps(payload()) + "\n").encode()
        self.feed(line[:10])
        self.assertFalse(self.fake.calls)
        self.feed(line[10:])
        self.finish()
        self.feed(b"unfinished-secret")
        self.feed(b"")
        self.assertEqual(self.fake.calls[-1][3], "CloseNotification")
        self.assertEqual(json.loads(self.errors.getvalue())["code"], "bad-input")

    def test_failures_and_connection_deadline_are_bounded_private_records(self):
        for mode in ("timeout", "error"):
            fake = Fake()
            fake.bus_mode = mode
            owner = notice.Notice(fake.gio, fake.glib, fake.glib)
            self.assertEqual(owner.run(), 1)
            self.assertEqual(fake.bus_args[0], fake.gio.BusType.SESSION)
            self.assertTrue(fake.cancelled)
            self.assertFalse(fake.sources)
        for mode, code in (("notify", "notify-failed"), ("timeout", "notify-timeout"),
                           ("dispatch", "notify-failed"), ("close", "close-failed")):
            fake = Fake()
            owner = notice.Notice(fake.gio, fake.glib, fake.glib)
            owner.bus = fake
            fake.failure = mode
            if mode == "close":
                owner.id = 41
                owner.stop()
            else:
                owner.queue.append(payload())
                owner.post_next()
                if fake.events:
                    fake.events.pop(0)()
            self.assertTrue(owner.failed)
            self.assertEqual(json.loads(self.errors.getvalue().splitlines()[-1])["code"], code)
        self.assertNotIn("secret", self.errors.getvalue())
        self.assertNotIn("192.0.2.1", self.errors.getvalue())


class PrivateBusLifecycleTests(unittest.TestCase):
    def test_relay_destruction_and_pending_notify_cleanup_on_private_bus(self):
        self.assertIsNotNone(shutil.which("dbus-run-session"))
        env = {key: value for key, value in os.environ.items()
               if key not in {"WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "DBUS_SESSION_BUS_ADDRESS"}
               and not key.startswith("HARMONY_")}
        env.update(PYTHONDONTWRITEBYTECODE="1", PORTAL_NOTICE_PRIVATE_TEST="1")
        for mode in ("eof", "term", "kill", "pending-eof", "pending-term", "pending-kill",
                     "broken-output", "action", "order", "pending-order", "cancel-term", "cancel-kill"):
            with self.subTest(mode=mode):
                result = subprocess.run(
                    ["dbus-run-session", "--", "/usr/bin/python3", str(Path(__file__).resolve()),
                     "--private-fixture", mode], env=env, capture_output=True, text=True, timeout=15)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertEqual(result.stdout.strip(), "closed and reaped")


def private_fixture(mode):
    """Actual Gio talks exclusively to a fake service on dbus-run-session's bus."""
    assert os.environ.get("PORTAL_NOTICE_PRIVATE_TEST") == "1"
    assert os.environ.get("DBUS_SESSION_BUS_ADDRESS")
    from gi.repository import Gio, GLib
    import ctypes

    # Reap the worker orphaned by the deliberately killed relay as well.
    assert ctypes.CDLL(None).prctl(36, 1, 0, 0, 0) == 0
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    xml = """<node><interface name='org.freedesktop.Notifications'>
    <method name='Notify'><arg type='s' direction='in'/><arg type='u' direction='in'/>
    <arg type='s' direction='in'/><arg type='s' direction='in'/><arg type='s' direction='in'/>
    <arg type='as' direction='in'/><arg type='a{sv}' direction='in'/><arg type='i' direction='in'/>
    <arg type='u' direction='out'/></method>
    <method name='CloseNotification'><arg type='u' direction='in'/></method>
    </interface></node>"""
    notified, closed, worker_pid, close_waited = [], [], [], []
    cancelling = mode in ("cancel-term", "cancel-kill")
    ordering = mode in ("order", "pending-order") or cancelling
    held_notify, held_close = [], []
    close_replied = []
    def method(connection, sender, path, interface, name, parameters, invocation):
        if name == "Notify":
            if ordering and notified:
                assert close_replied, "new Notify preceded old CloseNotification reply"
            notified.append(parameters.unpack())
            worker_pid.append(bus.call_sync(
                "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                "GetConnectionUnixProcessID", GLib.Variant("(s)", (sender,)),
                GLib.VariantType.new("(u)"), Gio.DBusCallFlags.NO_AUTO_START, 1000, None).unpack()[0])
            def respond():
                invocation.return_value(GLib.Variant("(u)", (73,)))
                return False
            if mode == "pending-order" and len(notified) == 1:
                held_notify.append(respond)
            else:
                GLib.timeout_add(250 if mode.startswith("pending-") else 1, respond)
        else:
            closed.append(parameters.unpack()[0])
            close_waited.append(process.poll() is None)
            def respond_close():
                invocation.return_value(GLib.Variant("()", ()))
                return False
            if ordering and len(closed) == 1:
                held_close.append(respond_close)
            else:
                GLib.timeout_add(50, respond_close)
    registration = bus.register_object(notice.PATH, Gio.DBusNodeInfo.new_for_xml(xml).interfaces[0],
                                       method, None, None)
    bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                  "RequestName", GLib.Variant("(su)", (notice.SERVICE, 4)),
                  GLib.VariantType.new("(u)"), Gio.DBusCallFlags.NO_AUTO_START, 2000, None)
    directory = tempfile.TemporaryDirectory(dir="/tmp/opencode", prefix="portal-private-")
    lock_path = str(Path(directory.name) / "notice.lock")
    command = ["/usr/bin/python3", str(HELPER), "--lock", lock_path]
    process = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    successor = None
    waiting_worker = []
    context = GLib.MainContext.default()
    def until(predicate):
        deadline = time.monotonic() + 7
        while not predicate():
            assert time.monotonic() < deadline, mode + " timed out"
            while context.pending():
                context.iteration(False)
            time.sleep(0.002)
    try:
        until(lambda: bool(select.select([process.stdout], [], [], 0)[0]))
        assert json.loads(process.stdout.readline()) == {"event": "ready"}
        process.stdin.write((json.dumps(payload()) + "\n").encode())
        process.stdin.flush()
        until(lambda: bool(notified))
        if not mode.startswith("pending-"):
            until(lambda: bool(select.select([process.stdout], [], [], 0)[0]))
            assert json.loads(process.stdout.readline()) == {"event": "posted", "id": 73}
        if ordering:
            process.kill()
            process.wait(timeout=2)
            successor = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            def successor_opened_gate():
                children = Path(f"/proc/{successor.pid}/task/{successor.pid}/children").read_text().split()
                for child in children:
                    for fd in Path(f"/proc/{child}/fd").iterdir():
                        try:
                            if os.readlink(fd) == lock_path:
                                waiting_worker.append(int(child))
                                return True
                        except FileNotFoundError:
                            pass
                return False
            # Coordinate through an observed open fd and held method replies,
            # not a sleep asserted to be long enough for the race to disappear.
            until(successor_opened_gate)
            assert len(notified) == 1
            assert not select.select([successor.stdout], [], [], 0)[0], "ready before gate ownership"
            if held_notify:
                held_notify.pop()()
            until(lambda: bool(held_close))
            assert len(notified) == 1
            assert not select.select([successor.stdout], [], [], 0)[0], "ready before cleanup reply"
            if cancelling:
                if mode == "cancel-term":
                    successor.terminate()
                else:
                    successor.kill()
                until(lambda: successor.poll() is not None)
                assert successor.returncode == (0 if mode == "cancel-term" else -signal.SIGKILL)
                if mode == "cancel-kill":
                    reaped_waiter = []
                    def reap_waiter():
                        pid, status = os.waitpid(waiting_worker[0], os.WNOHANG)
                        if pid:
                            reaped_waiter.append(status)
                        return bool(reaped_waiter)
                    until(reap_waiter)
                    assert os.waitstatus_to_exitcode(reaped_waiter[0]) == 0
                assert successor.stdout.read() == b""
                assert not successor.stderr.read()
            close_replied.append(True)
            held_close.pop()()
            if not cancelling:
                until(lambda: bool(select.select([successor.stdout], [], [], 0)[0]))
                assert json.loads(successor.stdout.readline()) == {"event": "ready"}
                # Readiness must not acquire the bus or post by itself. The new
                # payload is sent only after the old cleanup released the gate.
                assert len(notified) == 1
                successor.stdin.write((json.dumps(payload()) + "\n").encode())
                successor.stdin.flush()
                until(lambda: len(notified) == 2)
                until(lambda: bool(select.select([successor.stdout], [], [], 0)[0]))
                assert json.loads(successor.stdout.readline()) == {"event": "posted", "id": 73}
                successor.stdin.close()
                until(lambda: len(closed) == 2)
                until(lambda: successor.poll() is not None)
                assert successor.returncode == 0
                assert not successor.stderr.read()
        elif mode in ("eof", "pending-eof"):
            process.stdin.close()
        elif mode in ("term", "pending-term"):
            process.terminate()
        elif mode in ("kill", "pending-kill"):
            process.kill()
        elif mode == "action":
            # This fake server deliberately does NOT auto-remove nonresident
            # cards on invocation. The helper must call CloseNotification.
            bus.emit_signal(None, notice.PATH, notice.SERVICE, "ActionInvoked",
                            GLib.Variant("(us)", (73, "default")))
        else:
            process.stdout.close()
            # A second Notify forces a write to the broken output pipe.
            process.stdin.write((json.dumps(payload(replaces=73)) + "\n").encode())
            process.stdin.flush()
        until(lambda: bool(closed))
        assert closed == ([73, 73] if ordering and not cancelling else [73]), closed
        until(lambda: process.poll() is not None)
        assert process.returncode == (-signal.SIGKILL if "kill" in mode or ordering else 0), process.returncode
        if "kill" not in mode and not ordering:
            assert close_waited == [True], close_waited
        if "kill" in mode or ordering:
            reaped = []
            def reap():
                pid, status = os.waitpid(worker_pid[0], os.WNOHANG)
                if pid:
                    reaped.append(status)
                return bool(reaped)
            until(reap)
            assert os.waitstatus_to_exitcode(reaped[0]) == 0
        stderr = process.stderr.read().decode()
        assert not stderr, stderr
        assert Path(lock_path).read_bytes() == b""
        if cancelling:
            # Both the relay and worker exited before we let the old Close reply
            # finish. Releasing the gate cannot resurrect a cancelled Notify.
            assert len(notified) == 1
        if not process.stdout.closed:
            remaining = [json.loads(line) for line in process.stdout.read().splitlines()]
            expected = [{"event": "posted", "id": 73}] if mode.startswith("pending-") else []
            if mode == "action":
                expected.append({"event": "action", "key": "default"})
            assert remaining == expected, remaining
        if successor is not None:
            assert successor.stdout.read() == b""
        print("closed and reaped")
    finally:
        if process.poll() is None:
            process.kill()
            process.wait(timeout=5)
        for stream in (process.stdin, process.stdout, process.stderr):
            stream.close()
        if successor is not None:
            if successor.poll() is None:
                successor.kill()
                successor.wait(timeout=5)
            for stream in (successor.stdin, successor.stdout, successor.stderr):
                stream.close()
        bus.unregister_object(registration)
        bus.close_sync(None)
        directory.cleanup()


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--private-fixture":
        private_fixture(sys.argv[2])
    else:
        unittest.main()
