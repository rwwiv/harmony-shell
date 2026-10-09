"""Bounded Mako readback and the existing desktop DND action. Never activate Mako."""

import json
import subprocess
import sys
from pathlib import Path


def run(command):
    return subprocess.run(
        ["timeout", "--kill-after=1s", "5s", *command],
        capture_output=True,
        text=True,
        timeout=8,
        check=True,
    ).stdout


def read(runner=run):
    value = json.loads(
        runner(
            [
                "busctl",
                "--user",
                "--auto-start=no",
                "--timeout=2s",
                "--json=short",
                "call",
                "org.freedesktop.Notifications",
                "/fr/emersion/Mako",
                "fr.emersion.Mako",
                "ListModes",
            ]
        )
    )
    if (
        not isinstance(value, dict)
        or value.get("type") != "as"
        or not isinstance(value.get("data"), list)
        or len(value["data"]) != 1
        or not isinstance(value["data"][0], list)
        or not all(isinstance(mode, str) for mode in value["data"][0])
    ):
        raise ValueError("Invalid Mako modes")
    return "do-not-disturb" in value["data"][0]


def collect(toggle=False, runner=run):
    errors = []
    enabled = None
    try:
        enabled = read(runner)
    except (OSError, subprocess.SubprocessError, ValueError):
        errors.append("Could not read Mako modes.")
    # A failed initial read must never become a blind toggle.
    if toggle and enabled is not None:
        expected = not enabled
        try:
            runner([str(Path.home() / ".local/bin/dnd-toggle")])
        except (OSError, subprocess.SubprocessError):
            errors.append("DND action failed; desktop metadata may be out of sync.")
        try:
            enabled = read(runner)
            if enabled != expected:
                errors.append("DND change was not confirmed.")
        except (OSError, subprocess.SubprocessError, ValueError):
            enabled = None
            errors.append("Could not read Mako modes after DND action.")
        # The existing helper signals Waybar only after metadata succeeds.
        # Refresh it after partial failures too, without toggling again.
        try:
            runner(["pkill", "-SIGRTMIN+8", "waybar"])
        except subprocess.CalledProcessError as error:
            if error.returncode != 1:  # No running Waybar is normal.
                errors.append("Could not refresh Waybar DND status.")
        except (OSError, subprocess.SubprocessError):
            errors.append("Could not refresh Waybar DND status.")
    return {"enabled": enabled, "error": " ".join(errors)}


def main():
    result = collect(toggle=sys.argv[1:] == ["--toggle"])
    if result["error"]:
        print(
            json.dumps({"operation": "dnd", "error": result["error"]}), file=sys.stderr
        )
    print(json.dumps(result), flush=True)


if __name__ == "__main__":
    main()
