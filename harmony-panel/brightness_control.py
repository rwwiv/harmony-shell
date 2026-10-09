"""Explicit connector brightness; never consult focus or fall back to another display."""

import fcntl
import hashlib
import json
import logging
import math
import os
import re
import subprocess
import sys
import time
from pathlib import Path

LOG = logging.getLogger("harmony-panel.brightness")
CONNECTOR = re.compile(
    r"(?:eDP|LVDS|DSI|DP|HDMI-A|HDMI-B|DVI-I|DVI-D|DVI-A|VGA)-[0-9]+(?:-[0-9]+)*"
)
INTERNAL = ("eDP-", "LVDS-", "DSI-")
REQUEST_SECONDS = 7


class Unsupported(ValueError):
    """No proven brightness association or supported brightness feature."""


def inventory(value):
    if not isinstance(value, list) or len(value) > 32:
        raise ValueError("Invalid monitor inventory")
    result = []
    seen = set()
    for monitor in value:
        if not isinstance(monitor, dict):
            raise TypeError("Invalid monitor entry")
        connector = monitor.get("id")
        name = monitor.get("name", connector)
        if not isinstance(connector, str) or not CONNECTOR.fullmatch(connector):
            raise ValueError("Invalid connector")
        if connector in seen or not isinstance(name, str) or len(name) > 256:
            raise ValueError("Invalid monitor name or duplicate connector")
        seen.add(connector)
        result.append({"id": connector, "name": name})
    return result


def percent(value):
    if (
        type(value) not in (int, float)
        or not math.isfinite(value)
        or not 0 <= value <= 100
    ):
        raise ValueError("Brightness must be a finite percentage from 0 to 100")
    return value


def unknown(monitor, error="", supported=False):
    return dict(
        monitor,
        supported=supported,
        available=False,
        value=None,
        error=error,
        busy=False,
    )


