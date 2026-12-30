"""Poll UPower and apply the low-battery power profile policy."""

import argparse
import json
import logging
import os
from pathlib import Path
import tempfile


UPOWER = "org.freedesktop.UPower"
DISPLAY = "/org/freedesktop/UPower/devices/DisplayDevice"
PROFILES = UPOWER + ".PowerProfiles"
PROFILE_PATH = "/org/freedesktop/UPower/PowerProfiles"
PROPERTIES = "org.freedesktop.DBus.Properties"
SAVER = "power-saver"
RESTORABLE = ("balanced", "performance")
LOG = logging.getLogger("harmony-power")


def load_episode(path):
    try:
        saved = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return None
    # A missing or null previous profile suppresses restoration for this episode.
    if saved is None:
        saved = {}
    if not isinstance(saved, dict) or saved.get("previous_profile") not in (None, *RESTORABLE):
        raise ValueError(f"invalid saved power profile episode: {path}")
    return {"previous_profile": saved.get("previous_profile")}


def save_episode(path, episode):
    if episode is None:
        path.unlink(missing_ok=True)
        return
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as tmp:
        try:
            json.dump(episode, tmp)
            tmp.write("\n")
            tmp.flush()
            os.fsync(tmp.fileno())
            tmp.close()
            os.replace(tmp.name, path)
        finally:
            Path(tmp.name).unlink(missing_ok=True)


def next_profile(low, recover, on_battery, percent, active, saved):
    if not on_battery or percent > recover:
        previous = saved["previous_profile"] if saved is not None else None
        return previous if active == SAVER else None, None
    if saved is not None:
        if saved["previous_profile"] is not None and active != SAVER:
            return None, {"previous_profile": None}
        return None, saved
    if percent <= low:
        if active == SAVER:
            return None, {"previous_profile": None}
        if active in RESTORABLE:
            return SAVER, {"previous_profile": active}
    return None, None


class Policy:
    def __init__(self, gio, glib, bus, path, low, recover):
        self.gio, self.glib, self.bus = gio, glib, bus
        self.path = path
        self.low, self.recover = low, recover
        self.saved = load_episode(path)

    def call(self, service, path, method, args, reply):
        return self.bus.call_sync(
            service, path, PROPERTIES, method, args, self.glib.VariantType.new(reply),
            self.gio.DBusCallFlags.NO_AUTO_START, 2000, None,
        ).unpack()

    def get(self, service, path, interface, name, expected_type):
        value, = self.call(service, path, "Get", self.glib.Variant("(ss)", (interface, name)), "(v)")
        if type(value) is not expected_type:
            raise ValueError(f"unexpected type for {interface}.{name}")
        return value

    def update(self):
        on_battery = self.get(UPOWER, "/org/freedesktop/UPower", UPOWER, "OnBattery", bool)
        percent = 0
        if on_battery:
            percent = self.get(UPOWER, DISPLAY, UPOWER + ".Device", "Percentage", float)
            if not 0 <= percent <= 100:
                raise ValueError(f"invalid battery percentage: {percent}")
        active = self.get(PROFILES, PROFILE_PATH, PROFILES, "ActiveProfile", str)
        target, episode = next_profile(self.low, self.recover, on_battery, percent, active, self.saved)

        if self.saved is None and episode is not None:
            # Remember what to restore before entering power saver.
            save_episode(self.path, episode)
            self.saved = episode
        if target is not None:
            value = self.glib.Variant("s", target)
            self.call(PROFILES, PROFILE_PATH, "Set",
                      self.glib.Variant("(ssv)", (PROFILES, "ActiveProfile", value)), "()")
            LOG.info("power profile: %s → %s", active, target)
        if episode != self.saved:
            save_episode(self.path, episode)
            self.saved = episode

    def poll(self):
        try:
            self.update()
        except (OSError, ValueError, self.glib.Error) as error:
            LOG.error("battery policy: %s", error)
        return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("low", type=int)
    parser.add_argument("recover", type=int)
    args = parser.parse_args()
    if not 0 <= args.low < args.recover < 100:
        parser.error("expected 0 <= low < recover < 100")
    logging.basicConfig(level=logging.INFO, format="harmony-power: %(levelname)s %(message)s")

    from gi.repository import Gio, GLib

    loop = GLib.MainLoop()
    cancel = Gio.Cancellable()
    failed = False

    def unavailable(error):
        nonlocal failed
        LOG.error("power policy unavailable: %s", error)
        failed = True
        loop.quit()

    def ready(_source, result):
        GLib.source_remove(deadline)
        try:
            bus = Gio.bus_get_finish(result)
            bus.set_exit_on_close(False)
            bus.connect("closed", lambda _bus, _remote, error: unavailable(error or "system bus closed"))
            if bus.is_closed():
                unavailable("system bus closed during setup")
                return
            state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
            policy = Policy(Gio, GLib, bus, state / "powermon/state.json", args.low, args.recover)
        except (OSError, ValueError, GLib.Error) as error:
            unavailable(error)
            return
        GLib.timeout_add(5000, policy.poll)
        policy.poll()

    def expire():
        cancel.cancel()
        return GLib.SOURCE_CONTINUE  # ready removes the deadline, including on cancellation.

    deadline = GLib.timeout_add(2000, expire)
    Gio.bus_get(Gio.BusType.SYSTEM, cancel, ready)
    loop.run()
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
