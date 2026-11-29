#!/usr/bin/env python3
"""Relay parent lifetime to a notification owner, including direct-child kills."""

import html
import fcntl
import json
import os
import select
import signal
import stat
import sys
import time

SERVICE = "org.freedesktop.Notifications"
PATH = "/org/freedesktop/Notifications"
MAX_INPUT = 65536
LOCK_WAIT_MS = 6000


def diagnostic(operation, code):
    # Neither exception messages nor input belong in the parent's logs.
    try:
        print(json.dumps({"level": "warning", "operation": operation,
                          "error": "portal notice failed", "code": code}),
              file=sys.stderr, flush=True)
    except OSError:
        pass


def parse(line):
    value = json.loads(line)
    if (not isinstance(value, dict)
            or set(value) != {"summary", "body", "icon", "action", "replaces"}
            or any(not isinstance(value[key], str) for key in ("summary", "body", "icon"))
            or type(value["action"]) is not bool
            or type(value["replaces"]) is not int
            or not 0 <= value["replaces"] <= 0xffffffff
            or not value["icon"].startswith("/")
            or any("\0" in value[key] for key in ("summary", "body", "icon"))):
        raise ValueError()
    return value


class Notice:
    def __init__(self, gio, glib, unix):
        self.gio, self.glib = gio, glib
        self.unix = unix
        self.loop = glib.MainLoop()
        self.cancel = gio.Cancellable()
        self.bus = None
        self.id = 0
        self.pending = False
        self.stopping = False
        self.failed = False
        self.buffer = b""
        self.queue = []
        self.sources = []
        self.subscriptions = []
        self.connect_timer = None
        self.output_broken = False

    def error(self, operation, code):
        self.failed = True
        diagnostic(operation, code)

    def emit(self, **value):
        if self.output_broken:
            return
        try:
            print(json.dumps(value), flush=True)
        except OSError:
            self.output_broken = True
            # Avoid a second BrokenPipeError during interpreter finalization.
            try:
                fd = os.open(os.devnull, os.O_WRONLY)
                try:
                    os.dup2(fd, 1)
                finally:
                    os.close(fd)
            except OSError:
                pass
            self.stop()

    def stop(self):
        self.stopping = True
        self.queue.clear()
        if self.pending:
            # Notify may already have posted. Its bounded reply gives us the id
            # needed to close it; cancelling the call would lose that id.
            return False
        if self.id and self.bus is not None:
            ident, self.id = self.id, 0
            try:
                self.bus.call_sync(
                    SERVICE, PATH, SERVICE, "CloseNotification",
                    self.glib.Variant("(u)", (ident,)),
                    self.glib.VariantType.new("()"),
                    self.gio.DBusCallFlags.NO_AUTO_START, 2000, None)
            except Exception:
                self.error("close", "close-failed")
        self.cancel.cancel()
        self.loop.quit()
        return False

    def expired(self):
        self.connect_timer = None
        self.error("connect", "bus-unavailable")
        return self.stop()

    def connected(self, _source, result, _data):
        try:
            bus = self.gio.bus_get_finish(result)
            if self.stopping:
                return
            self.bus = bus
            self.glib.source_remove(self.connect_timer)
            self.connect_timer = None
            bus.set_exit_on_close(False)
            bus.connect("closed", self.disconnected)
            for name in ("ActionInvoked", "NotificationClosed"):
                self.subscriptions.append(bus.signal_subscribe(
                    SERVICE, SERVICE, name, PATH, None,
                    self.gio.DBusSignalFlags.NONE, self.received, None))
            self.post_next()
        except Exception:
            self.error("connect", "bus-unavailable")
            self.stop()

    def disconnected(self, *_args):
        self.error("connect", "bus-unavailable")
        self.bus = None
        self.pending = False
        self.stop()

    def received(self, _bus, _sender, _path, _interface, name, parameters, _data):
        try:
            ident, value = parameters.unpack()
        except (TypeError, ValueError):
            return
        if type(ident) is not int or not self.id or ident != self.id:
            return
        if name == "ActionInvoked" and value == "default":
            self.emit(event="action", key="default")
            # Nonresident servers normally remove the card themselves, but an
            # ActionInvoked signal is not proof that the server actually did so.
            self.stop()
        elif name == "NotificationClosed" and type(value) is int and 0 <= value <= 0xffffffff:
            self.id = 0
            self.emit(event="closed", reason=value)
            self.stop()

    def post_next(self):
        if self.stopping:
            self.stop()
            return
        if self.bus is None or self.pending or not self.queue:
            return
        value = self.queue.pop(0)
        self.pending = True
        try:
            self.bus.call(
                SERVICE, PATH, SERVICE, "Notify",
                self.glib.Variant("(susssasa{sv}i)", (
                    "Harmony", value["replaces"], value["icon"],
                    html.escape(value["summary"], quote=False),
                    html.escape(value["body"], quote=False),
                    ["default", "Open sign-in page"] if value["action"] else [],
                    {"urgency": self.glib.Variant("y", 1)}, 0)),
                self.glib.VariantType.new("(u)"),
                self.gio.DBusCallFlags.NO_AUTO_START, 3000, None,
                self.posted, None)
        except Exception:
            self.pending = False
            self.error("notify", "notify-failed")
            self.stop()

    def posted(self, bus, result, _data):
        self.pending = False
        try:
            ident = bus.call_finish(result).unpack()[0]
            if type(ident) is not int or not 0 < ident <= 0xffffffff:
                raise ValueError()
            self.id = ident
        except Exception as error:
            timed_out = (isinstance(error, self.glib.Error)
                         and error.matches(self.gio.io_error_quark(),
                                           self.gio.IOErrorEnum.TIMED_OUT))
            self.error("notify", "notify-timeout" if timed_out else "notify-failed")
            self.stop()
            return
        self.emit(event="posted", id=self.id)
        self.post_next()

    def input_ready(self, _source, condition):
        if self.stopping:
            return False
        try:
            if condition & self.glib.IO_ERR:
                raise ValueError()
            data = os.read(0, 4096)
            if not data:
                if self.buffer:
                    raise ValueError()
                return self.stop()
            self.buffer += data
            if len(self.buffer) > MAX_INPUT:
                raise ValueError()
            while b"\n" in self.buffer:
                line, self.buffer = self.buffer.split(b"\n", 1)
                self.queue.append(parse(line))
                if len(self.queue) > 16:
                    raise ValueError()
            self.post_next()
            return True
        except (OSError, ValueError, UnicodeError, RecursionError):
            self.error("notify", "bad-input")
            return self.stop()

    def run(self):
        try:
            self.sources = [
                self.glib.io_add_watch(0, self.glib.IO_IN | self.glib.IO_HUP | self.glib.IO_ERR,
                                       self.input_ready),
                self.unix.signal_add(self.glib.PRIORITY_DEFAULT, signal.SIGTERM, self.stop),
            ]
            # The worker retains its cleanup gate throughout readiness and bus
            # ownership. Recheck cancellation even for direct, ungated workers.
            poll = select.poll()
            poll.register(0, select.POLLHUP | select.POLLERR)
            if self.stopping or poll.poll(0):
                return 0
            self.emit(event="ready")
            if self.stopping:
                return 0
            self.connect_timer = self.glib.timeout_add(2000, self.expired)
            self.gio.bus_get(self.gio.BusType.SESSION, self.cancel, self.connected, None)
            self.loop.run()
        except Exception:
            self.error("connect", "bus-unavailable")
        finally:
            self.stop()
            if self.bus is not None:
                for subscription in self.subscriptions:
                    self.bus.signal_unsubscribe(subscription)
            if self.connect_timer is not None:
                self.sources.append(self.connect_timer)
            for source in self.sources:
                if self.glib.MainContext.default().find_source_by_id(source):
                    self.glib.source_remove(source)
        return int(self.failed)


