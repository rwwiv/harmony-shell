"""Event-driven low-battery profile policy using UPower and PowerProfiles."""

import argparse
import json
import logging
import math
import os
from pathlib import Path
import signal
import subprocess
import tempfile


UPOWER = "org.freedesktop.UPower"
DISPLAY = "/org/freedesktop/UPower/devices/DisplayDevice"
DEVICE = UPOWER + ".Device"
PROFILES = UPOWER + ".PowerProfiles"
PROFILE_PATH = "/org/freedesktop/UPower/PowerProfiles"
PROPERTIES = "org.freedesktop.DBus.Properties"
SAVER = "power-saver"
RESTORABLE = ("balanced", "performance")
LOG = logging.getLogger("harmony-power")


class Episode:
    def __init__(self, path):
        self.path = path
        try:
            value = json.loads(path.read_text())
        except FileNotFoundError:
            value = None
        if value is not None and (
            not isinstance(value, dict)
            or set(value) != {"previous", "pending"}
            or value["previous"] not in (None, *RESTORABLE)
            or type(value["pending"]) is not bool
            or (value["pending"] and value["previous"] is None)
        ):
            raise ValueError("invalid saved power profile episode")
        self.value = value

    def save(self, previous=None, *, clear=False, pending=False):
        value = None if clear else {"previous": previous, "pending": pending}
        if clear:
            self.path.unlink(missing_ok=True)
        else:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            with tempfile.NamedTemporaryFile(mode="w", dir=self.path.parent, delete=False) as tmp:
                try:
                    json.dump(value, tmp)
                    tmp.write("\n")
                    tmp.flush()
                    os.fsync(tmp.fileno())
                    tmp.close()
                    os.replace(tmp.name, self.path)
                finally:
                    Path(tmp.name).unlink(missing_ok=True)
        self.value = value


class Policy:
    def __init__(self, episode, read_profile, write_profile, low, recover):
        self.episode = episode
        self.read_profile = read_profile
        self.write_profile = write_profile
        self.low, self.recover = low, recover

    def update(self, on_battery, percent):
        recovered = not on_battery or (percent is not None and percent > self.recover)
        saved = self.episode.value
        if saved is not None:
            previous = saved["previous"]
            if saved["pending"]:
                # After an interruption we can't distinguish our own write
                # from an external choice. Never restore from an unconfirmed write.
                self.episode.save(clear=recovered)
                LOG.warning("unconfirmed saver transition; not restoring a previous profile")
            elif previous is not None:
                if self.read_profile() != SAVER:
                    self.episode.save(clear=recovered)
                    LOG.info("external profile change; restoration cancelled")
                elif recovered:
                    self.write_profile(previous)
                    self.episode.save(clear=True)
                    LOG.info("restored profile=%s", previous)
            elif recovered:
                self.episode.save(clear=True)
            return
        if on_battery and percent is not None and percent <= self.low:
            previous = self.read_profile()
            if previous == SAVER:
                self.episode.save()
                return
            self.episode.save(previous, pending=True)
            self.write_profile(SAVER)
            self.episode.save(previous)
            LOG.info("low battery percent=%.1f profile=%s previous=%s", percent, SAVER, previous)


