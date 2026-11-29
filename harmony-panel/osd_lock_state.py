"""Resident, read-only lock feedback worker, driven by JSON lines on stdin."""

import functools
import json
import os
from pathlib import Path
import signal
import subprocess
import sys

from audio_mute_led import child_setup


LABELS = {"caps": "Caps Lock", "num": "Num Lock", "scroll": "Scroll Lock"}
MAX_LINE = 4096


def read(kind, led_root=Path("/sys/class/leds")):
    if kind not in LABELS:
        raise ValueError("unknown lock key")
    if kind in {"caps", "num"}:
        result = subprocess.run(["hyprctl", "devices", "-j"], check=True,
                                capture_output=True, text=True, timeout=2,
                                preexec_fn=functools.partial(child_setup, os.getpid()))
        keyboards = json.loads(result.stdout)["keyboards"]
        main = [keyboard for keyboard in keyboards if keyboard.get("main")]
        if len(main) != 1 or type(main[0].get(kind + "Lock")) is not bool:
            raise ValueError("main keyboard lock state unavailable")
        enabled = main[0][kind + "Lock"]
    else:
        # Hyprland exposes Caps/Num but not Scroll Lock in its devices API.
        readings = [int(path.read_text().strip()) for path in led_root.glob("*::scrolllock/brightness")]
        if not readings or any(value not in (0, 1) for value in readings):
            raise ValueError("Scroll Lock LED state unavailable")
        enabled = any(readings)
    return LABELS[kind] + (" on" if enabled else " off")


def reply(line):
    request_id = None
    kind = None
    try:
        request = json.loads(line)
        if not isinstance(request, dict):
            raise ValueError("request must be an object")
        value = request.get("id")
        if type(value) is int and 0 < value <= 2147483647:
            request_id = value
        kind = request.get("kind")
        if (request_id is None or type(request.get("version")) is not int
                or request["version"] != 1 or request.get("op") != "read"
                or not isinstance(kind, str) or kind not in LABELS):
            raise ValueError("invalid request")
    except (ValueError, TypeError):
        return {"version": 1, "id": request_id, "ok": False,
                "error": {"operation": "osd_lock_read", "code": "invalid_request"}}

    try:
        return {"version": 1, "id": request_id, "kind": kind, "ok": True, "text": read(kind)}
    except (OSError, ValueError, KeyError, TypeError, AttributeError, subprocess.SubprocessError) as error:
        code = "timeout" if isinstance(error, subprocess.TimeoutExpired) else "read_failed"
        return {"version": 1, "id": request_id, "kind": kind, "ok": False,
                "error": {"operation": "osd_lock_read", "code": code}}


def emit(value, output):
    output.write(json.dumps(value) + "\n")
    output.flush()


def listen(source, output):
    emit({"version": 1, "type": "ready"}, output)
    while True:
        line = source.readline(MAX_LINE + 1)
        if not line:
            return 0
        if len(line) > MAX_LINE or not line.endswith("\n"):
            emit({"version": 1, "id": None, "ok": False,
                  "error": {"operation": "osd_lock_read", "code": "invalid_frame"}}, output)
            return 1
        emit(reply(line), output)


def stop(_signum, _frame):
    # SystemExit also unwinds subprocess.run, which kills and reaps its child.
    raise SystemExit(0)


def main():
    previous = signal.signal(signal.SIGTERM, stop)
    try:
        return listen(sys.stdin, sys.stdout)
    except (BrokenPipeError, UnicodeError, OSError):
        print(json.dumps({"operation": "osd_lock_listen", "error": "stream_failed"}), file=sys.stderr)
        return 1
    finally:
        signal.signal(signal.SIGTERM, previous)


if __name__ == "__main__":
    sys.exit(main())
