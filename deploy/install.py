#!/usr/bin/env python3
"""Install Harmony files only, without package installation or session control."""

import argparse
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import stat
import subprocess
import sys
import tempfile
import uuid

import stage


class InstallError(Exception):
    """Installation cannot proceed safely."""


BACKUPS = Path(".local/state/harmony/install-backups")
LOCK_PAM_BACKUPS = Path("var/lib/harmony/lock-pam-backups")
LOCK_PAM_KIND = "harmony-lock-pam-install"
REQUIRED = {*stage.ENTRYPOINTS, *stage.INSTALLER_FILES, *stage.LOCK_WALLPAPER_ASSETS,
            "config/harmony/settings.json", "integrations/hyprland/harmony.lua"}


def check(condition, message):
    if not condition:
        raise InstallError(message)


def relative(value):
    check(isinstance(value, str) and bool(value), "missing relative path")
    path = PurePosixPath(value)
    check(not path.is_absolute() and ".." not in path.parts and str(path) == value
          and value != ".", f"unsafe relative path: {value}")
    return path


def safe_path(path, directory=False):
    """Inspect every existing ancestor, including the destination itself."""
    for item in reversed((path, *path.parents)):
        try:
            mode = item.lstat().st_mode
        except FileNotFoundError:
            continue
        check(not stat.S_ISLNK(mode), f"symlink traversal refused: {item}")
        if item != path or directory:
            check(stat.S_ISDIR(mode), f"expected a directory: {item}")
        else:
            check(stat.S_ISREG(mode), f"expected a regular file: {item}")


def read_file(path):
    safe_path(path)
    return path.read_bytes(), stat.S_IMODE(path.stat().st_mode)


def metadata(data, mode):
    return {"sha256": hashlib.sha256(data).hexdigest(), "mode": mode}


def fingerprint(path):
    safe_path(path)
    if not path.exists():
        return None
    return metadata(*read_file(path))


def install_path(path):
    parts = path.parts
    if parts[0] in {"share", "lib", "bin"}:
        return Path(".local", path)
    if parts[:2] == ("config", "harmony"):
        return Path(".config/harmony", *parts[2:])
    if parts[:2] == ("templates", "systemd"):
        return Path(".config/systemd/user", *parts[2:])
    if str(path) == "integrations/hyprland/harmony.lua":
        return Path(".config/hypr/harmony.lua")
    if parts[:4] == ("integrations", "voxtype", "osd", "harmony"):
        return Path(".config/voxtype/osd/harmony", *parts[4:])
    check(str(path) in stage.INSTALLER_FILES, f"unsupported destination: {path}")
    return None


def load_entries(source, payload):
    """Snapshot all input bytes before changing any installed file."""
    if payload:
        safe_path(payload, directory=True)
        manifest = json.loads(read_file(payload / "manifest.json")[0])
        check(manifest.get("schema_version") == 1, "unsupported payload manifest")
        entries = []
        listed = {"manifest.json"}
        for entry in manifest["files"]:
            origin = relative(entry["source"])
            dest = relative(entry["destination"])
            check(stage.destination(origin) == dest, f"invalid payload mapping: {origin}")
            check(str(dest) not in listed, f"duplicate payload path: {dest}")
            listed.add(str(dest))
            data, mode = read_file(payload / dest)
            check(mode <= 0o777 and metadata(data, mode) == {
                "sha256": entry["sha256"], "mode": int(entry["mode"], 8)},
                f"payload hash/mode mismatch: {dest}")
            entries.append((str(origin), dest, data, mode))
        actual = set()
        for directory, dirs, files in os.walk(payload, followlinks=False):
            for name in dirs:
                safe_path(Path(directory) / name, directory=True)
            for name in files:
                path = Path(directory) / name
                safe_path(path)
                actual.add(path.relative_to(payload).as_posix())
        check(actual == listed, "payload has unlisted or missing files")
        provenance = {key: manifest.get(key) for key in ("source_revision", "source_dirty")}
    else:
        entries = []
        for entry in stage.plan(source):
            data = entry.source.read_bytes()
            mode = stat.S_IMODE(entry.source.stat().st_mode) & 0o777
            entries.append((entry.origin, entry.destination, data, mode))
        provenance = stage.provenance(source)
    origins = {entry[0] for entry in entries}
    check(REQUIRED <= origins, f"missing release files: {', '.join(sorted(REQUIRED - origins))}")
    for prefix in ("bin/", "systemd/", "integrations/voxtype/osd/harmony/"):
        check(any(name.startswith(prefix) for name in origins), f"missing release directory: {prefix}")
    return entries, provenance