class GateError(Exception):
    def __init__(self, code):
        self.code = code


class GateStopped(Exception):
    pass


def acquire_gate(path):
    """The worker alone owns this fd; relay SIGKILL cannot release its lock."""
    directory = os.path.dirname(path)
    os.makedirs(directory, mode=0o700, exist_ok=True)
    info = os.lstat(directory)
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o022:
        raise GateError("bad-input")
    if info.st_mode & 0o077:
        os.chmod(directory, 0o700, follow_symlinks=False)
    fd = os.open(path, os.O_CREAT | os.O_RDWR | os.O_CLOEXEC | os.O_NOFOLLOW, 0o600)
    try:
        info = os.fstat(fd)
        if (not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid()
                or info.st_mode & 0o077 or info.st_nlink != 1):
            raise GateError("bad-input")
        deadline = time.monotonic() + LOCK_WAIT_MS / 1000
        poll = select.poll()
        poll.register(0, select.POLLHUP | select.POLLERR)
        while True:
            if poll.poll(0):
                raise GateStopped()
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                if time.monotonic() >= deadline:
                    raise GateError("bus-unavailable")
                poll.poll(25)
        # Recheck EOF after acquiring: the relay may have died during flock.
        if poll.poll(0):
            raise GateStopped()
        return fd
    except BaseException:
        os.close(fd)
        raise


