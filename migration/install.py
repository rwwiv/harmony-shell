#!/usr/bin/env python3
"""Owner-run initial file installation and guarded rollback, without process control."""

import argparse
import errno
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import sys
import uuid

import prepare


class InstallError(Exception):
    """Preflight or guarded installation failed."""


RUNTIME_ROOTS = (".local/share/harmony", ".local/lib/harmony")
REQUIRED_PAYLOAD = {
    "share/harmony/panel.qml", "share/harmony/notifications.qml",
    "share/harmony/harmony-panel/RuntimePaths.js",
    "share/harmony/dmenu/Launcher.qml", "share/harmony/dmenu/shell.qml",
    "lib/harmony/dmenu/launcher_entry.py", "lib/harmony/dmenu/launcher_cli.py",
    "lib/harmony/harmony-panel/osd_client.py",
    "lib/harmony/harmony-panel/dictation.sh",
}
MIGRATIONS = {
    **{f".config/harmony/{name}": f".config/harmony-panel/{name}"
       for name in prepare.CONFIG_FILES},
    ".local/state/harmony/capture.ini": ".local/state/harmony-panel/capture.ini",
}


def check(condition, message):
    if not condition:
        raise InstallError(message)


def relative_path(value):
    check(isinstance(value, str), "path must be a string")
    path = PurePosixPath(value)
    check(bool(value) and not path.is_absolute() and ".." not in path.parts
          and str(path) == value and value != ".", "unsafe relative path")
    return value


def metadata(data, mode):
    return {"sha256": hashlib.sha256(data).hexdigest(), "mode": mode}


def valid_metadata(value):
    check(isinstance(value, dict) and set(value) == {"sha256", "mode"},
          "invalid file metadata")
    check(isinstance(value["sha256"], str)
          and re.fullmatch("[0-9a-f]{64}", value["sha256"]) is not None,
          "invalid file hash")
    check(type(value["mode"]) is int and 0 <= value["mode"] <= 0o7777,
          "invalid file mode")
    return value


def read(root, name):
    return prepare.read_input(root, relative_path(name))


def fingerprint(value):
    return None if value is None else metadata(*value)


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        check(key not in result, "duplicate JSON key")
        result[key] = value
    return result


def load_json(root, name):
    value = read(root, name)
    check(value is not None, f"missing {name}")
    try:
        result = json.loads(value[0], object_pairs_hook=unique_object)
    except (ValueError, UnicodeError) as error:
        raise InstallError(f"invalid JSON: {name}") from error
    check(isinstance(result, dict), f"invalid object: {name}")
    return result


def inventory(root):
    """Inspect the full artifact tree, refusing links and special files."""
    files = set()
    directories = set()

    def visit(fd, prefix):
        for name in os.listdir(fd):
            relative = f"{prefix}/{name}" if prefix else name
            info = os.stat(name, dir_fd=fd, follow_symlinks=False)
            if stat.S_ISDIR(info.st_mode):
                directories.add(relative)
                child = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
                try:
                    visit(child, relative)
                finally:
                    os.close(child)
            else:
                check(stat.S_ISREG(info.st_mode), f"unsafe artifact: {relative}")
                files.add(relative)

    with prepare.open_directory(root) as fd:
        visit(fd, "")
    return files, directories


def check_xdg(home):
    prepare.check_xdg(home)


def runtime_allowed(name):
    relative_path(name)
    path = PurePosixPath(name)
    parts = path.parts
    if parts[:2] == ("lib", "harmony"):
        return path.suffix in {".py", ".sh", ".lua"} or name == "lib/harmony/dmenu/calculator/numbat/config.toml"
    if parts[:2] == ("share", "harmony"):
        return (path.suffix in {".qml", ".js", ".svg", ".png", ".jpg", ".jpeg",
                                ".webp", ".ttf", ".otf", ".woff", ".woff2"}
                or path.name == "qmldir" or path.name.startswith("LICENSE")
                or path.name.endswith("-LICENSE")
                or ("assets" in parts and path.suffix in {".json", ".txt"}))
    return False


def safe_parents(home, relative):
    """Check existing ancestors, permitting absent directories without creating them."""
    for parent in reversed(PurePosixPath(relative).parents):
        if str(parent) == ".":
            continue
        try:
            with prepare.open_directory(home / str(parent)):
                pass
        except FileNotFoundError:
            continue


def absent(root, relative):
    safe_parents(root, relative)
    try:
        with prepare.open_directory((root / relative).parent) as fd:
            os.stat(Path(relative).name, dir_fd=fd, follow_symlinks=False)
    except FileNotFoundError:
        return True
    return False