def check_xdg(home):
    for variable, default in {"XDG_CONFIG_HOME": home / ".config",
                              "XDG_DATA_HOME": home / ".local/share",
                              "XDG_STATE_HOME": home / ".local/state",
                              "XDG_CACHE_HOME": home / ".cache",
                              "XDG_RUNTIME_DIR": Path("/run/user") / str(os.getuid())}.items():
        value = os.environ.get(variable)
        check(not value or Path(value) == default,
              f"nondefault {variable} is unsupported: {value}; expected {default}")
    for variable, default in {"HARMONY_SHARE_ROOT": home / ".local/share/harmony",
                              "HARMONY_HELPER_ROOT": home / ".local/lib/harmony"}.items():
        value = os.environ.get(variable)
        check(not value or Path(value) == default, f"nondefault {variable} is unsupported: {value}")


def missing_dependencies(items):
    missing = []
    for item in items:
        if "module" in item:
            label = f"Python module {item['module']}"
            found = importlib.util.find_spec(item["module"]) is not None
        else:
            label = item["command"]
            found = shutil.which(label) is not None
        if not found:
            missing.append((label, item["package"]))
    return missing


def pacman_packages(pacman, flag):
    try:
        result = subprocess.run(
            [pacman, flag], stdin=subprocess.DEVNULL, capture_output=True,
            text=True, timeout=5,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        print(f"Could not query pacman {flag}: {error}", file=sys.stderr)
        return None
    if result.returncode or result.stderr.strip():
        detail = result.stderr.strip() or f"exit status {result.returncode}"
        print(f"Could not query pacman {flag}: {detail}", file=sys.stderr)
        return None
    return set(result.stdout.splitlines())


def report_dependencies(core, optional):
    if not core:
        print("Core dependencies available.")
    if not (core or optional):
        return

    pacman = shutil.which("pacman")
    installed = pacman_packages(pacman, "-Qq") if pacman else None
    candidates = set() if installed is None else {package for _, package in core + optional} - installed
    repositories = pacman_packages(pacman, "-Slq") if candidates else None
    if not pacman:
        print("No supported package manager found (pacman); see docs/DEPENDENCIES.md.")

    for group, missing in (("core", core), ("optional", optional)):
        if not missing:
            continue
        needed = {package for _, package in missing} & candidates
        labels = [f"{label} ({package} is installed)" if installed and package in installed
                  else label for label, package in missing]
        print(f"Missing {group}: {', '.join(labels)}")
        if repositories is None:
            if needed:
                print(f"  Not installed: {', '.join(sorted(needed))}")
            continue
        if available := needed & repositories:
            print(f"  Install {group}: sudo pacman -S --needed {' '.join(sorted(available))}")
        if unverified := needed - repositories:
            aur = "; check the AUR with yay" if shutil.which("yay") else ""
            print(f"  Not in cached pacman repositories{aur}: {', '.join(sorted(unverified))}")


def dependencies(source, payload, *, report=False):
    spec = json.loads(read_file((payload or source) / "dependencies.json")[0])
    core = missing_dependencies(spec["core"])
    if report:
        report_dependencies(core, missing_dependencies(spec["optional"]))
        return not core
    check(not core, f"missing core dependencies: {', '.join(label for label, _ in core)}")


def lock_dependencies():
    check(os.access("/usr/bin/quickshell", os.X_OK), "locker requires /usr/bin/quickshell")
    missing = [command for command in ("flock", "timeout", "busctl", "gdbus") if not shutil.which(command)]
    check(not missing, f"missing locker dependencies: {', '.join(missing)}")
    if not Path("/usr/lib/security/pam_fprintd.so").is_file():
        print("Fingerprint requires the fprintd PAM module and enrollment.", file=sys.stderr)


def lock_pam_destination(origin):
    if str(origin) in stage.LOCK_PAM_EXAMPLES:
        return Path("etc/pam.d") / Path(origin).name
    return None


def lock_pam_safe(root, target, *, directory=False):
    safe_path(target, directory=directory)
    owner = 0 if root == Path("/") else os.geteuid()
    for path in (target, *target.parents):
        if not path.is_relative_to(root):
            break
        try:
            info = path.lstat()
        except FileNotFoundError:
            continue
        check(info.st_uid == owner and not info.st_mode & 0o022,
              f"unexpected owner or writable PAM path: {path}")


def lock_pam_changes(root, source):
    lock_pam_safe(root, root / LOCK_PAM_BACKUPS, directory=True)
    if root == Path("/"):
        login = root / "etc/pam.d/login"
        lock_pam_safe(root, login)
        data, _ = read_file(login)
        check(any(line.partition(b"#")[0].split()[:1] == [b"auth"] for line in data.splitlines()),
              "locker requires a reviewed /etc/pam.d/login auth stack")
    archive = (source / "manifest.json").is_file()
    changes = []
    for origin in stage.LOCK_PAM_EXAMPLES:
        name = lock_pam_destination(origin)
        target = root / name
        lock_pam_safe(root, target)
        template = source / (f"share/harmony/examples/pam/{name.name}" if archive else origin)
        data, _ = read_file(template)
        before = fingerprint(target)
        after = metadata(data, 0o644)
        if before is not None:
            check(before == after, f"existing PAM policy differs; review and manage it manually: {target}")
            continue
        changes.append({"path": str(name), "source": origin,
                        "before": None, "after": after, "data": data})
    return changes


def install_lock_pam(root, changes):
    install(root, changes, {"kind": LOCK_PAM_KIND}, backup_root=LOCK_PAM_BACKUPS,
            destination_for=lock_pam_destination, expected_kind=LOCK_PAM_KIND)


def preflight(home, entries):
    safe_path(home, directory=True)
    safe_path(home / BACKUPS, directory=True)
    changes = []
    destinations = set()
    for origin, dest, data, mode in entries:
        name = install_path(dest)
        if name is None:
            continue
        check(name not in destinations, f"installation collision: {name}")
        destinations.add(name)
        target = home / name
        before = fingerprint(target)
        if str(name).startswith(".config/harmony/") and before is not None:
            print(f"preserve {name}")
            continue
        after = metadata(data, mode)
        if before == after:
            continue
        changes.append({"path": str(name), "source": origin, "before": before,
                        "after": after, "data": data})
    for name in destinations:
        check(not any(parent in destinations for parent in name.parents),
              f"installation file/directory collision: {name}")
    return changes


def sync_directory(path):
    directory = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)


