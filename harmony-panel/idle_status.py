"""Observe hypridle and reuse the user's idle-toggle, never create an inhibitor."""

import json
import subprocess
import sys
from pathlib import Path

from dnd_status import run


def read(runner=run):
    output = runner(
        [
            "systemctl",
            "--user",
            "show",
            "hypridle.service",
            "--property=LoadState",
            "--property=ActiveState",
        ]
    )
    properties = dict(line.split("=", 1) for line in output.splitlines() if "=" in line)
    if properties.get("LoadState") != "loaded" or properties.get("ActiveState") not in {
        "active",
        "inactive",
    }:
        raise ValueError("hypridle unavailable or transitioning")
    return properties["ActiveState"] == "inactive"


def collect(toggle=False, runner=run):
    errors = []
    enabled = None
    try:
        enabled = read(runner)
    except (OSError, subprocess.SubprocessError, ValueError):
        errors.append(
            "Idle inhibition unavailable; hypridle status could not be confirmed."
        )
    if toggle and enabled is not None:
        expected = not enabled
        try:
            runner([str(Path.home() / ".local/bin/idle-toggle")])
        except (OSError, subprocess.SubprocessError):
            errors.append("Idle inhibition action failed.")
        try:
            enabled = read(runner)
            if enabled != expected:
                errors.append("Idle inhibition change was not confirmed.")
        except (OSError, subprocess.SubprocessError, ValueError):
            enabled = None
            errors.append("Could not read hypridle state after action.")
        try:
            runner(["pkill", "-SIGRTMIN+9", "waybar"])
        except subprocess.CalledProcessError as error:
            if error.returncode != 1:
                errors.append("Could not refresh Waybar idle status.")
        except (OSError, subprocess.SubprocessError):
            errors.append("Could not refresh Waybar idle status.")
    return {"enabled": enabled, "error": " ".join(errors)}


if __name__ == "__main__":
    result = collect(toggle=sys.argv[1:] == ["--toggle"])
    if result["error"]:
        print(
            json.dumps({"operation": "idle", "error": result["error"]}), file=sys.stderr
        )
    print(json.dumps(result), flush=True)
