"""One bounded, interface-bound connectivity request. Never follow redirects."""

import errno
import json
from pathlib import Path
import re
import socket
import sys
import time


HOST = "ping.archlinux.org"
REQUEST = ("GET /nm-check.txt HTTP/1.1\r\nHost: ping.archlinux.org\r\n"
           "Connection: close\r\nCache-Control: no-cache\r\n"
           "User-Agent: harmony-panel captive-check\r\n\r\n").encode("ascii")
EXPECTED = b"NetworkManager is online"
INTERFACE = re.compile(r"[A-Za-z0-9_.:-]{1,15}", re.ASCII)


class ProbeError(Exception):
    def __init__(self, code):
        self.code = code


def resolve(ifindex, timeout_ms):
    """Bound bus acquisition and ResolveHostname together, with no activation."""
    from gi.repository import Gio, GLib

    loop = GLib.MainLoop()
    cancel = Gio.Cancellable()
    answer = []
    failure = []

    def failed(error):
        remote = Gio.DBusError.get_remote_error(error) or ""
        if remote in {"org.freedesktop.DBus.Error.ServiceUnknown",
                      "org.freedesktop.DBus.Error.NameHasNoOwner"}:
            failure.append("resolver-absent")
        elif error.matches(Gio.io_error_quark(), Gio.IOErrorEnum.TIMED_OUT):
            failure.append("resolve-timeout")
        else:
            failure.append("resolve-failed")
        loop.quit()

    def resolved(bus, result, _data):
        try:
            addresses, _canonical, _flags = bus.call_finish(result).unpack()
            for index, family, raw in addresses:
                if index == ifindex and family in (socket.AF_INET, socket.AF_INET6):
                    answer.append((family, socket.inet_ntop(family, bytes(raw))))
        except (GLib.Error, ValueError, OSError) as error:
            if isinstance(error, GLib.Error):
                failed(error)
            else:
                failure.append("resolve-failed")
        loop.quit()

    def connected(_source, result, _data):
        try:
            bus = Gio.bus_get_finish(result)
            if cancel.is_cancelled():
                return
            bus.call(HOST_BUS, "/org/freedesktop/resolve1",
                     "org.freedesktop.resolve1.Manager", "ResolveHostname",
                     GLib.Variant("(isit)", (ifindex, HOST, socket.AF_UNSPEC, 0)),
                     GLib.VariantType.new("(a(iiay)st)"),
                     Gio.DBusCallFlags.NO_AUTO_START, timeout_ms, cancel, resolved, None)
        except GLib.Error as error:
            failed(error)

    def expired():
        failure.append("resolve-timeout")
        cancel.cancel()
        loop.quit()
        return GLib.SOURCE_REMOVE

    timer = GLib.timeout_add(timeout_ms, expired)
    try:
        Gio.bus_get(Gio.BusType.SYSTEM, cancel, connected, None)
        loop.run()
    finally:
        if not cancel.is_cancelled():
            GLib.source_remove(timer)
        cancel.cancel()
    if failure or not answer:
        raise ProbeError(failure[0] if failure else "resolve-failed")
    return answer[0]


HOST_BUS = "org.freedesktop.resolve1"


def remaining(deadline, clock, maximum=3):
    left = deadline - clock()
    if left <= 0:
        raise ProbeError("deadline")
    return min(maximum, left)


def response(sock, deadline, clock):
    def read(size):
        sock.settimeout(remaining(deadline, clock))
        try:
            data = sock.recv(size)
        except TimeoutError:
            remaining(deadline, clock)
            raise ProbeError("read-timeout") from None
        remaining(deadline, clock)
        return data

    headers = bytearray()
    while not headers.endswith(b"\r\n\r\n"):
        if len(headers) >= 8192:
            raise ProbeError("malformed")
        part = read(1)
        if not part:
            raise ProbeError("reset" if b"\r\n" not in headers else "malformed")
        headers.extend(part)
    lines = bytes(headers).split(b"\r\n")
    match = re.fullmatch(rb"HTTP/1\.[0-9] ([0-9]{3})(?: [^\r\n]*)?", lines[0])
    if not match:
        raise ProbeError("malformed")
    status = int(match[1])
    length = 512
    chunked = False
    for line in lines[1:-2]:
        if b":" not in line:
            raise ProbeError("malformed")
        key, value = line.split(b":", 1)
        if key.lower() == b"content-length":
            if not value.strip().isdigit():
                raise ProbeError("malformed")
            length = min(512, int(value.strip()))
        if key.lower() == b"transfer-encoding":
            if value.strip().lower() != b"chunked":
                raise ProbeError("malformed")
            chunked = True
    if status in (511, 301, 302, 303, 307, 308):
        return "portal", "status-portal"
    if status != 200:
        return "unknown", "status-other"
    if chunked:
        body = chunked_body(read)
        return ("online", "ok") if body.startswith(EXPECTED) else ("portal", "body-portal")
    body = bytearray()
    while len(body) < length:
        part = read(length - len(body))
        if not part:
            break
        body.extend(part)
    return ("online", "ok") if body.startswith(EXPECTED) else ("portal", "body-portal")


