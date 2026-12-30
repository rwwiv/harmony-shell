"""Bridge the idle resident to logind and the standalone Harmony locker."""

import logging
import os
import signal
import subprocess
import sys
import time

from compositor_backend import resume_command
from idle_inhibitors import ScreenSaver


LOGIN = "org.freedesktop.login1"
MANAGER = LOGIN + ".Manager"
PATH = "/org/freedesktop/login1"
LOCK_DELAY_SECONDS = 3
LOG = logging.getLogger("harmony-idle")


class Session:
    def __init__(self, gio, glib, config, compositor):
        self.gio, self.glib = gio, glib
        self.resume_command = resume_command(compositor)
        self.loop = glib.MainLoop()
        self.config = config
        self.bus = gio.bus_get_sync(gio.BusType.SYSTEM)
        self.bus.set_exit_on_close(False)
        self.bus.connect("closed", lambda *_: self.fail("system bus disconnected"))
        self.delay_fd = None
        self.lock_deadline = None
        self.sleeping = False
        self.suspend_requested = False
        self.failed = False
        self.resume_timer = 0
        self.input = b""
        self.screensaver = None
        self.screensaver_inhibited = False
        self.system_inhibited = False

    def call(self, interface, method, args, result):
        return self.bus.call_sync(LOGIN, PATH, interface, method, args,
                                  self.glib.VariantType.new(result),
                                  self.gio.DBusCallFlags.NO_AUTO_START, 1500, None)

    def start(self):
        session = self.call(MANAGER, "GetSession", self.glib.Variant("(s)", ("auto",)), "(o)").unpack()[0]
        self.bus.signal_subscribe(LOGIN, MANAGER, "PrepareForSleep", PATH, None,
                                  self.gio.DBusSignalFlags.NONE, self.prepare, None)
        self.bus.signal_subscribe(LOGIN, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                                  PATH, MANAGER, self.gio.DBusSignalFlags.NONE, self.inhibitors_changed, None)
        self.bus.signal_subscribe(LOGIN, LOGIN + ".Session", "Lock", session, None,
                                  self.gio.DBusSignalFlags.NONE, lambda *_: self.request_lock(), None)
        self.bus.signal_subscribe("org.freedesktop.DBus", "org.freedesktop.DBus",
                                  "NameOwnerChanged", "/org/freedesktop/DBus", LOGIN,
                                  self.gio.DBusSignalFlags.NONE, lambda *_: self.fail("logind owner changed"), None)
        self.acquire_delay()
        self.screensaver = ScreenSaver(self.gio, self.glib, self.screensaver_changed, self.fail)
        self.read_system_inhibition()

    def idle_inhibited(self):
        return self.sleeping or self.screensaver_inhibited or self.system_inhibited

    def publish_inhibition(self):
        print("inhibited" if self.idle_inhibited() else "uninhibited", flush=True)

    def screensaver_changed(self, inhibited):
        self.screensaver_inhibited = inhibited
        self.publish_inhibition()

    def set_system_inhibition(self, value):
        inhibited = "idle" in value.split(":")
        if self.system_inhibited != inhibited:
            self.system_inhibited = inhibited
            LOG.info("logind idle inhibition %s", "active" if inhibited else "cleared")
            self.publish_inhibition()

    def read_system_inhibition(self):
        try:
            reply = self.call("org.freedesktop.DBus.Properties", "Get",
                              self.glib.Variant("(ss)", (MANAGER, "BlockInhibited")), "(v)")
            self.set_system_inhibition(reply.unpack()[0])
        except self.glib.Error as error:
            LOG.warning("could not read logind idle inhibition: %s", error)

    def inhibitors_changed(self, _bus, _sender, _path, _interface, _signal, params, _data):
        _, changed, invalidated = params.unpack()
        if "BlockInhibited" in changed:
            self.set_system_inhibition(changed["BlockInhibited"])
        elif "BlockInhibited" in invalidated:
            self.read_system_inhibition()

    def acquire_delay(self):
        if self.delay_fd is not None:
            return
        reply, fds = self.bus.call_with_unix_fd_list_sync(
            LOGIN, PATH, MANAGER, "Inhibit",
            self.glib.Variant("(ssss)", ("sleep", "Harmony", "Wait for secure session lock", "delay")),
            self.glib.VariantType.new("(h)"), self.gio.DBusCallFlags.NO_AUTO_START,
            1500, None, None)
        self.delay_fd = fds.get(reply.unpack()[0])
        os.set_inheritable(self.delay_fd, False)

    def release_delay(self):
        if self.delay_fd is not None:
            os.close(self.delay_fd)
            self.delay_fd = None

    def fail(self, message):
        LOG.error("%s", message)
        self.failed = True
        self.loop.quit()

    def run_command(self, argv, timeout, *, report=True):
        try:
            return subprocess.run(argv, capture_output=True, text=True, timeout=timeout, check=True).stdout.strip()
        except (OSError, subprocess.SubprocessError) as error:
            if report:
                detail = getattr(error, "stderr", "") or ""
                LOG.warning("command=%s failed: %s %s", argv[0], error, detail.strip()[:300])
            return None

    def secure(self):
        return self.run_command(["quickshell", "ipc", "--path", self.config, "call",
                                 "--", "lock", "secure"], 0.25, report=False) == "true"

    def request_lock(self, immediate=False):
        command = ["harmony-lock"]
        if immediate:
            command.append("--immediate")
        # The launcher queues a detached unit; secure() still checks actual
        # compositor acknowledgement before releasing the sleep inhibitor.
        return self.run_command(command, 1) is not None

    def request_suspend(self):
        if self.suspend_requested:
            return
        self.suspend_requested = True
        # Do not block the main loop: logind can emit PrepareForSleep before
        # replying, while we're still holding its delay inhibitor.
        self.bus.call(LOGIN, PATH, MANAGER, "Suspend", self.glib.Variant("(b)", (False,)),
                      self.glib.VariantType.new("()"), self.gio.DBusCallFlags.NO_AUTO_START,
                      1500, None, self.suspend_finished, None)

    def suspend_finished(self, bus, result, _data):
        self.suspend_requested = False
        try:
            bus.call_finish(result)
        except self.glib.Error as error:
            LOG.error("idle suspend request not confirmed: %s", error)

    def check_pending(self):
        if self.lock_deadline is None:
            return True
        if time.monotonic() >= self.lock_deadline:
            self.lock_deadline = None
            LOG.warning("sleep lock not confirmed before deadline; releasing delay")
            self.release_delay()
        elif self.secure():
            self.lock_deadline = None
            LOG.info("sleep lock confirmed; releasing delay")
            self.release_delay()
        return True

    def prepare(self, _bus, _sender, _path, _interface, _signal, params, _data):
        sleeping = params.unpack()[0]
        if sleeping == self.sleeping:
            return
        self.sleeping = sleeping
        # Disable both Wayland monitors across sleep. An unattended wake has
        # no input event to reset a notification that already fired.
        self.publish_inhibition()
        if self.sleeping:
            if self.resume_timer:
                self.glib.source_remove(self.resume_timer)
                self.resume_timer = 0
            self.lock_deadline = time.monotonic() + LOCK_DELAY_SECONDS
            if self.secure():
                self.lock_deadline = None
                LOG.info("sleep lock already secure; releasing delay")
                self.release_delay()
            else:
                self.request_lock(immediate=True)
        else:
            self.lock_deadline = None
            try:
                self.acquire_delay()
            except self.glib.Error as error:
                self.fail(f"could not renew sleep delay: {error}")
                return
            if self.resume_command:
                self.resume_timer = self.glib.timeout_add(1000, self.resume)

    def resume(self):
        self.resume_timer = 0
        result = self.run_command(self.resume_command, 0.35)
        if result is not None and result != "ok":
            LOG.warning("display resume not confirmed: %s", result[:300])
        return False

    def event(self, event):
        # Older idle.qml processes still send wake until the next restart.
        if event == b"wake":
            return
        if event in (b"lock", b"suspend"):
            if self.idle_inhibited():
                LOG.info("skipping idle %s: sleeping=%s screensaver=%s logind=%s",
                         event.decode(), self.sleeping, self.screensaver_inhibited, self.system_inhibited)
                return
            if event == b"lock":
                self.request_lock()
            else:
                self.request_suspend()
        else:
            self.fail("invalid idle resident event")

    def read_events(self, _fd, condition):
        if condition & (self.glib.IO_HUP | self.glib.IO_ERR):
            return self.stop()
        chunk = os.read(0, 512)
        if not chunk:
            return self.stop()
        self.input += chunk
        while b"\n" in self.input:
            event, self.input = self.input.split(b"\n", 1)
            self.event(event)
        if len(self.input) > 16:
            self.fail("oversized idle resident event")
        return not self.failed

    def stop(self):
        self.loop.quit()
        return False

    def run(self):
        try:
            self.start()
            self.glib.io_add_watch(0, self.glib.PRIORITY_DEFAULT,
                                   self.glib.IO_IN | self.glib.IO_HUP | self.glib.IO_ERR,
                                   self.read_events)
            self.glib.timeout_add(100, self.check_pending)
            self.glib.unix_signal_add(self.glib.PRIORITY_DEFAULT, signal.SIGTERM, self.stop)
            LOG.info("session idle and sleep hooks ready")
            print("ready", flush=True)
            self.loop.run()
        finally:
            self.release_delay()
        return int(self.failed)


def main():
    from gi.repository import Gio, GLib

    logging.basicConfig(level=logging.INFO, format="harmony-idle: %(levelname)s %(message)s")
    try:
        # A running older idle.qml can restart the helper during a package upgrade.
        compositor = sys.argv[2] if len(sys.argv) > 2 else "hyprland"
        return Session(Gio, GLib, sys.argv[1], compositor).run()
    except (GLib.Error, OSError, ValueError) as error:
        LOG.error("session bridge failed: %s", error)
        return 1


if __name__ == "__main__":
    sys.exit(main())
