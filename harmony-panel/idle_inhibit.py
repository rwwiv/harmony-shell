#!/usr/bin/env python3
"""Hold one logind idle-only lock until stdin closes or this process exits."""

import json
import os
import signal
import sys

LOGIN = "org.freedesktop.login1"
PATH = "/org/freedesktop/login1"
MANAGER = LOGIN + ".Manager"
CALL_TIMEOUT_MS = 2000


class Inhibitor:
    def __init__(self, gio, glib):
        self.gio, self.glib = gio, glib
        self.loop = glib.MainLoop()
        self.cancel = gio.Cancellable()
        self.bus = None
        self.fd = None
        self.subscription = None
        self.failed = False
        self.stopped = False

    def stop(self, error=None):
        if self.stopped:
            return False
        self.stopped = True
        if error:
            self.failed = True
        self.cancel.cancel()
        try:
            if self.fd is not None:
                os.close(self.fd)
                self.fd = None
        finally:
            self.loop.quit()
        if error:
            try:
                print(json.dumps({"operation": "keep_awake_inhibit", "error": str(error)[:1024]}),
                      file=sys.stderr, flush=True)
            except OSError:
                # The owner may have closed both pipes. Never let logging keep a lock alive.
                pass
        return False

    def connected(self, source, result, data):
        try:
            self.bus = self.gio.bus_get_finish(result)
            if self.stopped:
                return
            self.bus.set_exit_on_close(False)
            self.bus.connect("closed", lambda *args: self.stop("System bus disconnected"))
            self.subscription = self.bus.signal_subscribe(
                "org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged",
                "/org/freedesktop/DBus", LOGIN, self.gio.DBusSignalFlags.NONE,
                lambda *args: self.stop("logind owner changed; idle lock must be reacquired"), None)
            self.bus.call_with_unix_fd_list(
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
            print(json.dumps({"version": 1, "active": True}), flush=True)
        except Exception as error:
            self.stop(error)

    def input_ready(self, source, condition):
        # No commands are accepted. EOF ties the lock to the owning QML process.
        try:
            if condition & (self.glib.IO_HUP | self.glib.IO_ERR) or not os.read(0, 4096):
                return self.stop()
            return self.stop("Unexpected input to idle lock holder")
        except OSError as error:
            return self.stop(error)

    def deadline(self):
        if self.fd is None:
            self.stop("Timed out acquiring logind idle lock")
        return False

    def run(self):
        sources = [
            self.glib.io_add_watch(0, self.glib.IO_IN | self.glib.IO_HUP | self.glib.IO_ERR,
                                  self.input_ready),
            self.glib.unix_signal_add(self.glib.PRIORITY_DEFAULT, signal.SIGTERM, self.stop),
            self.glib.unix_signal_add(self.glib.PRIORITY_DEFAULT, signal.SIGINT, self.stop),
        ]
        sources.append(self.glib.timeout_add(3000, self.deadline))
        try:
            self.gio.bus_get(self.gio.BusType.SYSTEM, self.cancel, self.connected, None)
            self.loop.run()
        finally:
            self.stop()
            if self.subscription is not None:
                self.bus.signal_unsubscribe(self.subscription)
            for source in sources:
                if self.glib.MainContext.default().find_source_by_id(source):
                    self.glib.source_remove(source)
        return int(self.failed)


def main():
    from gi.repository import Gio, GLib

    return Inhibitor(Gio, GLib).run()


if __name__ == "__main__":
    sys.exit(main())
