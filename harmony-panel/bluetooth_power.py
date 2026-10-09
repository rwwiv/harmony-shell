"""Bound one explicit adapter power request; native QML owns observation."""

import re
import sys

from gi.repository import Gio, GLib


def set_power(bus, adapter, powered):
    if not re.fullmatch(r"hci[0-9]+", adapter) or type(powered) is not bool:
        raise ValueError("Invalid Bluetooth power request")
    bus.call_sync(
        "org.bluez",
        "/org/bluez/" + adapter,
        "org.freedesktop.DBus.Properties",
        "Set",
        GLib.Variant(
            "(ssv)", ("org.bluez.Adapter1", "Powered", GLib.Variant("b", powered))
        ),
        GLib.VariantType.new("()"),
        Gio.DBusCallFlags.NO_AUTO_START,
        2000,
        None,
    )


def main():
    if len(sys.argv) != 3 or sys.argv[2] not in ("on", "off"):
        return 2
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        set_power(bus, sys.argv[1], sys.argv[2] == "on")
    except (GLib.Error, ValueError):
        # No arbitrary D-Bus error text, addresses, or peer data in panel logs.
        print("Bluetooth power request failed", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
