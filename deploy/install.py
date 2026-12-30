#!/usr/bin/env python3
"""Install Harmony files only, without package installation or session control."""

import argparse
from datetime import datetime, timezone
import hashlib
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


LOCK_PAM_BACKUPS = Path("var/lib/harmony/lock-pam-backups")
LOCK_PAM_KIND = "harmony-lock-pam-install"
FINGERPRINT_WORKER = Path(".local/lib/harmony/lock/fingerprint-auth")
WALLPAPER_CACHE = Path(".local/lib/harmony/harmony-panel/wallpaper-cache")
LAUNCHER_MEDIA = Path(".local/lib/harmony/dmenu/harmony-launcher-media")
LAUNCHER_COMMAND = Path(".local/lib/harmony/dmenu/harmony-launcher-command")
THEME_HELPER = Path(".local/lib/harmony/harmony-panel/harmony-theme")
FINGERPRINT_SOURCE = Path("integrations/pam/harmony-fingerprint-auth.c")
LEGACY_LOCK_PASSWORD_PROFILES = (
    (
        b"# Password-only reauthentication; review against the host's existing lock policy.\n"
        b"# Quickshell invokes pam_authenticate, not account/session management.\n"
        b"auth include login\n"
    ),
    (
        b"# Arch password reauthentication: delay each failed unlock without using\n"
        b"# the login stack's shared faillock tally.\n"
        b"auth requisite pam_faildelay.so delay=2000000\n"
        b"auth requisite pam_nologin.so\n"
        b"auth required pam_shells.so\n"
        b"auth requisite pam_nologin.so\n"
        b"-auth [success=1 default=ignore] pam_systemd_home.so\n"
        b"auth requisite pam_unix.so try_first_pass nullok\n"
        b"auth optional pam_permit.so\n"
        b"auth required pam_env.so\n"
    ),
)
SYSTEM_PYTHON = "/usr/bin/python3"
CORE_COMMANDS = {
    SYSTEM_PYTHON: "python", "/usr/bin/quickshell": "quickshell",
    "systemctl": "systemd", "systemd-run": "systemd",
    "/bin/bash": "bash", "/usr/bin/timeout": "coreutils",
    "python3": "python", "quickshell": "quickshell",
    "timeout": "coreutils",
    "nmcli": "networkmanager",
}
OPTIONAL_COMMANDS = {
    "brightnessctl": "brightnessctl",
    "ddcutil-client": "ddcutil-service",
    "busctl": "systemd", "cliphist": "cliphist", "easyeffects": "easyeffects",
    "find": "findutils", "gdbus": "glib2", "gio": "glib2", "gtk-launch": "gtk3",
    "hyprctl": "hyprland", "ip": "iproute2", "matugen": "matugen",
    "/usr/bin/notify-send": "libnotify", "numbat": "numbat", "pactl": "pipewire-pulse",
    "pgrep": "procps-ng", "pkill": "procps-ng", "satty": "satty", "ssh": "openssh",
    "systemd-cat": "systemd", "tailscale": "tailscale", "uwsm-app": "uwsm",
    "voxtype": "voxtype", "wl-copy": "wl-clipboard",
    "wpctl": "wireplumber", "xdg-open": "xdg-utils",
    "xdg-terminal-exec": "xdg-terminal-exec", "xkbcli": "libxkbcommon",
    "/usr/bin/busctl": "systemd", "/usr/bin/gdbus": "glib2",
    "/usr/bin/wl-copy": "wl-clipboard",
}
CORE_MODULES = {"gi": "python-gobject", "PIL": "python-pillow"}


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
    raise InstallError(f"unsupported destination: {path}")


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


def missing_commands(commands):
    return [(name, package) for name, package in commands.items() if not shutil.which(name)]


