"""Observe keyboard backlight changes without writing hardware or polling."""

import errno
import json
import os
import sys
from pathlib import Path

from gi.repository import Gio, GLib, GLibUnix
from keyboard_backlight import THINKPAD_LED, read_thinkpad

NAME = "org.freedesktop.UPower"
PATH = "/org/freedesktop/UPower/KbdBacklight"
INTERFACE = NAME + ".KbdBacklight"
TIMEOUT_MS = 2000
THINKPAD = Path("/sys/class/leds") / THINKPAD_LED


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

    def sample(self, changed=False, thinkpad=None, hardware_level=None):
        if thinkpad is None:
            maximum = self.read("GetMaxBrightness")
            current = self.read("GetBrightness")
        else:
            current, maximum = read_thinkpad(thinkpad)
        if (type(maximum) is not int or maximum <= 0
                or (current is not None and (type(current) is not int or not 0 <= current <= maximum))):
            raise ValueError("keyboard backlight unavailable or invalid range")
        reading = (current, maximum)
        # A queued hardware event must not present a newer software write.
        if hardware_level is not None and current != hardware_level:
            return
        # A sourced hardware event can revisit a level after a silent write.
        if hardware_level is None and reading == self.previous:
            return
        self.emit({"current": current, "maximum": maximum, "changed": changed})
        self.previous = reading

    def upower_changed(self, parameters):
        level, source = parameters.unpack()
        # Harmony writes present through their ticketed replies. A D-Bus
        # echo can arrive before or after the reply.
        if source == "internal":
            self.sample(changed=True, hardware_level=level)


def watch_thinkpad(loop, event_file, observer, report):
    fd = event_file.fileno()

    def acknowledge():
        os.lseek(fd, 0, os.SEEK_SET)
        try:
            os.read(fd, 32)
        except OSError as error:
            # No hardware event has been published yet.
            if error.errno != errno.ENODATA:
                raise

    def changed(*_args):
        try:
            acknowledge()
            observer.sample(changed=True, thinkpad=THINKPAD)
        except (OSError, ValueError) as error:
            report(error)
        return GLib.SOURCE_CONTINUE

    acknowledge()
    source = GLibUnix.fd_add_full(GLib.PRIORITY_DEFAULT, fd,
                                 GLib.IOCondition.PRI | GLib.IOCondition.ERR, changed)
    try:
        observer.sample(thinkpad=THINKPAD)
        loop.run()
    finally:
        GLib.source_remove(source)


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
        emit = lambda value: print(json.dumps(value), flush=True)
        try:
            event_file = (THINKPAD / "brightness_hw_changed").open("rb")
        except FileNotFoundError:
            event_file = None
        if event_file is not None:
            # UPower can stop tracking this LED after seeing raw Auto (3 > 2).
            with event_file:
                watch_thinkpad(loop, event_file, Observer(None, emit), report)
            return int(failed)

        connection = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        observer = Observer(connection, emit)

        def changed(_connection, _sender, _path, _interface, _signal, parameters):
            try:
                observer.upower_changed(parameters)
            except (GLib.Error, ValueError) as error:
                report(error)

        def owner_changed(_connection, _sender, _path, _interface, _signal, parameters):
            if parameters.unpack()[0] == NAME:
                report("UPower owner changed; reconnecting")

        # Subscribe before the baseline read so an intervening hotkey isn't lost.
        subscriptions.append(connection.signal_subscribe(
            NAME, INTERFACE, "BrightnessChangedWithSource", PATH, None,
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