def ensure_directory(path, mode=0o777):
    """Persist each new directory link before relying on it for recovery."""
    safe_path(path, directory=True)
    missing = []
    current = path
    while not current.exists():
        missing.append(current)
        current = current.parent
    for directory in reversed(missing):
        directory.mkdir(mode=mode if directory == path else 0o777)
        sync_directory(directory)
        sync_directory(directory.parent)


def atomic_write(path, data, mode):
    safe_path(path)
    ensure_directory(path.parent)
    fd, temporary = tempfile.mkstemp(prefix=".harmony-install-", dir=path.parent)
    temporary = Path(temporary)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
            stream.flush()
            os.fchmod(stream.fileno(), mode)
            os.fsync(stream.fileno())
        os.replace(temporary, path)
        sync_directory(path.parent)
    finally:
        temporary.unlink(missing_ok=True)


def save_manifest(backup, manifest):
    atomic_write(backup / "manifest.json", (json.dumps(manifest, indent=2) + "\n").encode(), 0o600)


def restore(home, backup, dry_run=False, *, backup_root=BACKUPS,
            destination_for=None, expected_kind=None):
    safe_path(backup, directory=True)
    check(backup.parent == home / backup_root, f"backup must be directly under {home / backup_root}")
    manifest = json.loads(read_file(backup / "manifest.json")[0])
    check(manifest.get("schema_version") == 1 and manifest.get("home") == str(home),
          "backup schema/home mismatch")
    check(expected_kind is None or manifest.get("kind") == expected_kind, "backup kind mismatch")
    operations = []
    seen = set()
    for entry in manifest["files"]:
        name = relative(entry["path"])
        check(str(name) not in seen, f"duplicate restore path: {name}")
        seen.add(str(name))
        # A journal may restore only the installer's owned destinations.
        origin = relative(entry["source"])
        if destination_for is None:
            dest = stage.restore_destination(origin)
            destination = install_path(dest) if dest is not None else None
        else:
            destination = destination_for(origin)
        check(destination == Path(name), f"invalid restore path: {name}")
        target = home / name
        current = fingerprint(target)
        if current == entry["before"]:
            continue
        check(current == entry["after"], f"file changed since installation, refusing restore: {target}")
        value = None
        if entry["before"] is not None:
            value = read_file(backup / "files" / name)
            check(metadata(*value) == entry["before"], f"backup hash/mode mismatch: {name}")
        operations.append((target, value))
    for target, value in reversed(operations):
        print(f"restore {target.relative_to(home)}")
        if not dry_run:
            if value is None:
                target.unlink()
                sync_directory(target.parent)
            else:
                atomic_write(target, *value)
    if not dry_run:
        manifest["status"] = "restored"
        save_manifest(backup, manifest)


