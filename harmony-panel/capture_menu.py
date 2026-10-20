"""Explicit capture commands; opening never probes or changes recording state."""

import json
import subprocess
import sys
import time

from session_menu import execute, open_menu


def wait_for_overlay_release():
    """Require compositor acknowledgement, not only QML's requested visibility."""

    def contains_overlay(value):
        if isinstance(value, dict):
            return value.get("namespace") in {
                "harmony-capture", "harmony-notifications", "harmony-notification-list"
            } or any(
                contains_overlay(item) for item in value.values()
            )
        if isinstance(value, list):
            return any(contains_overlay(item) for item in value)
        return False

    deadline = time.monotonic() + 2
    while time.monotonic() < deadline:
        result = subprocess.run(
            ["hyprctl", "-j", "layers"],
            capture_output=True,
            text=True,
            timeout=1,
            check=False,
        )
        if result.returncode:
            raise RuntimeError("Could not confirm capture overlay release")
        layers = json.loads(result.stdout)
        if not isinstance(layers, dict):
            # Malformed external data is an operational failure, not caller misuse.
            raise RuntimeError("Invalid compositor layer response")  # noqa: TRY004
        if not contains_overlay(layers):
            return
        time.sleep(0.05)
    raise RuntimeError("Capture or notification overlay is still mapped; capture cancelled")


def command(mode, desktop=False, microphone=False):
    if mode == "screenshot":
        return ["capture-screenshot"]
    if mode == "record":
        return (
            ["capture-screenrecording", "--start-only"]
            + (["--with-desktop-audio"] if desktop else [])
            + (["--with-microphone-audio"] if microphone else [])
        )
    if mode == "text":
        return ["capture-text-extraction"]
    if mode == "color":
        return ["hyprpicker", "-a"]
    raise ValueError("Unknown capture mode: " + mode)


def main():
    try:
        if sys.argv[1:] == ["open"]:
            open_menu("capture", "open")
        elif (
            len(sys.argv) == 5
            and sys.argv[1] == "run"
            and all(flag in ("true", "false") for flag in sys.argv[3:5])
        ):
            # Selection is interactive. A short launcher timeout would kill the
            # picker while the user is choosing. Successful recorders detach.
            argv = command(sys.argv[2], sys.argv[3] == "true", sys.argv[4] == "true")
            wait_for_overlay_release()
            execute(argv, timeout=600)
        else:
            raise ValueError("Usage: capture_menu.py open | run MODE DESKTOP MIC")
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        print("harmony-panel capture: " + str(exc), file=sys.stderr, flush=True)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
