"""Resident storage for Keep awake intent scoped to one Hyprland session."""

import hashlib
import json
import os
import stat
import sys
import tempfile
from pathlib import Path

MAX_BYTES = 4096
MAX_REQUEST_BYTES = 256


def session_key(environ, boot_id):
    signature = environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    if not signature or len(signature) > 1024 or not boot_id.strip():
        raise ValueError("Hyprland session identity unavailable")
    return hashlib.sha256((boot_id.strip() + "\0" + signature).encode()).hexdigest()


def private_directory(path):
    info = path.lstat()
    if (
        not stat.S_ISDIR(info.st_mode)
        or info.st_uid != os.getuid()
        or info.st_mode & 0o077
    ):
        raise ValueError("Keep awake runtime directory must be private and user-owned")


def state_path(environ):
    runtime = environ.get("XDG_RUNTIME_DIR", "")
    if not runtime or not Path(runtime).is_absolute():
        raise ValueError("Private XDG_RUNTIME_DIR unavailable")
    root = Path(runtime)
    private_directory(root)
    key = session_key(environ, Path("/proc/sys/kernel/random/boot_id").read_text())
    directory = root / "harmony"
    directory.mkdir(mode=0o700, exist_ok=True)
    # FileView can create this shared child first with Qt's 0755 default.
    # The enclosing runtime root is already private; tighten only an owned,
    # non-symlink directory, never an externally writable replacement.
    info = directory.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o022:
        raise ValueError("Keep awake runtime directory must be private and user-owned")
    if info.st_mode & 0o077:
        directory.chmod(0o700, follow_symlinks=False)
    private_directory(directory)
    return directory / ("keep-awake-" + key + ".json"), key


def load(path, key):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        return {"found": False, "enabled": False}
    with os.fdopen(fd) as stream:
        info = os.fstat(stream.fileno())
        if (
            not stat.S_ISREG(info.st_mode)
            or info.st_uid != os.getuid()
            or info.st_mode & 0o077
        ):
            raise ValueError(
                "Keep awake state must be a private, user-owned regular file"
            )
        raw = stream.read(MAX_BYTES + 1)
    if len(raw) > MAX_BYTES:
        raise ValueError("Keep awake state exceeds size limit")
    value = json.loads(raw)
    if (
        not isinstance(value, dict)
        or value.get("version") != 1
        or value.get("session") != key
        or type(value.get("enabled")) is not bool
    ):
        raise ValueError("Invalid Keep awake state")
    return {"found": True, "enabled": value["enabled"]}


def save(path, key, enabled):
    if type(enabled) is not bool:
        raise ValueError("Keep awake intent requires a boolean")
    fd, temporary = tempfile.mkstemp(prefix=".keep-awake-", dir=path.parent)
    try:
        with os.fdopen(fd, "w") as stream:
            json.dump({"version": 1, "session": key, "enabled": enabled}, stream)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)
    return {"found": True, "enabled": enabled}


def apply_request(request):
    path, key = state_path(os.environ)
    if request["operation"] == "load":
        return load(path, key)
    return save(path, key, request["enabled"])


def serve(stream):
    print(json.dumps({"version": 1, "ready": True}), flush=True)
    last_request = 0
    while frame := stream.readline(MAX_REQUEST_BYTES + 1):
        if len(frame) > MAX_REQUEST_BYTES or not frame.endswith(b"\n"):
            raise ValueError("Invalid Keep awake intent request size")
        request = json.loads(frame)
        if (
            not isinstance(request, dict)
            or type(request.get("version")) is not int
            or request["version"] != 1
            or type(request.get("id")) is not int
            or not last_request < request["id"] <= 2**31 - 1
            or request.get("operation") not in ("load", "save")
            or (request["operation"] == "save" and type(request.get("enabled")) is not bool)
        ):
            raise ValueError("Invalid Keep awake intent request")
        last_request = request["id"]
        try:
            result = {"ok": True, **apply_request(request)}
        except (OSError, ValueError) as error:
            result = {"ok": False, "error": str(error)[:256]}
        print(json.dumps({"version": 1, "id": last_request, **result}), flush=True)


if __name__ == "__main__":
    try:
        if sys.argv[1:] != ["--serve"]:
            raise ValueError("Usage: idle_intent.py --serve")
        serve(sys.stdin.buffer)
    except (OSError, ValueError) as error:
        print("keep_awake_intent: " + str(error)[:256], file=sys.stderr)
        sys.exit(1)
