"""Own the freedesktop ScreenSaver idle-inhibition interface."""

import itertools
import logging


SERVICE = "org.freedesktop.ScreenSaver"
PATHS = ("/org/freedesktop/ScreenSaver", "/ScreenSaver")
DBUS = "org.freedesktop.DBus"
DBUS_PATH = "/org/freedesktop/DBus"
LOG = logging.getLogger("harmony-idle")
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
        self.ids = itertools.count(1)
        self.bus = gio.bus_get_sync(gio.BusType.SESSION)
        self.bus.set_exit_on_close(False)
        self.bus.connect("closed", lambda *_: closed("session bus disconnected"))
        self.bus.signal_subscribe(DBUS, DBUS, "NameOwnerChanged", DBUS_PATH, None,
                                  gio.DBusSignalFlags.NONE, self.owner_changed, None)
        self.node = gio.DBusNodeInfo.new_for_xml(INTERFACE)
        for path in PATHS:
            self.bus.register_object(path, self.node.interfaces[0], self.method, None, None)
        reply = self.bus.call_sync(DBUS, DBUS_PATH, DBUS, "RequestName",
                                   glib.Variant("(su)", (SERVICE, 4)), glib.VariantType.new("(u)"),
                                   gio.DBusCallFlags.NONE, 1500, None)
        if reply.unpack()[0] != 1:
            raise ValueError(f"{SERVICE} is already owned by another process")

    def method(self, _bus, sender, _path, _interface, method, args, invocation):
        was_inhibited = bool(self.cookies)
        if method == "Inhibit":
            if len(self.cookies) >= 1024:
                invocation.return_dbus_error(DBUS + ".Error.LimitsExceeded", "Too many idle inhibitors")
                return
            cookie = next(self.ids)
            self.cookies[cookie] = sender
            invocation.return_value(self.glib.Variant("(u)", (cookie,)))
        else:
            cookie = args.unpack()[0]
            if self.cookies.get(cookie) == sender:
                del self.cookies[cookie]
            invocation.return_value(self.glib.Variant("()", ()))
        self.publish(was_inhibited)

    def owner_changed(self, _bus, _sender, _path, _interface, _signal, params, _data):
        name, old, new = params.unpack()
        if not name.startswith(":") or not old or new:
            return
        was_inhibited = bool(self.cookies)
        self.cookies = {cookie: owner for cookie, owner in self.cookies.items() if owner != name}
        self.publish(was_inhibited)

    def publish(self, previous):
        inhibited = bool(self.cookies)
        if previous != inhibited:
            LOG.info("D-Bus screensaver idle inhibition %s", "active" if inhibited else "cleared")
            self.changed(inhibited)
