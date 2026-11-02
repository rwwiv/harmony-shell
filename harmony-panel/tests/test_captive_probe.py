"""All sockets, interface reads and resolved calls are fakes, never host I/O."""

import contextlib
import errno
import importlib.util
import io
import json
from pathlib import Path
import socket
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("captive_probe", Path(__file__).parents[1] / "captive_probe.py")
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)


class Socket:
    def __init__(self, data=b"HTTP/1.1 200 OK\r\n\r\nNetworkManager is online", failure=None):
        self.data = data
        self.events = []
        self.failure = failure
        self.closed = False
        self.body_reads = 0

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.closed = True

    def setsockopt(self, *args):
        self.events.append(("bind", args))
        if self.failure == "bind":
            raise PermissionError(errno.EPERM, "secret-address")

    def settimeout(self, value):
        self.events.append(("timeout", value))

    def connect(self, address):
        self.events.append(("connect", address))
        if self.failure == "connect":
            raise OSError("secret-address")
        if self.failure == "connect-timeout":
            raise TimeoutError()

    def sendall(self, data):
        self.events.append(("send", data))

    def recv(self, count):
        self.events.append(("read", count))
        if self.failure == "read-timeout":
            raise TimeoutError()
        if self.failure == "reset":
            raise ConnectionResetError("secret-address")
        value, self.data = self.data[:count], self.data[count:]
        return value


