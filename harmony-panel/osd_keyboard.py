"""Observe UPower keyboard brightness without writing hardware or polling."""

import json
import sys

from gi.repository import Gio, GLib


NAME = "org.freedesktop.UPower"
PATH = "/org/freedesktop/UPower/KbdBacklight"
INTERFACE = NAME + ".KbdBacklight"
TIMEOUT_MS = 2000


class Observer:
    def __init__(self, connection, emit):
        self.connection = connection
        self.emit = emit
        self.previous = None

    def read(self, method):
        return self.connection.call_sync(
            NAME, PATH, INTERFACE, method, None, GLib.VariantType.new("(i)"),
            Gio.DBusCallFlags.NONE, TIMEOUT_MS, None,
        ).unpack()[0]

    def sample(self, changed=False):
        maximum = self.read("GetMaxBrightness")
        current = self.read("GetBrightness")
        if type(maximum) is not int or type(current) is not int or not 0 <= current <= maximum or maximum <= 0:
            raise ValueError("keyboard backlight unavailable or invalid range")
        reading = (current, maximum)
        if reading != self.previous:
            self.emit({"current": current, "maximum": maximum, "changed": changed})
            self.previous = reading


def main():
    loop = GLib.MainLoop()
    connection = None
    subscriptions = []
    failed = False

    def report(error):
        nonlocal failed
        failed = True
        print(json.dumps({"operation": "osd_keyboard_observe", "error": str(error),
                          "retry_seconds": 30}), file=sys.stderr, flush=True)
        loop.quit()

    try:
        connection = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        observer = Observer(connection, lambda value: print(json.dumps(value), flush=True))

        def changed(*_args):
            try:
                observer.sample(changed=True)
            except (GLib.Error, ValueError) as error:
                report(error)

        def owner_changed(_connection, _sender, _path, _interface, _signal, parameters):
            if parameters.unpack()[0] == NAME:
                report("UPower owner changed; reconnecting")

        # Subscribe before the baseline read. Queued duplicate signals stay quiet.
        subscriptions.append(connection.signal_subscribe(
            NAME, INTERFACE, "BrightnessChanged", PATH, None,
            Gio.DBusSignalFlags.NONE, changed,
        ))
        subscriptions.append(connection.signal_subscribe(
            "org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged",
            "/org/freedesktop/DBus", NAME, Gio.DBusSignalFlags.NONE, owner_changed,
        ))
        observer.sample()
        loop.run()
    except (GLib.Error, ValueError, OSError) as error:
        report(error)
    except KeyboardInterrupt:
        pass
    finally:
        if connection:
            for subscription in subscriptions:
                connection.signal_unsubscribe(subscription)
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