def missing_python_modules(names):
    script = """
import importlib.util
import sys

if sys.version_info < (3, 11):
    sys.exit("Python 3.11 or newer is required")
for name in sys.argv[1:]:
    if importlib.util.find_spec(name) is None:
        print(name)
"""
    try:
        result = subprocess.run(
            [SYSTEM_PYTHON, "-B", "-c", script, *names], stdin=subprocess.DEVNULL,
            capture_output=True, text=True, timeout=5,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        raise InstallError(f"could not check {SYSTEM_PYTHON}: {error}") from error
    check(result.returncode == 0,
          f"could not check {SYSTEM_PYTHON}: {result.stderr.strip() or result.returncode}")
    return set(result.stdout.splitlines())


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


def dependencies(*, report=False):
    core = missing_commands(CORE_COMMANDS)
    optional = missing_commands(OPTIONAL_COMMANDS) if report else []
    if shutil.which(SYSTEM_PYTHON):
        missing = missing_python_modules(CORE_MODULES)
        core.extend((f"Python module {name}", package)
                    for name, package in CORE_MODULES.items() if name in missing)
    if report:
        report_dependencies(core, optional)
        return not core
    check(not core, f"missing core dependencies: {', '.join(label for label, _ in core)}")


def lock_dependencies():
    check(os.access("/usr/bin/quickshell", os.X_OK), "locker requires /usr/bin/quickshell")
    missing = [command for command in ("flock", "timeout", "busctl", "gdbus") if not shutil.which(command)]
    check(not missing, f"missing locker dependencies: {', '.join(missing)}")
    if not Path("/usr/lib/security/pam_fprintd.so").is_file():
        print("Fingerprint requires the fprintd PAM module and enrollment.", file=sys.stderr)


def build_fingerprint_worker(source):
    data, _ = read_file(source / FINGERPRINT_SOURCE)
    with tempfile.TemporaryDirectory(prefix="harmony-fingerprint-") as workspace:
        directory = Path(workspace)
        (directory / "fingerprint-auth.c").write_bytes(data)
        result = subprocess.run(
            ["/usr/bin/cc", "-std=c17", "-O2", "-Wall", "-Wextra",
             "-fstack-protector-strong", "-D_FORTIFY_SOURCE=2",
             "-Wl,-z,relro,-z,now,-z,noexecstack", "-o", "fingerprint-auth",
             "fingerprint-auth.c", "-lpam", "-lsystemd"],
            cwd=directory, env={"PATH": "/usr/bin", "LC_ALL": "C", "TMPDIR": workspace},
            stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=30,
        )
        check(result.returncode == 0,
              "fingerprint worker build failed; check C compiler, PAM and libsystemd headers: "
              + result.stderr.strip()[-4000:])
        return (directory / "fingerprint-auth").read_bytes()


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
    changes = []
    for origin in stage.LOCK_PAM_EXAMPLES:
        name = lock_pam_destination(origin)
        target = root / name
        lock_pam_safe(root, target)
        data, _ = read_file(source / origin)
        before = fingerprint(target)
        after = metadata(data, 0o644)
        if before == after:
            continue
        is_password = name.name == "harmony-lock"
        legacy = is_password and any(before == metadata(profile, 0o644)
                                     for profile in LEGACY_LOCK_PASSWORD_PROFILES)
        check(before is None or legacy, f"existing PAM policy differs; review and manage it manually: {target}")
        changes.append({"path": str(name), "source": origin,
                        "before": before, "after": after, "data": data})
    return changes


def install_lock_pam(root, changes):
    install_system_files(root, changes, {"kind": LOCK_PAM_KIND}, backup_root=LOCK_PAM_BACKUPS,
                         destination_for=lock_pam_destination, expected_kind=LOCK_PAM_KIND)


def preflight(home, entries, *, destination_for=install_path):
    safe_path(home, directory=True)
    changes = []
    destinations = set()
    for entry in entries:
        name = destination_for(entry.destination)
        check(name not in destinations, f"installation collision: {name}")
        destinations.add(name)
        target = home / name
        safe_path(target)
        exists = target.exists()
        if (exists and name.parts[:2] == (".config", "harmony")
                and name != Path(".config/harmony/settings.schema.json")):
            print(f"preserve {name}")
            continue
        if name == Path(".config/harmony/settings.jsonc"):
            legacy = target.with_suffix(".json")
            # A new default would take precedence over the user's legacy settings.
            if legacy.is_symlink() or legacy.exists():
                print(f"preserve {legacy.relative_to(home)} (skip default {name})")
                continue
        data, mode = read_file(entry.source)
        mode &= 0o777
        if exists and read_file(target) == (data, mode):
            continue
        print(f"{'replace' if exists else 'create'} {name}")
        changes.append((target, data, mode))
    for name in destinations:
        check(not any(parent in destinations for parent in name.parents),
              f"installation file/directory collision: {name}")
    return changes


def built_helper_changes(home, source, destination, make_target, output_var, *, install):
    target = home / destination
    safe_path(target)
    if not install:
        print(f"build and check {destination} at install time")
        return []
    with tempfile.TemporaryDirectory(prefix="harmony-build-") as workspace:
        binary = Path(workspace) / destination.name
        subprocess.run(["make", make_target, f"{output_var}={binary}"],
                       cwd=source, check=True, timeout=120)
        data = binary.read_bytes()
    if target.exists() and read_file(target) == (data, 0o755):
        return []
    print(f"build + install {destination}")
    return [(target, data, 0o755)]


BUILT_HELPERS = (
    (WALLPAPER_CACHE, "wallpaper-cache", "WALLPAPER_CACHE_OUT"),
    (LAUNCHER_MEDIA, "launcher-media", "LAUNCHER_MEDIA_OUT"),
    (LAUNCHER_COMMAND, "launcher-command", "LAUNCHER_COMMAND_OUT"),
    (THEME_HELPER, "theme-helper", "THEME_HELPER_OUT"),
)


def built_helpers(home, source, *, install):
    changes = []
    for destination, target, output in BUILT_HELPERS:
        changes.extend(built_helper_changes(home, source, destination, target, output, install=install))
    return changes


def install_home_files(changes):
    if not changes:
        print("Already up to date; no files changed.")
        return
    for target, data, mode in changes:
        try:
            atomic_write(target, data, mode)
        except OSError as error:
            raise InstallError(f"could not install {target}: {error}") from error
    print(f"Installed {len(changes)} files. No services or desktop configuration activated.")


def restart_updated_locker(home, changes):
    if os.geteuid() == 0 or not os.environ.get("WAYLAND_DISPLAY"):
        return
    share = home / ".local/share/harmony"
    launcher = home / ".local/bin/harmony-lock"
    if not any(target in (launcher, share / "lock.qml")
               or target == home / FINGERPRINT_WORKER
               or target.is_relative_to(share / "lock")
               or target.is_relative_to(share / "components/auth")
               for target, _, _ in changes):
        return
    try:
        result = subprocess.run([str(launcher), "--restart"], timeout=6)
        if result.returncode != 0:
            print("install: locker files updated, but the resident was not restarted; retry while unlocked.",
                  file=sys.stderr)
    except (OSError, subprocess.TimeoutExpired) as error:
        print(f"install: locker files updated, but could not restart the idle resident: {error}", file=sys.stderr)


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


def restore_system_files(home, backup, dry_run=False, *, backup_root,
                         destination_for, expected_kind):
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
        check(destination_for(origin) == Path(name), f"invalid restore path: {name}")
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


def install_system_files(home, changes, provenance, *, backup_root,
                         destination_for, expected_kind):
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
                restore_system_files(home, backup, backup_root=backup_root,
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
    parser.add_argument("--destdir", type=Path, help="isolated home-like root; skip host dependency/XDG checks")
    parser.add_argument("--with-lock", action="store_true",
                        help="also build the locker fingerprint worker and install the PAM profiles")
    parser.add_argument("--lock-pam", action="store_true", help=argparse.SUPPRESS)
    args = parser.parse_args()
    source = Path(__file__).resolve().parents[1]
    home = Path(os.path.abspath(args.destdir)) if args.destdir else Path.home()
    try:
        check(sys.version_info >= (3, 11), "Python 3.11 or later is required")
        if args.lock_pam:
            check(args.install and not (args.destdir or args.with_lock) and os.geteuid() == 0,
                  "internal locker PAM installation requires root")
            os.umask(0o022)
            root = Path("/")
            install_lock_pam(root, lock_pam_changes(root, source))
            return 0
        if args.with_lock:
            check(os.geteuid() != 0, "run --with-lock as the desktop user; it invokes sudo only for PAM")
            check(not args.destdir or home != Path("/"), "--destdir must be an isolated install root")
            if not args.destdir:
                lock_dependencies()
            if args.check:
                lock_pam_changes(home if args.destdir else Path("/"), source)
                build_fingerprint_worker(source)
                print("Locker dependencies, fingerprint worker build and PAM destinations checked.")
        if args.check:
            return 0 if dependencies(report=True) else 2
        if not args.destdir:
            check_xdg(home)
        changes = preflight(home, stage.plan(source))
        changes.extend(built_helpers(home, source, install=args.install))
        fingerprint_worker = home / FINGERPRINT_WORKER
        if args.with_lock or fingerprint_worker.exists():
            safe_path(fingerprint_worker)
            if args.install:
                worker = build_fingerprint_worker(source)
                if not fingerprint_worker.exists() or read_file(fingerprint_worker) != (worker, 0o755):
                    print(f"build + install {FINGERPRINT_WORKER}")
                    changes.append((fingerprint_worker, worker, 0o755))
            else:
                print(f"build and check {FINGERPRINT_WORKER} at install time")
        print(f"{len(changes)} file(s) would change; existing settings and unlisted files are preserved.")
        if args.install and not args.destdir:
            dependencies()
        if args.with_lock:
            root = home if args.destdir else Path("/")
            pam_changes = lock_pam_changes(root, source)
            for entry in pam_changes:
                action = "replace + back up" if entry["before"] else "create"
                print(f"{action} locker PAM profile: {root / entry['path']}")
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
            install_home_files(changes)
            if not args.destdir:
                restart_updated_locker(home, changes)
    except (InstallError, stage.StageError, OSError, RuntimeError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        print(f"install: {error}", file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        print("install: interrupted", file=sys.stderr)
        return 130
    return 0


if __name__ == "__main__":
    sys.exit(main())