class Monitor:
    def __init__(self, gio, glib, episode, low, recover):
        self.gio, self.glib = gio, glib
        self.loop = glib.MainLoop()
        self.bus = gio.bus_get_sync(gio.BusType.SYSTEM)
        self.bus.set_exit_on_close(False)
        self.bus.connect("closed", self.bus_closed)
        self.policy = Policy(episode, self.read_profile, self.write_profile, low, recover)
        self.queued = 0
        self.failed = False

    def bus_closed(self, *_args):
        LOG.error("system bus closed")
        self.failed = True
        self.loop.quit()

    def call(self, service, path, method, args, result):
        return self.bus.call_sync(service, path, PROPERTIES, method, args,
                                  self.glib.VariantType.new(result),
                                  self.gio.DBusCallFlags.NO_AUTO_START, 1500, None).unpack()

    def get(self, service, path, interface, name):
        return self.call(service, path, "Get", self.glib.Variant("(ss)", (interface, name)), "(v)")[0]

    def read_profile(self):
        value = self.get(PROFILES, PROFILE_PATH, PROFILES, "ActiveProfile")
        if value not in (SAVER, *RESTORABLE):
            raise ValueError(f"unknown active profile: {value}")
        return value

    def write_profile(self, profile):
        value = self.glib.Variant("s", profile)
        self.call(PROFILES, PROFILE_PATH, "Set",
                  self.glib.Variant("(ssv)", (PROFILES, "ActiveProfile", value)), "()")
        if self.read_profile() != profile:
            raise ValueError(f"profile write not confirmed: {profile}")

    def reconcile(self):
        self.queued = 0
        try:
            on_battery = self.get(UPOWER, "/org/freedesktop/UPower", UPOWER, "OnBattery")
            percent = None
            if on_battery:
                values = self.call(UPOWER, DISPLAY, "GetAll", self.glib.Variant("(s)", (DEVICE,)), "(a{sv})")[0]
                reading = values.get("Percentage")
                if (values.get("Type") == 2 and values.get("IsPresent") is True
                        and isinstance(reading, (int, float)) and math.isfinite(reading) and 0 <= reading <= 100):
                    percent = reading
            self.policy.update(on_battery, percent)
        except (OSError, ValueError, self.glib.Error) as error:
            LOG.error("profile policy reconciliation failed: %s", error)
        return False

    def queue(self, *_args):
        if not self.queued:
            self.queued = self.glib.timeout_add(100, self.reconcile)

    def changes(self, _bus, _sender, _path, _interface, _signal, params, _data):
        interface, changed, invalidated = params.unpack()
        relevant = {UPOWER: {"OnBattery"}, DEVICE: {"Percentage", "IsPresent", "Type"},
                    PROFILES: {"ActiveProfile"}}
        if relevant.get(interface, set()).intersection((*changed, *invalidated)):
            self.queue()

    def stop(self):
        self.loop.quit()
        return False

    def run(self):
        for service, path, interface in ((UPOWER, "/org/freedesktop/UPower", UPOWER),
                                         (UPOWER, DISPLAY, DEVICE), (PROFILES, PROFILE_PATH, PROFILES)):
            self.bus.signal_subscribe(service, PROPERTIES, "PropertiesChanged", path, interface,
                                      self.gio.DBusSignalFlags.NONE, self.changes, None)
        for service in (UPOWER, PROFILES):
            self.bus.signal_subscribe("org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged",
                                      "/org/freedesktop/DBus", service, self.gio.DBusSignalFlags.NONE,
                                      self.queue, None)
        self.glib.unix_signal_add(self.glib.PRIORITY_DEFAULT, signal.SIGTERM, self.stop)
        LOG.info("watching battery and profile changes low=%d recover=%d",
                 self.policy.low, self.policy.recover)
        self.queue()
        self.loop.run()
        return int(self.failed)


def main():
    from gi.repository import Gio, GLib

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("low", type=int)
    parser.add_argument("recover", type=int)
    args = parser.parse_args()
    if not 0 <= args.low < args.recover < 100:
        parser.error("expected 0 <= low < recover < 100")
    logging.basicConfig(level=logging.INFO, format="harmony-power: %(levelname)s %(message)s")
    try:
        legacy = subprocess.run(["systemctl", "--user", "show", "--property=ActiveState",
                                 "--value", "powermon.service"], capture_output=True, text=True,
                                timeout=2, check=True).stdout.strip()
        if legacy not in ("inactive", "failed"):
            raise ValueError("stop powermon.service before enabling Harmony's power policy")
        state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
        return Monitor(Gio, GLib, Episode(state / "harmony/power.json"), args.low, args.recover).run()
    except (OSError, ValueError, GLib.Error, subprocess.SubprocessError) as error:
        LOG.error("power policy unavailable: %s", error)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
