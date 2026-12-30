"""Resident panel controller. systemd owns SSH processes and reconnects."""

import json
import logging
import os
from pathlib import Path
import re
import stat
import sys
import tempfile

from gi.repository import Gio, GLib


MANAGER = "org.freedesktop.systemd1"
ROOT = "/org/freedesktop/systemd1"
PREFIXES = ("harmony-tunnel@", "tunnelctl@", "harmony-trial@")
UNIT_PATHS = tuple(ROOT + "/unit/" + p.replace("-", "_2d").replace("@", "_40") for p in PREFIXES)
ESCAPES = str.maketrans({"\\": "\\\\", '"': '\\"'})
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
DEFINITIONS = CONFIG / "tunnelctl"
ENVIRONMENT = CONFIG / "harmony/tunnels"
LOG = logging.getLogger("harmony-tunnels")


def valid_name(name):
    if not isinstance(name, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]{0,47}", name):
        raise ValueError("invalid tunnel name")
    return name


def definition(value):
    if not isinstance(value, dict):
        raise ValueError("expected a tunnel definition")
    name = valid_name(value.get("name"))
    host, local, remote, direction = (value.get(k) for k in ("host", "local", "remote", "direction"))
    if (direction not in ("local", "remote")
            or not all(isinstance(s, str) and s.isprintable() and 0 < len(s) <= 1024
                       for s in (host, local, remote))
            or host.startswith("-") or any(c.isspace() for c in host)):
        raise ValueError("invalid SSH destination or endpoints")
    if local.startswith("/") and remote.startswith("/"):
        if ":" in local or ":" in remote:
            raise ValueError("invalid Unix socket path")
    else:
        for port in (local, remote):
            if not port.isascii() or not port.isdecimal() or not 1 <= int(port) <= 65535:
                raise ValueError("expected two ports or two absolute socket paths")
        local, remote = str(int(local)), str(int(remote))
    return dict(name=name, host=host, local=local, remote=remote, direction=direction)


def load(path):
    item = definition(json.loads(path.read_text(encoding="utf-8")))
    if item["name"] != path.stem:
        raise ValueError("definition name does not match filename")
    return item


def environment(item):
    local, remote = item["local"], item["remote"]
    reverse = item["direction"] == "remote"
    listen, target = (remote, local) if reverse else (local, remote)
    sockets = local.startswith("/")
    forward = f"{listen}:{target}" if sockets else f"127.0.0.1:{listen}:localhost:{target}"
    fields = dict(DESTINATION=item["host"], DIRECTION=item["direction"], FORWARD=forward,
                  LOCAL_SOCKET=local if sockets and not reverse else "")
    # EnvironmentFile double quotes interpret backslashes, not shell expansions.
    return "".join(f'{key}="{value.translate(ESCAPES)}"\n' for key, value in fields.items())


def publish(path, text, *, create=False):
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    info = path.parent.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise ValueError(f"expected a private directory: {path.parent}")
    fd, temp = tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            stream.write(text)
            stream.flush()
            os.fsync(stream.fileno())
        if create:
            os.link(temp, path)  # Never replace a saved definition.
        else:
            os.replace(temp, path)
    finally:
        Path(temp).unlink(missing_ok=True)


def last_failure(name):
    path = STATE / "harmony/tunnels" / name / "failure"
    try:
        with path.open("rb") as stream:
            return {"at": os.fstat(stream.fileno()).st_mtime,
                    "message": stream.read(4096).decode(errors="replace").strip()}
    except FileNotFoundError:
        return None


