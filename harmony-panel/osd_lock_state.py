"""Resident, read-only lock feedback worker, driven by JSON lines on stdin."""

import json
import signal
import subprocess
import sys

from audio_mute_led import command
from compositor_backend import lock_state


LABELS = {"caps": "Caps Lock", "num": "Num Lock"}
MAX_LINE = 4096


def read(kind, *, compositor="hyprland"):
    if kind not in LABELS:
        raise ValueError("unknown lock key")
    enabled = lock_state(compositor, kind, command)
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
        # Older observers only ran on Hyprland and omitted the compositor.
        compositor = request.get("compositor", "hyprland")
        if (request_id is None or type(request.get("version")) is not int
                or request["version"] != 1 or request.get("op") != "read"
                or not isinstance(kind, str) or kind not in LABELS
                or not isinstance(compositor, str)):
            raise ValueError("invalid request")
    except (ValueError, TypeError):
        return {"version": 1, "id": request_id, "ok": False,
                "error": {"operation": "osd_lock_read", "code": "invalid_request"}}

    try:
        text = read(kind, compositor=compositor)
        return {"version": 1, "id": request_id, "kind": kind, "ok": True, "text": text}
    except (OSError, ValueError, KeyError, TypeError, AttributeError, RuntimeError, subprocess.SubprocessError) as error:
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