def chunked_body(read):
    """Decode a prefix, counting framing against the same 512-byte read cap."""
    left = 512
    body = bytearray()

    def take(size):
        nonlocal left
        data = read(min(size, left))
        if not data:
            raise ProbeError("malformed")
        left -= len(data)
        return data

    while left:
        line = bytearray()
        while left and not line.endswith(b"\r\n"):
            line.extend(take(1))
        size_text = bytes(line[:-2]).split(b";", 1)[0]
        if not line.endswith(b"\r\n") or not re.fullmatch(rb"[0-9a-fA-F]+", size_text):
            raise ProbeError("malformed")
        size = int(size_text, 16)
        if not size:
            break
        while size and left:
            part = take(size)
            size -= len(part)
            body.extend(part)
        if not left:
            break
        ending = bytearray()
        while left and len(ending) < 2:
            ending.extend(take(2 - len(ending)))
        if ending != b"\r\n":
            raise ProbeError("malformed")
    return body


def probe(interface, resolver=None, socket_factory=None,
          clock=time.monotonic, read_index=None):
    started = clock()
    deadline = started + 5
    operation = "input"
    result, code = "unknown", "bad-input"
    try:
        if not isinstance(interface, str) or not INTERFACE.fullmatch(interface):
            raise ProbeError("bad-input")
        operation = "interface"
        try:
            index = int((read_index or (lambda name: Path(
                f"/sys/class/net/{name}/ifindex").read_text()))(interface))
            if index <= 0:
                raise ValueError()
        except (OSError, ValueError):
            raise ProbeError("interface-missing") from None
        operation = "resolve"
        family, address = (resolver or resolve)(index, max(1, int(remaining(deadline, clock, 2) * 1000)))
        remaining(deadline, clock)
        operation = "connect"
        with (socket_factory or socket.socket)(family, socket.SOCK_STREAM) as sock:
            operation = "bind"
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_BINDTODEVICE, interface.encode("ascii") + b"\0")
            operation = "connect"
            sock.settimeout(remaining(deadline, clock))
            sock.connect((address, 80) if family == socket.AF_INET else (address, 80, 0, index))
            remaining(deadline, clock)
            operation = "read"
            sock.settimeout(remaining(deadline, clock))
            sock.sendall(REQUEST)
            result, code = response(sock, deadline, clock)
    except ProbeError as error:
        code = error.code
    except TimeoutError:
        code = "deadline" if clock() >= deadline else ("connect-timeout" if operation == "connect" else "read-timeout")
    except (ConnectionResetError, BrokenPipeError):
        code = "reset"
    except OSError as error:
        code = "bind-refused" if operation == "bind" and error.errno in (errno.EPERM, errno.EACCES) else "connect-failed"
    except Exception:
        # Dependency failures can contain DNS answers or response text. Never print them.
        code = "resolve-failed" if operation == "resolve" else "malformed"
    elapsed = max(0, int((clock() - started) * 1000))
    if result == "unknown":
        print(json.dumps({"level": "warning", "operation": operation,
                          "error": "probe failed", "code": code}), file=sys.stderr)
    return {"result": result, "code": code, "elapsedMs": elapsed}


def main(argv=None):
    args = sys.argv[1:] if argv is None else argv
    interface = args[1] if len(args) == 2 and args[0] == "--interface" else None
    value = probe(interface)
    print(json.dumps(value), flush=True)
    return 2 if value["code"] == "bad-input" else 0


if __name__ == "__main__":
    sys.exit(main())