def payload_plan(payload):
    manifest = load_json(payload, "manifest.json")
    check(manifest.get("schema_version") == 1, "unsupported payload schema")
    entries = manifest.get("files")
    check(isinstance(entries, list), "invalid payload files")
    listed = set()
    plan = {}
    for entry in entries:
        check(isinstance(entry, dict), "invalid payload entry")
        name = relative_path(entry.get("destination"))
        check(name not in listed, f"duplicate payload file: {name}")
        listed.add(name)
        template = (name.startswith("templates/systemd/")
                    and PurePosixPath(name).suffix in {".service", ".conf", ".socket", ".timer"})
        check(runtime_allowed(name) or template, f"prohibited payload file: {name}")
        try:
            mode = int(entry["mode"], 8)
        except (KeyError, ValueError, TypeError) as error:
            raise InstallError("invalid payload mode") from error
        expected = valid_metadata({"sha256": entry.get("sha256"), "mode": mode})
        check(mode <= 0o777, f"special payload mode: {name}")
        value = read(payload, name)
        check(fingerprint(value) == expected, f"payload hash/mode mismatch: {name}")
        if not template:
            plan[f".local/{name}"] = value
    check(REQUIRED_PAYLOAD <= listed, "payload is missing required runtime entrypoints")
    files, directories = inventory(payload)
    check(files == listed | {"manifest.json"}, "payload has unlisted or missing files")
    # Empty staging placeholders are accepted, but never installed.
    allowed_dirs = {"bin", "config", "config/harmony", "state", "state/harmony"}
    for name in listed:
        allowed_dirs.update(str(p) for p in PurePosixPath(name).parents if str(p) != ".")
    check(directories <= allowed_dirs, "payload has unlisted directories")
    return plan


def prepared_plan(home, prepared):
    manifest = load_json(prepared, "manifest.json")
    check(manifest.get("version") == 1 and manifest.get("home") == str(home),
          "prepared manifest version/home mismatch")
    originals = manifest.get("originals")
    expected_names = set(prepare.INTEGRATIONS) | set(MIGRATIONS) | set(MIGRATIONS.values())
    check(isinstance(originals, dict) and set(originals) == expected_names,
          "prepared original allowlist mismatch")
    current = {}
    for name, expected in originals.items():
        if expected is not None:
            valid_metadata(expected)
        current[name] = read(home, name)
        check(fingerprint(current[name]) == expected, f"original changed: {name}")
    expected_staged = {}
    for name in prepare.INTEGRATIONS:
        value = current[name]
        check(value is not None, f"missing integration: {name}")
        expected_staged[name] = (prepare.transform(name, value[0], home), value[1])
    for destination, legacy in MIGRATIONS.items():
        old, existing = current[legacy], current[destination]
        check(old is None or existing is None or old[0] == existing[0],
              f"settings collision: {destination}")
        selected = existing if existing is not None else old
        if selected is not None:
            expected_staged[destination] = selected
    staged = manifest.get("staged")
    check(isinstance(staged, dict) and set(staged) == set(expected_staged),
          "prepared destination allowlist mismatch")
    plan = {}
    for name, expected in staged.items():
        valid_metadata(expected)
        value = read(prepared, f"home/{name}")
        check(value == expected_staged[name] and fingerprint(value) == expected,
              f"prepared hash/mode/content mismatch: {name}")
        plan[name] = value
    files, _ = inventory(prepared)
    check(files == {f"home/{name}" for name in plan} | {"manifest.json"},
          "prepared tree has unlisted or missing files")
    return plan, current


def overlaps(first, second):
    return first == second or first in second.parents or second in first.parents


def validate_layout(home, payload, prepared, backup):
    # Payload/prepared remain external; rollback storage may be a safe home sibling
    # of managed directories, never an ancestor or descendant of one.
    roots = (home, payload, prepared)
    for index, root in enumerate(roots):
        for other in roots[index + 1:]:
            check(not overlaps(root, other), "home and input artifacts must be disjoint")
    check(not overlaps(backup, payload) and not overlaps(backup, prepared),
          "backup and input artifacts must be disjoint")
    protected = set(RUNTIME_ROOTS) | {
        str(PurePosixPath(name).parent)
        for name in (*prepare.INTEGRATIONS, *MIGRATIONS, *MIGRATIONS.values())
    }
    for name in protected:
        check(not overlaps(backup, home / name),
              f"backup overlaps a managed/source directory: {name}")