def clear_legacy_listener(item):
    # A systemctl stop of the old worker could leave its Unix listener behind.
    # Only use the old record on first migration, after checking unit ownership.
    if item["direction"] != "local" or not item["local"].startswith("/"):
        return
    path = Path(item["local"])
    record = STATE / "tunnelctl" / (item["name"] + ".json")
    try:
        info = path.lstat()
        previous = json.loads(record.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return
    identity = dict(path=str(path), device=info.st_dev, inode=info.st_ino, ctimeNs=info.st_ctime_ns)
    if (stat.S_ISSOCK(info.st_mode) and info.st_uid == os.getuid()
            and isinstance(previous, dict) and previous.get("listener") == identity):
        path.unlink()


def emit(**fields):
    print(json.dumps(dict(version=1, **fields), separators=(",", ":")), flush=True)


class Controller:
    def __init__(self, bus):
        self.bus = bus
        self.pending = None
        self.previous = None
        self.connected = set()
        self.retrying = set()
        self.buffer = b""
        self.refresh_id = None
        self.loop = GLib.MainLoop()

    def call(self, method, signature="()", *args):
        return self.bus.call_sync(
            MANAGER, ROOT, MANAGER + ".Manager", method, GLib.Variant(signature, args),
            None, Gio.DBusCallFlags.NO_AUTO_START, 5000, None,
        ).unpack()

    def enabled(self, unit):
        try:
            state, = self.call("GetUnitFileState", "(s)", unit)
        except GLib.Error as error:
            if Gio.DBusError.get_remote_error(error) in (
                "org.freedesktop.DBus.Error.FileNotFound", MANAGER + ".NoSuchUnitFile",
            ):
                return False
            raise
        return state in ("enabled", "enabled-runtime")

    def units(self):
        rows, = self.call("ListUnitsByPatterns", "(asas)", [], [p + "*.service" for p in PREFIXES])
        return {row[0]: (row[3], row[4]) for row in rows}

    def conflict(self, name, units):
        for prefix, label in (("tunnelctl@", "legacy"), ("harmony-trial@", "trial")):
            unit = f"{prefix}{name}.service"
            if units.get(unit, ("inactive",))[0] not in ("inactive", "failed"):
                return label
            if self.enabled(unit):
                return label
        return None

    def row(self, item, units):
        name = item["name"]
        unit = f"harmony-tunnel@{name}.service"
        active, sub = units.get(unit, ("inactive", "dead"))
        enabled = self.enabled(unit)
        state = self.conflict(name, units)
        if state:
            enabled = True
        elif active == "active" and sub == "running":
            # Type=exec stays activating until the forwarding request succeeds.
            state = "up"
            self.connected.add(name)
            self.retrying.discard(name)
        elif sub.startswith("auto-restart"):
            self.retrying.add(name)
            state = "dropped" if name in self.connected else "failed"
        elif active == "failed" or (enabled and active == "inactive"):
            state = "dropped" if name in self.connected else "failed"
            self.retrying.discard(name)
        elif active == "activating":
            state = "connecting"
        else:
            state = "stopped"
            if not enabled:
                self.connected.discard(name)
                self.retrying.discard(name)
        return dict(item, state=state, enabled=enabled, retrying=name in self.retrying, lastFailure=last_failure(name))

    def snapshot(self, *, force=False):
        units = self.units()
        rows = []
        for path in sorted(DEFINITIONS.glob("*.json")):
            try:
                item = load(path)
            except (OSError, ValueError) as error:
                LOG.warning("ignoring invalid definition %s: %s", path.name, error)
                continue
            rows.append(self.row(item, units))
        if force or rows != self.previous:
            emit(tunnels=rows)
            self.previous = rows

    def change(self, request):
        name = valid_name(request.get("name"))
        operation = request.get("operation")
        if operation not in ("up", "down", "create"):
            raise ValueError("unknown tunnel operation")
        conflict = self.conflict(name, self.units())
        if conflict:
            raise ValueError(f"stop the {conflict} tunnel first")
        path = DEFINITIONS / f"{name}.json"
        unit = f"harmony-tunnel@{name}.service"
        if operation == "create":
            item = definition(request)
            publish(path, json.dumps(item) + "\n", create=True)
        else:
            item = load(path)
        if operation == "down":
            self.call("DisableUnitFiles", "(asb)", [unit], False)
            self.call("Reload")
            return self.call("StopUnit", "(ss)", unit, "replace")[0]
        env = ENVIRONMENT / f"{name}.env"
        if not env.exists():
            clear_legacy_listener(item)
        publish(env, environment(item))
        if not self.enabled(unit):
            self.call("EnableUnitFiles", "(asbb)", [unit], False, False)
            self.call("Reload")
        return self.call("RestartUnit", "(ss)", unit, "replace")[0]

    def request(self, line):
        value = json.loads(line)
        ident = value.get("id") if isinstance(value, dict) else None
        if type(ident) is not int or not 0 < ident <= 2147483647 or self.pending:
            raise ValueError("invalid or overlapping tunnel request")
        try:
            job = self.change(value)
        except (ValueError, OSError, GLib.Error) as error:
            LOG.error("request %d failed: %s", ident, error)
            self.snapshot(force=True)
            emit(id=ident, ok=False, error="Could not change tunnel. Check the current state.")
            return
        self.pending = (job, ident)
        self.schedule()

    def input_ready(self, fd, condition):
        try:
            data = os.read(fd, 65536)
            if not data:
                self.loop.quit()
                return False
            self.buffer += data
            while b"\n" in self.buffer:
                line, self.buffer = self.buffer.split(b"\n", 1)
                if len(line) >= 65536:
                    raise ValueError("oversized tunnel request")
                self.request(line)
            if len(self.buffer) >= 65536:
                raise ValueError("oversized tunnel request")
            return True
        except (ValueError, OSError, GLib.Error, RecursionError) as error:
            LOG.error("tunnel request failed: %s", error)
            self.loop.quit()
            return False

    def schedule(self, *_):
        if self.refresh_id is None:
            self.refresh_id = GLib.timeout_add(75, self.refresh)

    def refresh(self):
        self.refresh_id = None
        try:
            self.snapshot()
        except (GLib.Error, OSError) as error:
            LOG.error("cannot refresh tunnels: %s", error)
            self.loop.quit()
        return False

    def signal(self, _bus, _sender, path, _interface, member, params, _data):
        if member == "NameOwnerChanged":
            # Manager subscriptions belong to one owner. Reconnect through
            # the panel's retry path; never resubmit an outstanding change.
            LOG.warning("systemd user manager changed")
            self.loop.quit()
        elif member == "JobRemoved":
            _, job, unit, result = params.unpack()
            if self.pending and job == self.pending[0]:
                _, ident = self.pending
                self.pending = None
                try:
                    self.snapshot(force=True)
                except (GLib.Error, OSError) as error:
                    LOG.error("cannot confirm request %d: %s", ident, error)
                    self.loop.quit()
                    return
                ok = result == "done"
                emit(id=ident, ok=ok, error="" if ok else "Tunnel change failed. Check its details.")
            elif unit.startswith(PREFIXES):
                self.schedule()
        elif member == "UnitFilesChanged" or member == "Reloading":
            self.schedule()
        elif member in ("UnitNew", "UnitRemoved") and params.unpack()[0].startswith(PREFIXES):
            self.schedule()
        elif member == "PropertiesChanged" and path.startswith(UNIT_PATHS):
            self.schedule()

    def run(self):
        self.bus.connect("closed", lambda *_: self.loop.quit())
        self.bus.signal_subscribe("org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged",
                                  "/org/freedesktop/DBus", MANAGER, Gio.DBusSignalFlags.NONE, self.signal, None)
        for interface, member, path in ((MANAGER + ".Manager", None, ROOT),
                                        ("org.freedesktop.DBus.Properties", "PropertiesChanged", None)):
            self.bus.signal_subscribe(MANAGER, interface, member, path, None,
                                      Gio.DBusSignalFlags.NONE, self.signal, None)
        self.call("Subscribe")
        files = Gio.File.new_for_path(str(DEFINITIONS)).monitor_directory(Gio.FileMonitorFlags.NONE, None)
        files.connect("changed", self.schedule)
        self.snapshot()
        GLib.io_add_watch(0, GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR, self.input_ready)
        self.loop.run()


if __name__ == "__main__":
    logging.basicConfig(format="harmony-tunnels: %(message)s")
    try:
        Controller(Gio.bus_get_sync(Gio.BusType.SESSION, None)).run()
    except (OSError, GLib.Error) as error:
        LOG.error("controller unavailable: %s", error)
        sys.exit(1)
