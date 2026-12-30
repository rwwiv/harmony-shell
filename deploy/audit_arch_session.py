"""Read-only inventory of Harmony's per-user installation before Arch cutover."""

from collections import Counter
from dataclasses import dataclass
import os
from pathlib import Path
import shutil
import subprocess

from cleanup_arch_wrappers import WRAPPERS


UNITS = ("harmony-shell.service", "harmony-polkit.service", "harmony-panel.service",
         "harmony-launcher.service", "harmony-notifications.service")
UNIT_FIELDS = "Id,LoadState,ActiveState,UnitFileState,FragmentPath,DropInPaths"
HOME_WRAPPERS = (*WRAPPERS, "harmony-launcher", "harmony-menu", "tunnelctl")


@dataclass(frozen=True)
class Resident:
    pid: int
    purpose: str
    from_home: bool


def quickshell_config(args):
    for index, arg in enumerate(args):
        if arg in {b"--path", b"-p"} and index + 1 < len(args):
            return args[index + 1]
        if arg.startswith(b"--path="):
            return arg.removeprefix(b"--path=")
    return b""


def residents(home, proc=Path("/proc")):
    share = os.fsencode(home / ".local/share/harmony")
    helpers = os.fsencode(home / ".local/lib/harmony")
    wrappers = {os.fsencode(home / ".local/bin" / name) for name in HOME_WRAPPERS}
    locker_paths = {share + b"/lock.qml", b"/usr/share/harmony/lock.qml"}
    matches = []
    for process in proc.iterdir():
        if not process.name.isdecimal():
            continue
        try:
            if process.stat().st_uid != os.getuid():
                continue
            args = (process / "cmdline").read_bytes().rstrip(b"\0").split(b"\0")
        except (FileNotFoundError, ProcessLookupError, PermissionError):
            continue
        # Only disclose known Harmony paths or a role, never the full command line.
        if os.path.basename(args[0]) in {b"qs", b"quickshell"}:
            config = quickshell_config(args[1:])
            if config in locker_paths:
                matches.append(Resident(int(process.name), "locker", config.startswith(share + b"/")))
            elif config.startswith(share + b"/"):
                matches.append(Resident(int(process.name), "Quickshell config", True))
        elif any(arg in wrappers or arg in {share, helpers}
                 or arg.startswith((share + b"/", helpers + b"/")) for arg in args):
            matches.append(Resident(int(process.name), "wrapper/helper", True))
    return sorted(matches, key=lambda resident: resident.pid)


def user_units():
    result = subprocess.run(
        ["/usr/bin/systemctl", "--user", "--no-pager", "show", f"--property={UNIT_FIELDS}", *UNITS],
        capture_output=True, text=True, timeout=5,
    )
    units = []
    for block in result.stdout.strip().split("\n\n"):
        fields = dict(line.split("=", 1) for line in block.splitlines() if "=" in line)
        if fields.get("Id") in UNITS:
            units.append(fields)
    if result.returncode and not units:
        raise RuntimeError("could not query the systemd user manager")
    return units


def report(home):
    print("Harmony user-session audit (read-only):")
    for name in HOME_WRAPPERS:
        wrapper = home / ".local/bin" / name
        if os.path.lexists(wrapper):
            selected = shutil.which(name)
            detail = "first on PATH" if selected == str(wrapper) else f"PATH selects {selected or 'nothing'}"
            if name not in WRAPPERS:
                detail += "; retired, migrate bindings to harmony-ipc"
            print(f"  Home wrapper: {wrapper} ({detail})")
    try:
        for unit in user_units():
            if unit.get("LoadState") == "not-found":
                continue
            state = ", ".join(unit.get(field) or "unknown" for field in ("ActiveState", "UnitFileState"))
            print(f"  Unit: {unit['Id']} ({state}): {unit.get('FragmentPath') or 'no fragment'}")
            if unit.get("DropInPaths"):
                print(f"    Drop-ins: {unit['DropInPaths']}")
    except (OSError, RuntimeError, subprocess.TimeoutExpired) as error:
        print(f"  User units not checked: {error}")
    try:
        home_processes = Counter()
        for resident in residents(home):
            if resident.purpose == "locker":
                origin = "home runtime" if resident.from_home else "packaged runtime"
                print(f"  Running: PID {resident.pid}, locker, {origin}")
            elif resident.from_home:
                home_processes[resident.purpose] += 1
        for purpose, count in sorted(home_processes.items()):
            print(f"  Running from home: {count} process(es), {purpose}")
    except OSError as error:
        print(f"  Running Harmony processes not checked: {error}")
