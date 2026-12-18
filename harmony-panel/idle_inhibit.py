#!/usr/bin/env python3
"""Resident Keep awake listener. Hold an idle-only lock until disabled or EOF."""

import json
import os
import signal
import sys

LOGIN = "org.freedesktop.login1"
PATH = "/org/freedesktop/login1"
MANAGER = LOGIN + ".Manager"
CALL_TIMEOUT_MS = 2000
MAX_REQUEST_BYTES = 256


class Inhibitor:
    def __init__(self, gio, glib, report):
        self.gio, self.glib = gio, glib
        self.report = report
        self.cancel = gio.Cancellable()
        self.bus = None
        self.fd = None
        self.subscription = 0
        self.closed_handler = 0
        self.deadline_source = 0
        self.stopped = False

    def start(self):
        try:
            self.deadline_source = self.glib.timeout_add(3000, self.deadline)
            self.gio.bus_get(self.gio.BusType.SYSTEM, self.cancel, self.connected, None)
        except Exception as error:
            self.stop(error)

    def stop_deadline(self):
        if self.deadline_source:
            self.glib.source_remove(self.deadline_source)
            self.deadline_source = 0

    def stop(self, error=None):
        if self.stopped:
            return
        self.stopped = True
        self.cancel.cancel()
        self.stop_deadline()
        if self.fd is not None:
            os.close(self.fd)
            self.fd = None
        if self.subscription:
            self.bus.signal_unsubscribe(self.subscription)
        if self.closed_handler:
            self.bus.disconnect(self.closed_handler)
        if error is not None:
            self.report("failed", str(error)[:256])

    def connected(self, source, result, data):
        try:
            bus = self.gio.bus_get_finish(result)
            if self.stopped:
                return
            self.bus = bus
            bus.set_exit_on_close(False)
            self.closed_handler = bus.connect("closed", lambda *args: self.stop("System bus disconnected"))
            self.subscription = bus.signal_subscribe(
                "org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged",
                "/org/freedesktop/DBus", LOGIN, self.gio.DBusSignalFlags.NONE,
                lambda *args: self.stop("logind owner changed; idle lock must be reacquired"), None)
            bus.call_with_unix_fd_list(
                LOGIN, PATH, MANAGER, "Inhibit",
                self.glib.Variant("(ssss)", ("idle", "Harmony", "Keep awake enabled", "block")),
                self.glib.VariantType.new("(h)"), self.gio.DBusCallFlags.NO_AUTO_START,
                CALL_TIMEOUT_MS, None, self.cancel, self.acquired, None)
        except Exception as error:
            self.stop(error)

    def acquired(self, bus, result, data):
        try:
            reply, fds = bus.call_with_unix_fd_list_finish(result)
            fd = fds.get(reply.unpack()[0])
            if self.stopped:
                os.close(fd)
                return
            self.fd = fd
            os.set_inheritable(fd, False)
            self.stop_deadline()
            self.report("active")
        except Exception as error:
            self.stop(error)

    def deadline(self):
        self.deadline_source = 0
        self.stop("Timed out acquiring logind idle lock")
        return False


class Listener:
    def __init__(self, gio, glib):
        self.gio, self.glib = gio, glib
        self.loop = glib.MainLoop()
        self.inhibitor = None
        self.buffer = b""
        self.last_request = 0
        self.error = None

    def stop(self, error=None):
        self.error = error
        self.loop.quit()
        return False

    def send(self, request_id, state, error=""):
        try:
            print(json.dumps({"version": 1, "id": request_id, "state": state, "error": error}), flush=True)
        except OSError as failure:
            self.stop(failure)

    def receive(self, frame):
        request = json.loads(frame)
        if (
            not isinstance(request, dict)
            or type(request.get("version")) is not int
            or request["version"] != 1
            or type(request.get("id")) is not int
            or not self.last_request < request["id"] <= 2**31 - 1
            or type(request.get("enabled")) is not bool
        ):
            raise ValueError("Invalid Keep awake idle lock request")

        request_id = request["id"]
        self.last_request = request_id
        if self.inhibitor is not None:
            self.inhibitor.stop()
            self.inhibitor = None
        if not request["enabled"]:
            self.send(request_id, "inactive")
            return
        self.send(request_id, "acquiring")
        self.inhibitor = Inhibitor(
            self.gio, self.glib, lambda state, error="": self.send(request_id, state, error))
        self.inhibitor.start()

    def input_ready(self, source, condition):
        # EOF or a closed owner pipe wins over any unread intent.
        try:
            if condition & (self.glib.IO_HUP | self.glib.IO_ERR):
                return self.stop()
            data = os.read(0, MAX_REQUEST_BYTES)
            if not data:
                return self.stop()
            self.buffer += data
            while b"\n" in self.buffer:
                frame, self.buffer = self.buffer.split(b"\n", 1)
                if len(frame) >= MAX_REQUEST_BYTES:
                    raise ValueError("Oversized Keep awake idle lock request")
                self.receive(frame)
            if len(self.buffer) >= MAX_REQUEST_BYTES:
                raise ValueError("Oversized Keep awake idle lock request")
            return self.error is None
        except (OSError, ValueError) as error:
            return self.stop(error)

    def run(self):
        sources = [
            self.glib.io_add_watch(0, self.glib.PRIORITY_DEFAULT,
                                   self.glib.IO_IN | self.glib.IO_HUP | self.glib.IO_ERR,
                                   self.input_ready),
            self.glib.unix_signal_add(self.glib.PRIORITY_DEFAULT, signal.SIGTERM, self.stop),
            self.glib.unix_signal_add(self.glib.PRIORITY_DEFAULT, signal.SIGINT, self.stop),
        ]
        try:
            self.send(0, "ready")
            if self.error is None:
                self.loop.run()
        finally:
            if self.inhibitor is not None:
                self.inhibitor.stop()
            for source in sources:
                if self.glib.MainContext.default().find_source_by_id(source):
                    self.glib.source_remove(source)
        if self.error is not None:
            raise self.error


def main():
    if sys.argv[1:] != ["--serve"]:
        raise ValueError("Usage: idle_inhibit.py --serve")
    from gi.repository import Gio, GLib

    Listener(Gio, GLib).run()


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        print("keep_awake_inhibit: " + str(error)[:256], file=sys.stderr)
        sys.exit(1)
