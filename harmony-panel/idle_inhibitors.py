"""Own the freedesktop ScreenSaver idle-inhibition interface."""

import json
import logging
import os
from pathlib import Path


SERVICE = "org.freedesktop.ScreenSaver"
PATHS = ("/org/freedesktop/ScreenSaver", "/ScreenSaver")
DBUS = "org.freedesktop.DBus"
DBUS_PATH = "/org/freedesktop/DBus"
LOG = logging.getLogger("harmony-idle")
MAX_COOKIES = 1024
MAX_ID = 2**32 - 1
INTERFACE = """
<node>
  <interface name="org.freedesktop.ScreenSaver">
    <method name="Inhibit">
      <arg name="application" type="s" direction="in"/>
      <arg name="reason" type="s" direction="in"/>
      <arg name="cookie" type="u" direction="out"/>
    </method>
    <method name="UnInhibit">
      <arg name="cookie" type="u" direction="in"/>
    </method>
  </interface>
</node>
"""


class ScreenSaver:
    def __init__(self, gio, glib, changed, closed):
        self.glib = glib
        self.changed = changed
        self.cookies = {}
        self.next_id = 1
        self.registry = None
        self.bus_id = None
        self.bus = gio.bus_get_sync(gio.BusType.SESSION)
        self.bus.set_exit_on_close(False)
        self.bus.connect("closed", lambda *_: closed("session bus disconnected"))
        self.bus.signal_subscribe(DBUS, DBUS, "NameOwnerChanged", DBUS_PATH, None,
                                  gio.DBusSignalFlags.NONE, self.owner_changed, None)
        self.node = gio.DBusNodeInfo.new_for_xml(INTERFACE)
        for path in PATHS:
            self.bus.register_object(path, self.node.interfaces[0], self.method, None, None)
        self.flags = gio.DBusCallFlags.NONE
        if self.query("RequestName", "(u)", glib.Variant("(su)", (SERVICE, 4))) != 1:
            raise ValueError(f"{SERVICE} is already owned by another process")
        # Only the name owner may touch the registry. Subscribe before taking
        # the live-name snapshot so a concurrent disconnect is not missed.
        self.restore()

    def query(self, method, result, args=None):
        return self.bus.call_sync(DBUS, DBUS_PATH, DBUS, method, args,
                                  self.glib.VariantType.new(result), self.flags, 1500, None).unpack()[0]

    def restore(self):
        runtime = os.environ.get("XDG_RUNTIME_DIR", "")
        if not os.path.isabs(runtime):
            LOG.warning("no runtime directory; screensaver inhibitors are memory-only")
            return

        self.registry = Path(runtime) / "harmony" / "screensaver-inhibitors.json"
        try:
            self.bus_id = self.query("GetId", "(s)")
            with self.registry.open("rb") as stream:
                saved = json.loads(stream.read(512 * 1024))
            if not isinstance(saved, dict) or saved.get("bus") != self.bus_id:
                raise ValueError("invalid registry or different session bus")
            entries = saved.get("cookies")
            if not isinstance(entries, list) or len(entries) > MAX_COOKIES:
                raise ValueError("invalid inhibitor list")
            live = set(self.query("ListNames", "(as)"))
            restored = {}
            for entry in entries:
                if not isinstance(entry, list) or len(entry) != 2:
                    raise ValueError("invalid inhibitor entry")
                cookie, owner = entry
                if (type(cookie) is not int or not 1 <= cookie <= MAX_ID
                        or not isinstance(owner, str) or not owner.startswith(":") or cookie in restored):
                    raise ValueError("invalid inhibitor cookie or owner")
                if owner in live:
                    restored[cookie] = owner
        except FileNotFoundError:
            return
        except (OSError, ValueError, RecursionError, self.glib.Error) as error:
            LOG.warning("discarding screensaver inhibitor registry: %s", error)
            self.save()
            return
        self.cookies = restored
        self.next_id = max(restored, default=0) % MAX_ID + 1
        if len(restored) != len(entries):
            self.save()
        if restored:
            LOG.info("restored %d screensaver inhibitors", len(restored))
            self.publish(False)

    def save(self):
        path = self.registry
        if path is None:
            return
        try:
            if not self.cookies or not self.bus_id:
                path.unlink(missing_ok=True)
                return
            path.parent.mkdir(mode=0o700, exist_ok=True)
            data = json.dumps({"bus": self.bus_id, "cookies": list(self.cookies.items())}).encode()
            self.glib.file_set_contents_full(str(path), data, self.glib.FileSetContentsFlags.CONSISTENT, 0o600)
        except (OSError, self.glib.Error) as error:
            LOG.warning("could not save screensaver inhibitors: %s", error)
            # A stale cookie could suppress locking after its owner released it.
            try:
                path.unlink(missing_ok=True)
            except OSError as cleanup:
                LOG.error("could not remove stale inhibitor registry: %s", cleanup)

    def method(self, _bus, sender, _path, _interface, method, args, invocation):
        was_inhibited = bool(self.cookies)
        if method == "Inhibit":
            if len(self.cookies) >= MAX_COOKIES:
                invocation.return_dbus_error(DBUS + ".Error.LimitsExceeded", "Too many idle inhibitors")
                return
            while self.next_id in self.cookies:
                self.next_id = self.next_id % MAX_ID + 1
            cookie = self.next_id
            self.next_id = cookie % MAX_ID + 1
            self.cookies[cookie] = sender
            self.save()
            invocation.return_value(self.glib.Variant("(u)", (cookie,)))
        else:
            cookie = args.unpack()[0]
            if self.cookies.get(cookie) == sender:
                del self.cookies[cookie]
                self.save()
            invocation.return_value(self.glib.Variant("()", ()))
        self.publish(was_inhibited)

    def owner_changed(self, _bus, _sender, _path, _interface, _signal, params, _data):
        name, old, new = params.unpack()
        if not name.startswith(":") or not old or new or name not in self.cookies.values():
            return
        self.cookies = {cookie: owner for cookie, owner in self.cookies.items() if owner != name}
        self.save()
        self.publish(True)

    def publish(self, previous):
        inhibited = bool(self.cookies)
        if previous != inhibited:
            LOG.info("D-Bus screensaver idle inhibition %s", "active" if inhibited else "cleared")
            self.changed(inhibited)
