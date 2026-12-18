#!/usr/bin/env python3
"""EasyEffects preset bridge over its local socket. Never starts EasyEffects.

`status` reports whether the EasyEffects server is listening, the local presets
for each pipeline and the last loaded preset. `load <output|input> <name>` loads
one existing local preset and confirms it through the server's readback.
Writes one JSON object to stdout; diagnostics go to stderr.
"""

import json
import os
import socket
import sys
import time
from pathlib import Path

KINDS = ("output", "input")
MAX_PRESETS = 512
# The server accepts names matching ^[^\n]{1,100}$ for load_preset.
MAX_NAME = 100
SOCKET_TIMEOUT = 0.5
CONFIRM_SECONDS = 2.0


def socket_path():
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    return Path(runtime) / "EasyEffectsServer" if runtime else None


def presets_dir(kind):
    data = os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local/share")
    return Path(data) / "easyeffects" / kind


def valid_name(name):
    return 0 < len(name) <= MAX_NAME and "\n" not in name


def presets(kind):
    """Local preset names, as `easyeffects --presets` lists them, sorted for display."""
    try:
        entries = sorted(presets_dir(kind).glob("*.json"), key=lambda p: p.stem.casefold())
    except OSError:
        return []
    return [p.stem for p in entries if p.is_file() and valid_name(p.stem)][:MAX_PRESETS]


def request(message, reply):
    """One request per connection, matching the server's line protocol."""
    path = socket_path()
    if path is None:
        raise ConnectionError("XDG_RUNTIME_DIR unset")
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
        client.settimeout(SOCKET_TIMEOUT)
        client.connect(str(path))
        client.sendall(message.encode())
        if not reply:
            return ""
        data = b""
        try:
            while len(data) < 4096:
                chunk = client.recv(4096)
                if not chunk:
                    break
                data += chunk
                if b"\n" in chunk:
                    break
        except socket.timeout:
            pass
        return data.decode("utf-8", "replace").strip()


def last_loaded(kind):
    return request(f"get_last_loaded_preset:{kind}\n", True)


def running():
    try:
        request("", False)
        return True
    except OSError:
        return False


def status():
    if not running():
        return {"version": 1, "ok": True, "running": False}
    return {
        "version": 1,
        "ok": True,
        "running": True,
        "presets": {kind: presets(kind) for kind in KINDS},
        "active": {kind: last_loaded(kind) for kind in KINDS},
    }


def load(kind, name):
    if kind not in KINDS:
        return {"version": 1, "ok": False, "error": "Unknown preset type."}
    if name not in presets(kind):
        return {"version": 1, "ok": False, "error": f"Preset {name!r} isn't installed."}
    if not running():
        return {"version": 1, "ok": False, "error": "EasyEffects isn't running."}
    request(f"load_preset:{kind}:{name}\n", False)
    deadline = time.monotonic() + CONFIRM_SECONDS
    while time.monotonic() < deadline:
        if last_loaded(kind) == name:
            return status()
        time.sleep(0.1)
    return {"version": 1, "ok": False, "error": f"EasyEffects didn't confirm {name}."}


def execute(argv):
    try:
        if argv == ["status"]:
            result = status()
        elif len(argv) == 3 and argv[0] == "load":
            result = load(argv[1], argv[2])
        else:
            return {"version": 1, "ok": False, "error": "Invalid preset request."}
    except OSError as error:
        print(f"easyeffects_presets: {type(error).__name__}", file=sys.stderr)
        result = {"version": 1, "ok": False, "error": "EasyEffects didn't respond."}
    return result


def main(argv):
    if argv == ["listen"]:
        for line in sys.stdin:
            message = json.loads(line)
            request_id = message["id"]
            args = message["args"]
            if type(request_id) is not int or not isinstance(args, list) or not all(
                isinstance(arg, str) for arg in args
            ):
                raise ValueError("invalid preset request")
            print(json.dumps(dict(execute(args), id=request_id)), flush=True)
        return 0
    if argv != ["status"] and not (len(argv) == 3 and argv[0] == "load"):
        print("usage: easyeffects_presets.py status | load <output|input> <name> | listen", file=sys.stderr)
        return 2
    result = execute(argv)
    print(json.dumps(result), flush=True)
    return 0 if result.get("ok") else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