class Backend:
    def __init__(
        self, sys_root=Path("/sys"), runner=subprocess.run, clock=time.monotonic
    ):
        self.sys_root = Path(sys_root)
        self.runner = runner
        self.clock = clock
        self.deadline = clock() + REQUEST_SECONDS

    def connectors(self):
        return sorted((self.sys_root / "class/drm").glob("card*-*"))

    def mapping(self, connector):
        matches = [
            p
            for p in self.connectors()
            if re.sub(r"^card[0-9]+-", "", p.name) == connector
        ]
        if len(matches) != 1:
            raise Unsupported("Connector association is missing or ambiguous")
        path = matches[0]
        if (path / "status").read_text().strip() != "connected":
            raise ValueError("Display is no longer connected")
        edid = (path / "edid").read_bytes()
        if (
            len(edid) < 128
            or len(edid) % 128
            or edid[:8] != b"\x00\xff\xff\xff\xff\xff\xff\x00"
            or any(sum(edid[n : n + 128]) % 256 for n in range(0, len(edid), 128))
        ):
            raise ValueError("Display identity is unavailable")
        identity = {
            "connector": str(path.resolve(strict=True)),
            "edid": hashlib.sha256(edid).hexdigest(),
        }
        if connector.startswith(INTERNAL):
            backlights = sorted((self.sys_root / "class/backlight").glob("*"))
            direct = [
                p for p in backlights if (p / "device").resolve() == path.resolve()
            ]
            if not direct:
                gpu = (path / "device").resolve(strict=True)
                siblings = [
                    p
                    for p in self.connectors()
                    if re.sub(r"^card[0-9]+-", "", p.name).startswith(INTERNAL)
                    and (p / "device").resolve() == gpu
                ]
                direct = (
                    [p for p in backlights if (p / "device").resolve() == gpu]
                    if len(siblings) == 1
                    else []
                )
            if len(direct) != 1:
                raise Unsupported("Backlight association is missing or ambiguous")
            identity.update(
                kind="backlight", target=str(direct[0].resolve(strict=True))
            )
        else:
            ddc = (path / "ddc").resolve(strict=True)
            bus = re.fullmatch(r"i2c-([0-9]+)", ddc.name)
            if not bus:
                raise Unsupported("Connector has no exact I2C bus")
            owners = [p for p in self.connectors() if (p / "ddc").resolve() == ddc]
            if len(owners) != 1:
                raise Unsupported("I2C bus association is ambiguous")
            identity.update(kind="ddc", target=str(ddc), bus=int(bus[1]))
        return identity

    def command(self, identity, *args):
        remaining = self.deadline - self.clock()
        if remaining <= 0:
            raise TimeoutError("Brightness request deadline exceeded")
        argv = [
            "ddcutil",
            "--noconfig",
            "--bus",
            str(identity["bus"]),
            "--brief",
            *args,
        ]
        result = self.runner(
            argv,
            capture_output=True,
            text=True,
            check=False,
            timeout=min(2, remaining),
            env=dict(os.environ, LC_ALL="C"),
        )
        if len(result.stdout) > 4096:
            raise ValueError("DDC response is too large")
        output = " ".join(result.stdout.split())
        if result.returncode and not (
            args == ("getvcp", "10") and output == "VCP 10 ERR"
        ):
            diagnostic = " ".join((result.stderr or result.stdout).split())[:1024]
            raise RuntimeError(
                f"DDC operation={args[0]} bus={identity['bus']} "
                f"failed (exit {result.returncode}): {diagnostic or 'no diagnostic output'}"
            )
        return output

    def read(self, identity):
        if identity["kind"] == "backlight":
            path = Path(identity["target"])
            actual = path / "actual_brightness"
            current = int(
                (actual if actual.exists() else path / "brightness").read_text()
            )
            maximum = int((path / "max_brightness").read_text())
        else:
            output = self.command(identity, "getvcp", "10")
            if output == "VCP 10 ERR":
                raise Unsupported("Display does not support brightness VCP")
            match = re.fullmatch(r"VCP 10 C ([0-9]+) ([0-9]+)", output)
            if not match:
                raise ValueError("Invalid DDC brightness response")
            current, maximum = map(int, match.groups())
        if maximum <= 0 or not 0 <= current <= maximum:
            raise ValueError("Invalid brightness range")
        return current, maximum

    def revalidate(self, connector, identity):
        if self.mapping(connector) != identity:
            raise ValueError("Display identity changed; refresh before retrying")

    def observe(self, monitors):
        rows, identities = [], {}
        for monitor in inventory(monitors):
            supported = False
            try:
                identity = self.mapping(monitor["id"])
                supported = True
                current, maximum = self.read(identity)
                self.revalidate(monitor["id"], identity)
                rows.append(
                    dict(
                        monitor,
                        supported=True,
                        available=True,
                        value=current * 100 / maximum,
                        error="",
                        busy=False,
                    )
                )
                identities[monitor["id"]] = identity
            except (
                OSError,
                ValueError,
                RuntimeError,
                subprocess.SubprocessError,
            ) as error:
                LOG.warning("observe connector=%s error=%s", monitor["id"], error)
                rows.append(
                    unknown(
                        monitor,
                        str(error),
                        supported and not isinstance(error, Unsupported),
                    )
                )
        return {"rows": rows, "identities": identities}

    def set_brightness(self, monitors, connector, value, expected):
        monitors = inventory(monitors)
        value = percent(value)
        monitor = next((m for m in monitors if m["id"] == connector), None)
        if monitor is None or not isinstance(expected, dict):
            raise ValueError("Display is no longer available")
        supported = False
        try:
            identity = self.mapping(connector)
            if identity != expected:
                raise ValueError("Display identity changed; refresh before retrying")
            supported = True
            _, maximum = self.read(identity)
            desired = min(maximum, int(value * maximum / 100 + 0.5))
            self.revalidate(connector, identity)
            if identity["kind"] == "backlight":
                (Path(identity["target"]) / "brightness").write_text(str(desired))
            else:
                self.command(identity, "setvcp", "10", str(desired))
            self.revalidate(connector, identity)
            current, actual_max = self.read(identity)
            self.revalidate(connector, identity)
            if actual_max != maximum or current != desired:
                raise ValueError("Brightness change was not confirmed")
            return {
                "rows": [
                    dict(
                        monitor,
                        supported=True,
                        available=True,
                        value=current * 100 / actual_max,
                        error="",
                        busy=False,
                    )
                ],
                "identities": {connector: identity},
            }
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
            LOG.error("set connector=%s error=%s", connector, error)
            return {
                "rows": [
                    unknown(
                        monitor,
                        str(error),
                        supported and not isinstance(error, Unsupported),
                    )
                ],
                "identities": {},
            }


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    logging.basicConfig(
        format="harmony-panel brightness: %(message)s", level=logging.INFO
    )
    try:
        if len(argv) != 1 or len(argv[0]) > 32768:
            raise ValueError("Expected one bounded JSON request")
        request = json.loads(argv[0])
        monitors = inventory(request["monitors"])
        operation = request["operation"]
        if operation not in ("refresh", "set"):
            raise ValueError("Invalid operation")
        # One root normally owns the helper. This also excludes overlapping reloads.
        runtime = Path(os.environ["XDG_RUNTIME_DIR"])
        fd = os.open(
            runtime / "harmony-brightness.lock",
            os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW,
            0o600,
        )
        with os.fdopen(fd, "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            backend = Backend()
            result = (
                backend.observe(monitors)
                if operation == "refresh"
                else backend.set_brightness(
                    monitors, request["id"], request["percent"], request["identity"]
                )
            )
        print(json.dumps(result, allow_nan=False), flush=True)
        return 0
    except (OSError, ValueError, KeyError, TypeError) as error:
        LOG.error("request rejected error=%s", error)
        return 1


if __name__ == "__main__":
    sys.exit(main())