def preflight(home, payload, prepared, backup):
    home, payload, prepared, backup = [Path(os.path.abspath(p)) for p in (home, payload, prepared, backup)]
    check_xdg(home)
    with prepare.open_directory(home):
        pass
    validate_layout(home, payload, prepared, backup)
    with prepare.open_directory(backup.parent):
        pass
    check(absent(backup.parent, backup.name), "backup must be a new path")
    for name in RUNTIME_ROOTS:
        check(absent(home, name), f"initial migration requires absent runtime root: {name}")
    plan = payload_plan(payload)
    integrations, current = prepared_plan(home, prepared)
    check(not (set(plan) & set(integrations)), "payload/prepared collision")
    plan.update(integrations)
    for name in plan:
        safe_parents(home, name)
    return home, backup, plan, current


def atomic_write(root, name, data, mode):
    """Replace one file in an already existing, unlinked parent directory."""
    name = relative_path(name)
    path = root / name
    temporary = ".harmony-migrate-" + uuid.uuid4().hex
    with prepare.open_directory(path.parent) as fd:
        try:
            out = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=fd)
            with os.fdopen(out, "wb") as stream:
                stream.write(data)
                stream.flush()
                os.fchmod(stream.fileno(), mode)
                os.fsync(stream.fileno())
            os.replace(temporary, path.name, src_dir_fd=fd, dst_dir_fd=fd)
            os.fsync(fd)
        finally:
            try:
                os.unlink(temporary, dir_fd=fd)
            except FileNotFoundError:
                pass


def save_journal(backup, journal):
    atomic_write(backup, "journal.json", (json.dumps(journal, indent=2, sort_keys=True) + "\n").encode(), 0o600)


def ensure_parents(root, name, created):
    for parent in reversed(PurePosixPath(name).parents):
        if str(parent) == ".":
            continue
        path = root / str(parent)
        with prepare.open_directory(path.parent) as fd:
            try:
                os.mkdir(path.name, mode=0o700, dir_fd=fd)
            except FileExistsError:
                with prepare.open_directory(path):
                    pass
            else:
                created(str(parent), os.stat(path.name, dir_fd=fd, follow_symlinks=False))


def install(home, payload, prepared, backup):
    home, backup, plan, current = preflight(home, payload, prepared, backup)
    with prepare.open_directory(backup.parent) as fd:
        os.mkdir(backup.name, mode=0o700, dir_fd=fd)
    journal = {
        "version": 1, "home": str(home), "status": "backing_up",
        "artifacts": {"payload": os.path.abspath(payload), "prepared": os.path.abspath(prepared)},
        "runtime_roots": list(RUNTIME_ROOTS), "directories": {},
        "files": {name: {"before": fingerprint(current.get(name)), "after": metadata(*value),
                         "phase": "pending"}
                  for name, value in plan.items()},
    }
    save_journal(backup, journal)
    # Complete all rollback copies before changing the live home.
    for name in plan:
        old = current.get(name)
        if old is not None:
            ensure_parents(backup, f"files/{name}", lambda *_: None)
            atomic_write(backup, f"files/{name}", old[0], 0o600)
    journal["status"] = "installing"
    save_journal(backup, journal)

    def created(name, info):
        journal["directories"][name] = {"device": info.st_dev, "inode": info.st_ino}
        save_journal(backup, journal)

    try:
        for name, value in plan.items():
            ensure_parents(home, name, created)
            # Refuse drift between preflight and this particular replacement.
            check(fingerprint(read(home, name)) == journal["files"][name]["before"],
                  f"destination changed during installation: {name}")
            journal["files"][name]["phase"] = "writing"
            save_journal(backup, journal)
            atomic_write(home, name, *value)
            journal["files"][name]["phase"] = "installed"
            save_journal(backup, journal)
        journal["status"] = "installed"
        save_journal(backup, journal)
    except BaseException as error:
        detail = str(error) if isinstance(error, (InstallError, prepare.PreparationError)) else type(error).__name__
        try:
            rollback(home, backup)
        except Exception as rollback_error:
            rollback_detail = str(rollback_error) if isinstance(rollback_error, InstallError) else type(rollback_error).__name__
            raise InstallError(f"installation failed ({detail}); automatic rollback incomplete: {rollback_detail}; inspect retained journal") from rollback_error
        raise InstallError(f"installation failed ({detail}); automatic rollback completed; backups retained") from error
    return journal


def owned_file(name):
    relative_path(name)
    return (name in prepare.INTEGRATIONS or name in MIGRATIONS
            or (name.startswith(".local/") and runtime_allowed(name[len(".local/"):])))


