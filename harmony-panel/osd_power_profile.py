"""Publish confirmed ActiveProfile transitions from the system bus, read-only."""

import json
import logging

from gi.repository import Gio, GLib


SERVICE = "org.freedesktop.UPower.PowerProfiles"
PATH = "/org/freedesktop/UPower/PowerProfiles"
PROPERTY = "ActiveProfile"
LOG = logging.getLogger("harmony-power-osd")


class Observer:
    def __init__(self, proxy):
        self.owner = None
        self.profile = None
        proxy.connect("g-properties-changed", self.changed)
        self.observe(proxy)

    def changed(self, proxy, changed, invalidated):
        if changed.lookup_value(PROPERTY, None) is not None or PROPERTY in invalidated:
            self.observe(proxy)

    def observe(self, proxy):
        owner = proxy.get_name_owner()
        value = proxy.get_cached_property(PROPERTY) if owner else None
        profile = value.unpack() if value is not None else None
        if value is not None and (
            not isinstance(profile, str) or not profile.strip()
            or not profile.isprintable() or len(profile.encode("utf-16-le")) > 320
        ):
            LOG.warning("ignoring invalid ActiveProfile from %s", owner)
            profile = None

        # The proxy also emits property changes while rebuilding its cache
        # after a daemon restart. A new owner establishes a silent baseline.
        if owner == self.owner and self.profile and profile and profile != self.profile:
            print(json.dumps({"version": 1, "profile": profile}), flush=True)
        self.owner, self.profile = owner, profile


def main():
    logging.basicConfig(level=logging.INFO, format="harmony-power-osd: %(levelname)s %(message)s")
    loop = GLib.MainLoop()
    cancel = Gio.Cancellable()
    failed = False

    def bus_closed(_bus, _remote, error):
        nonlocal failed
        LOG.error("system bus closed: %s", error)
        failed = True
        loop.quit()

    def ready(_source, result):
        nonlocal failed
        GLib.source_remove(deadline)
        try:
            proxy = Gio.DBusProxy.new_for_bus_finish(result)
        except GLib.Error as error:
            LOG.error("cannot subscribe to %s: %s", SERVICE, error)
            failed = True
            loop.quit()
            return
        bus = proxy.get_connection()
        bus.set_exit_on_close(False)
        bus.connect("closed", bus_closed)
        if bus.is_closed():
            bus_closed(bus, False, "closed during setup")
            return
        Observer(proxy)
        # Keep the proxy and its signal subscription alive for the loop.
        proxies.append(proxy)

    def expire():
        cancel.cancel()
        return GLib.SOURCE_CONTINUE  # ready removes the source, including on cancellation.

    proxies = []
    deadline = GLib.timeout_add(5000, expire)
    Gio.DBusProxy.new_for_bus(
        Gio.BusType.SYSTEM,
        Gio.DBusProxyFlags.DO_NOT_AUTO_START | Gio.DBusProxyFlags.GET_INVALIDATED_PROPERTIES,
        None, SERVICE, PATH, SERVICE, cancel, ready,
    )
    loop.run()
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