def worker(lock_path=None):
    gate = None
    previous = None
    def interrupted(_signum, _frame):
        raise GateStopped()
    try:
        from gi.repository import Gio, GLib, GLibUnix
        if lock_path is not None:
            previous = signal.signal(signal.SIGTERM, interrupted)
            gate = acquire_gate(lock_path)
            signal.signal(signal.SIGTERM, previous)
            previous = None
        owner = Notice(Gio, GLib, GLibUnix)
        return owner.run()
    except GateStopped:
        return 0
    except GateError as error:
        diagnostic("connect", error.code)
        return 1
    except (ImportError, OSError):
        diagnostic("connect", "bus-unavailable")
        return 1
    finally:
        if previous is not None:
            signal.signal(signal.SIGTERM, previous)
        if gate is not None:
            os.close(gate)


def main(argv=None):
    args = sys.argv[1:] if argv is None else argv
    lock_path = None
    if args:
        if (len(args) != 2 or args[0] != "--lock" or not os.path.isabs(args[1])
                or "\0" in args[1]):
            diagnostic("connect", "bad-input")
            return 2
        lock_path = args[1]
    # Quickshell kills its direct child during destruction. Only this relay owns
    # the write end: even SIGKILL becomes EOF for the surviving notification owner.
    try:
        read_fd, write_fd = os.pipe()
    except OSError:
        diagnostic("connect", "bus-unavailable")
        return 1
    try:
        pid = os.fork()
    except OSError:
        os.close(read_fd)
        os.close(write_fd)
        diagnostic("connect", "bus-unavailable")
        return 1
    if pid == 0:
        os.close(write_fd)
        os.dup2(read_fd, 0)
        os.close(read_fd)
        return worker(lock_path)
    os.close(read_fd)
    stopping = False

    def terminate(_signum, _frame):
        nonlocal stopping
        stopping = True
        try:
            os.kill(pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        except OSError:
            diagnostic("close", "close-failed")

    previous = signal.signal(signal.SIGTERM, terminate)
    try:
        os.set_blocking(write_fd, False)
        pending = b""
        while True:
            ended, status = os.waitpid(pid, os.WNOHANG)
            if ended:
                return 0 if stopping else os.waitstatus_to_exitcode(status)
            if stopping:
                break
            readable, writable, _ = select.select(
                [0] if not pending else [], [write_fd] if pending else [], [], 0.1)
            if readable:
                pending = os.read(0, 4096)
                if not pending:
                    stopping = True
            if writable:
                try:
                    pending = pending[os.write(write_fd, pending):]
                except BlockingIOError:
                    pass
                except BrokenPipeError:
                    break
    except OSError:
        diagnostic("notify", "bad-input")
    finally:
        os.close(write_fd)
        signal.signal(signal.SIGTERM, previous)
    # Keep the direct child alive until CloseNotification has completed, so the
    # next association cannot race its predecessor's ordinary shutdown.
    try:
        os.waitpid(pid, 0)
    except ChildProcessError:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