def rollback(home, backup):
    home, backup = Path(os.path.abspath(home)), Path(os.path.abspath(backup))
    check_xdg(home)
    journal = load_json(backup, "journal.json")
    check(journal.get("version") == 1 and journal.get("home") == str(home),
          "rollback journal version/home mismatch")
    artifacts = journal.get("artifacts")
    check(isinstance(artifacts, dict) and set(artifacts) == {"payload", "prepared"}
          and all(isinstance(value, str) and value == os.path.abspath(value)
                  for value in artifacts.values()), "invalid rollback artifact locations")
    validate_layout(home, Path(artifacts["payload"]), Path(artifacts["prepared"]), backup)
    check(journal.get("runtime_roots") == list(RUNTIME_ROOTS), "invalid runtime ownership")
    check(journal.get("status") in {"installing", "installed", "rollback_incomplete", "rolled_back"},
          "backup is incomplete; no live rollback is authorized")
    entries = journal.get("files")
    directories = journal.get("directories")
    check(isinstance(entries, dict) and bool(entries), "invalid rollback entries")
    check(isinstance(directories, dict),
          "invalid rollback directories")
    allowed_dirs = {str(p) for name in entries for p in PurePosixPath(name).parents if str(p) != "."}
    check(all(isinstance(name, str) and name in allowed_dirs
              and isinstance(info, dict) and set(info) == {"device", "inode"}
              and all(type(value) is int and value >= 0 for value in info.values())
              for name, info in directories.items()),
          "invalid directory ownership")
    # Validate all saved copies before restoring any live file.
    copies = {}
    for name, entry in entries.items():
        check(owned_file(name) and isinstance(entry, dict)
              and set(entry) == {"before", "after", "phase"}
              and entry["phase"] in {"pending", "writing", "installed"}, "invalid file ownership")
        valid_metadata(entry["after"])
        before = entry["before"]
        if before is not None:
            valid_metadata(before)
            check(name in prepare.INTEGRATIONS or name in MIGRATIONS, "runtime roots were not initially absent")
            saved = read(backup, f"files/{name}")
            check(saved is not None and saved[1] == 0o600
                  and hashlib.sha256(saved[0]).hexdigest() == before["sha256"],
                  f"rollback backup changed: {name}")
            copies[name] = saved[0]
    conflicts = []
    for name, entry in reversed(list(entries.items())):
        if entry["phase"] == "pending":
            continue  # Never claim another writer's matching file as our own.
        try:
            actual = fingerprint(read(home, name))
            if actual == entry["before"]:
                continue  # Already restored, or installation never reached this file.
            check(actual == entry["after"], f"intervening change: {name}")
            if entry["before"] is None:
                with prepare.open_directory((home / name).parent) as fd:
                    os.unlink(Path(name).name, dir_fd=fd)
                    os.fsync(fd)
            else:
                atomic_write(home, name, copies[name], entry["before"]["mode"])
        except (InstallError, prepare.PreparationError, OSError) as error:
            conflicts.append(f"{name}: {type(error).__name__}")
    for name in sorted(directories, key=lambda value: len(PurePosixPath(value).parts), reverse=True):
        try:
            with prepare.open_directory((home / name).parent) as fd:
                actual = os.stat(Path(name).name, dir_fd=fd, follow_symlinks=False)
                expected = directories[name]
                check(stat.S_ISDIR(actual.st_mode) and actual.st_dev == expected["device"]
                      and actual.st_ino == expected["inode"], f"directory replaced: {name}")
                os.rmdir(Path(name).name, dir_fd=fd)
        except FileNotFoundError:
            pass
        except OSError as error:
            if error.errno not in {errno.ENOTEMPTY, errno.EEXIST}:
                conflicts.append(f"{name}: directory cleanup failed")
        except InstallError:
            conflicts.append(f"{name}: directory ownership changed")
    journal["status"] = "rollback_incomplete" if conflicts else "rolled_back"
    save_journal(backup, journal)
    check(not conflicts, "rollback preserved intervening changes/errors: " + "; ".join(conflicts))
    return journal


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("preflight", "install", "rollback"):
        command = commands.add_parser(name)
        command.add_argument("--home", required=True, type=Path)
        command.add_argument("--backup", required=True, type=Path)
        if name != "rollback":
            command.add_argument("--payload", required=True, type=Path)
            command.add_argument("--prepared", required=True, type=Path)
    args = parser.parse_args()
    try:
        if args.command == "rollback":
            rollback(args.home, args.backup)
        else:
            action = preflight if args.command == "preflight" else install
            action(args.home, args.payload, args.prepared, args.backup)
    except (InstallError, prepare.PreparationError, OSError, TypeError, KeyError) as error:
        # Never echo JSON parser input, settings bytes or other file contents.
        message = str(error) if isinstance(error, (InstallError, prepare.PreparationError)) else type(error).__name__
        print(f"{args.command}: {message}", file=sys.stderr)
        return 1
    print(f"{args.command}: completed; no processes controlled or git paths moved.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
