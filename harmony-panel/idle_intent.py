"""Atomic Keep awake intent for one Hyprland session. No idle/service actions."""

import hashlib
import json
import os
import stat
import sys
import tempfile
from pathlib import Path

MAX_BYTES = 4096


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


def main(args):
    if args not in (["load"], ["save", "true"], ["save", "false"]):
        raise ValueError("Usage: idle_intent.py load | save true|false")
    path, key = state_path(os.environ)
    result = (
        load(path, key) if args[0] == "load" else save(path, key, args[1] == "true")
    )
    print(json.dumps({"version": 1, "ok": True, **result}), flush=True)


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (OSError, ValueError) as error:
        message = str(error)[:512]
        print(
            json.dumps({"operation": "keep_awake_intent", "error": message}),
            file=sys.stderr,
        )
        print(json.dumps({"version": 1, "ok": False, "error": message}), flush=True)
        sys.exit(1)