def install(home, changes, provenance, *, backup_root=BACKUPS,
            destination_for=None, expected_kind=None):
    if not changes:
        print("Already up to date; no files changed.")
        return
    identifier = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ-") + uuid.uuid4().hex[:8]
    backup = home / backup_root / identifier
    safe_path(backup, directory=True)
    ensure_directory(backup, mode=0o700)
    manifest = {"schema_version": 1, "home": str(home), "status": "preparing",
                **provenance, "files": [{k: v for k, v in entry.items() if k != "data"}
                                         for entry in changes]}
    print(f"Backup and recovery manifest: {backup}", flush=True)
    try:
        save_manifest(backup, manifest)
        # Complete every backup before touching the first runtime file.
        for entry in changes:
            target = home / entry["path"]
            check(fingerprint(target) == entry["before"], f"file changed during installation: {target}")
            if entry["before"] is not None:
                data, mode = read_file(target)
                check(metadata(data, mode) == entry["before"], f"file changed during backup: {target}")
                atomic_write(backup / "files" / entry["path"], data, mode)
        manifest["status"] = "applying"
        save_manifest(backup, manifest)
        for entry in changes:
            target = home / entry["path"]
            check(fingerprint(target) == entry["before"], f"file changed during installation: {target}")
            atomic_write(target, entry["data"], entry["after"]["mode"])
        manifest["status"] = "installed"
        save_manifest(backup, manifest)
    except BaseException:
        print(f"Installation failed; recovery journal retained at {backup}", file=sys.stderr)
        if manifest["status"] != "preparing":
            try:
                restore(home, backup, backup_root=backup_root,
                        destination_for=destination_for, expected_kind=expected_kind)
            except (InstallError, OSError, ValueError, KeyError) as error:
                print(f"Automatic recovery failed: {error}; use --restore {backup}", file=sys.stderr)
        raise
    print(f"Installed {len(changes)} files. No services or desktop configuration activated.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--check", action="store_true", help="check dependencies only")
    action.add_argument("--dry-run", action="store_true", help="preview, without writing")
    action.add_argument("--install", action="store_true", help="install files without activation")
    action.add_argument("--restore", type=Path, metavar="BACKUP", help="guardedly undo an installation")
    parser.add_argument("--destdir", type=Path, help="isolated home-like root; skip host dependency/XDG checks")
    parser.add_argument("--payload", type=Path, help="install a staged payload, verifying its manifest")
    parser.add_argument("--with-lock", action="store_true",
                        help="also install the locker password and fingerprint PAM profiles")
    parser.add_argument("--lock-pam", action="store_true", help=argparse.SUPPRESS)
    args = parser.parse_args()
    source = Path(__file__).resolve().parents[1]
    payload = Path(os.path.abspath(args.payload)) if args.payload else (source if (source / "manifest.json").is_file() else None)
    home = Path(os.path.abspath(args.destdir)) if args.destdir else Path.home()
    try:
        check(sys.version_info >= (3, 11), "Python 3.11 or later is required")
        if args.lock_pam:
            check(args.install and not (args.destdir or args.payload or args.with_lock) and os.geteuid() == 0,
                  "internal locker PAM installation requires root")
            os.umask(0o022)
            root = Path("/")
            install_lock_pam(root, lock_pam_changes(root, source))
            return 0
        if args.with_lock:
            check(os.geteuid() != 0, "run --with-lock as the desktop user; it invokes sudo only for PAM")
            check(not args.restore, "use --restore without --with-lock to restore the user files")
            check(not args.destdir or home != Path("/"), "--destdir must be an isolated install root")
            if not args.destdir:
                lock_dependencies()
            if args.check:
                lock_pam_changes(home if args.destdir else Path("/"), source)
                print("Locker dependencies and PAM destinations checked.")
        if args.check:
            return 0 if dependencies(source, payload, report=True) else 2
        if not args.destdir:
            check_xdg(home)
        if args.restore:
            restore(home, Path(os.path.abspath(args.restore)))
            return 0
        entries, provenance = load_entries(source, payload)
        changes = preflight(home, entries)
        for entry in changes:
            print(f"{'replace + back up' if entry['before'] else 'create'} {entry['path']}")
        print(f"{len(changes)} file(s) would change; existing settings and unlisted files are preserved.")
        if args.install and not args.destdir:
            dependencies(source, payload)
        if args.with_lock:
            root = home if args.destdir else Path("/")
            pam_changes = lock_pam_changes(root, source)
            for entry in pam_changes:
                print(f"create locker PAM profile: {root / entry['path']}")
            if args.install and pam_changes:
                if args.destdir:
                    install_lock_pam(root, pam_changes)
                else:
                    check(Path("/usr/bin/sudo").is_file(), "sudo is required to install the locker PAM profiles")
                    print("Installing locker PAM profiles with sudo.", flush=True)
                    result = subprocess.run(
                        ["/usr/bin/sudo", "/usr/bin/python3", "-B", str(Path(__file__).resolve()),
                         "--install", "--lock-pam"],
                    )
                    check(result.returncode == 0, "locker PAM installation failed; user files were not changed")
        if args.install:
            install(home, changes, provenance)
    except (InstallError, stage.StageError, OSError, RuntimeError, ValueError, KeyError, TypeError) as error:
        print(f"install: {error}", file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        print("install: interrupted", file=sys.stderr)
        return 130
    return 0


if __name__ == "__main__":
    sys.exit(main())