class CaptiveProbeTests(unittest.TestCase):
    def run_probe(self, sock=None, **kwargs):
        sock = sock or Socket()
        seen = []
        def resolver(index, timeout):
            seen.append((index, timeout))
            return socket.AF_INET, "192.0.2.1"
        with contextlib.redirect_stderr(io.StringIO()) as errors:
            result = probe.probe("wlan0", socket_factory=lambda *args: sock,
                                 resolver=kwargs.pop("resolver", resolver),
                                 read_index=kwargs.pop("read_index", lambda _: "17"), **kwargs)
        self.assertNotIn("192.0.2.1", errors.getvalue())
        self.assertNotIn("secret-address", errors.getvalue())
        return result, sock, seen

    def test_classifications_and_no_redirect_followed(self):
        for status in [200, 511, 301, 302, 303, 307, 308, 204, 404, 500]:
            for body in [probe.EXPECTED + b"\n", b"secret-body"]:
                with self.subTest(status=status, body=body):
                    data = f"HTTP/1.1 {status} Test\r\nLocation: secret-header\r\n\r\n".encode() + body
                    value, sock, _ = self.run_probe(Socket(data))
                    expected = ("online", "ok") if status == 200 and body.startswith(probe.EXPECTED) else (
                        ("portal", "body-portal") if status == 200 else (
                            ("portal", "status-portal") if status in [511, 301, 302, 303, 307, 308] else ("unknown", "status-other")))
                    self.assertEqual((value["result"], value["code"]), expected)
                    self.assertEqual(sum(event[0] == "connect" for event in sock.events), 1)
                    self.assertEqual(sum(event[0] == "send" for event in sock.events), 1)
                    self.assertTrue(sock.closed)
                    self.assertNotIn("secret", json.dumps(value))

    def test_bound_before_connect_and_exact_request_and_ifindex(self):
        value, sock, seen = self.run_probe(clock=lambda: 10)
        self.assertEqual(value, {"result": "online", "code": "ok", "elapsedMs": 0})
        self.assertEqual(seen, [(17, 2000)])
        names = [event[0] for event in sock.events]
        self.assertLess(names.index("bind"), names.index("connect"))
        self.assertEqual(sock.events[0], ("bind", (socket.SOL_SOCKET, socket.SO_BINDTODEVICE, b"wlan0\0")))
        self.assertEqual([event[1] for event in sock.events if event[0] == "send"], [probe.REQUEST])
        self.assertIn(b"User-Agent: harmony-panel captive-check\r\n", probe.REQUEST)
        self.assertNotIn(b"Cookie", probe.REQUEST)

    def test_socket_failure_codes_and_cleanup(self):
        for failure, code in [("bind", "bind-refused"), ("connect", "connect-failed"),
                              ("connect-timeout", "connect-timeout"), ("read-timeout", "read-timeout"), ("reset", "reset")]:
            with self.subTest(failure=failure):
                value, sock, _ = self.run_probe(Socket(failure=failure))
                self.assertEqual(value["code"], code)
                self.assertTrue(sock.closed)
                if failure == "bind":
                    self.assertFalse(any(event[0] == "connect" for event in sock.events))

    def test_response_limits_and_malformed_and_early_eof(self):
        for data, code in [(b"", "reset"), (b"HTTP/1", "reset"),
                           (b"garbage\r\n\r\n", "malformed"),
                           (b"HTTP/1.1 200 OK\r\n" + b"x" * 8192, "malformed"),
                           (b"HTTP/1.1 200 OK\r\nBad\r\n\r\n", "malformed")]:
            value, sock, _ = self.run_probe(Socket(data))
            self.assertEqual(value["code"], code)
            self.assertLessEqual(sum(event[1] for event in sock.events if event[0] == "read"), 8192)
        value, sock, _ = self.run_probe(Socket(b"HTTP/1.1 200 OK\r\n\r\n" + probe.EXPECTED + b"x" * 1000))
        self.assertEqual(value["code"], "ok")
        self.assertEqual(len(sock.data), len(probe.EXPECTED) + 1000 - 512)

    def test_content_length_does_not_wait_for_close(self):
        value, sock, _ = self.run_probe(Socket(b"HTTP/1.1 200 OK\r\nContent-Length: 24\r\n\r\n" + probe.EXPECTED + b"\nunused"))
        self.assertEqual(value["code"], "ok")
        self.assertEqual(sock.data, b"\nunused")

    def test_chunked_body_prefix_is_decoded_with_framing_inside_read_limit(self):
        for body, code in [(b"7\r\nNetwork\r\n11\r\nManager is online\r\n0\r\n\r\n", "ok"),
                           (b"4\r\nlogin\r\n", "malformed"),
                           (b"5\r\nlogin\r\n0\r\n\r\n", "body-portal"),
                           (b"not-hex\r\n", "malformed"),
                           (b"400\r\n" + probe.EXPECTED + b"x" * 1024, "ok")]:
            with self.subTest(code=code):
                headers = b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n"
                value, sock, _ = self.run_probe(Socket(headers + body))
                self.assertEqual(value["code"], code)
                self.assertLessEqual(len(headers) + len(body) - len(sock.data), len(headers) + 512)

    def test_interface_and_argument_failures_never_resolve_or_open_socket(self):
        with patch.object(probe, "resolve", side_effect=AssertionError("host resolver")), patch.object(probe.socket, "socket", side_effect=AssertionError("real socket")):
            for interface in [None, "", "../../etc/passwd", "wlan0;id", "x" * 16]:
                with contextlib.redirect_stderr(io.StringIO()):
                    self.assertEqual(probe.probe(interface)["code"], "bad-input")
            for index in ["", "0", "-1", "not-an-index"]:
                value, _, _ = self.run_probe(read_index=lambda _: index)
                self.assertEqual(value["code"], "interface-missing")
        for args in [[], ["--bad", "wlan0"], ["--interface", "../secret"]]:
            with contextlib.redirect_stdout(io.StringIO()) as output, contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(probe.main(args), 2)
            self.assertEqual(json.loads(output.getvalue())["code"], "bad-input")

    def test_resolver_codes_and_deadline_across_steps(self):
        for code in ["resolve-failed", "resolve-timeout", "resolver-absent"]:
            def fail(*_):
                raise probe.ProbeError(code)
            self.assertEqual(self.run_probe(resolver=fail)[0]["code"], code)
        now = [0]
        def resolve(*_):
            now[0] += 2
            return socket.AF_INET, "192.0.2.1"
        sock = Socket()
        original_connect = sock.connect
        def connect(address):
            original_connect(address)
            now[0] += 3
        sock.connect = connect
        value, sock, _ = self.run_probe(sock, resolver=resolve, clock=lambda: now[0])
        self.assertEqual(value["code"], "deadline")
        self.assertEqual(value["elapsedMs"], 5000)
        self.assertFalse(any(event[0] == "send" for event in sock.events))

    def test_gio_resolve_uses_ifindex_no_auto_start_and_bounded_bus_acquisition(self):
        # Run the real resolver function with a wholly fake Gio and GLib loop.
        for mode in ["answer", "empty", "absent", "timeout", "error"]:
            with self.subTest(mode=mode):
                queue, calls = [], []
                class Error(Exception):
                    def matches(self, *_):
                        return False
                class Loop:
                    def run(self):
                        while queue:
                            queue.pop(0)()
                    def quit(self):
                        queue.clear()
                class Cancel:
                    cancelled = False
                    def cancel(self):
                        self.cancelled = True
                    def is_cancelled(self):
                        return self.cancelled
                class Bus:
                    def call(self, *args):
                        calls.append(args)
                        queue.append(lambda: args[-2](self, None, args[-1]))
                    def call_finish(self, _):
                        if mode in ["absent", "error"]:
                            raise Error()
                        return SimpleNamespace(unpack=lambda: ([] if mode == "empty" else [(17, socket.AF_INET, [192, 0, 2, 1])], "ignored", 0))
                def bus_get(_kind, _cancel, callback, data):
                    if mode == "timeout":
                        queue.append(expire[0])
                    else:
                        queue.append(lambda: callback(None, None, data))
                expire = []
                glib = SimpleNamespace(MainLoop=Loop, Error=Error, SOURCE_REMOVE=False,
                    timeout_add=lambda ms, callback: expire.append(callback) or 1,
                    source_remove=lambda _: None, Variant=lambda sig, value: (sig, value),
                    VariantType=SimpleNamespace(new=lambda value: value))
                gio = SimpleNamespace(Cancellable=Cancel, BusType=SimpleNamespace(SYSTEM=1),
                    bus_get=bus_get, bus_get_finish=lambda _: Bus(),
                    DBusCallFlags=SimpleNamespace(NO_AUTO_START=2),
                    DBusError=SimpleNamespace(get_remote_error=lambda _: "org.freedesktop.DBus.Error.ServiceUnknown" if mode == "absent" else ""),
                    io_error_quark=lambda: 0, IOErrorEnum=SimpleNamespace(TIMED_OUT=1))
                with patch.dict(sys.modules, {"gi": SimpleNamespace(repository=SimpleNamespace(Gio=gio, GLib=glib)),
                                              "gi.repository": SimpleNamespace(Gio=gio, GLib=glib)}):
                    if mode == "answer":
                        self.assertEqual(probe.resolve(17, 2000), (socket.AF_INET, "192.0.2.1"))
                    else:
                        with self.assertRaises(probe.ProbeError) as raised:
                            probe.resolve(17, 2000)
                        self.assertEqual(raised.exception.code, {"empty": "resolve-failed", "absent": "resolver-absent", "timeout": "resolve-timeout", "error": "resolve-failed"}[mode])
                if calls:
                    self.assertEqual(calls[0][4], ("(isit)", (17, probe.HOST, socket.AF_UNSPEC, 0)))
                    self.assertEqual(calls[0][6:8], (2, 2000))


if __name__ == "__main__":
    unittest.main()
