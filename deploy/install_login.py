#!/usr/bin/env python3
"""Install the Harmony SDDM theme with guarded backups and no service control."""

import argparse
import json
import os
from pathlib import Path
import stat
import sys

import install as transaction
import stage


BACKUPS = Path("var/lib/harmony/login-backups")
KIND = "harmony-system-login-install"
THEME = Path("usr/share/sddm/themes/harmony")
AUTH_FILES = (
    "AuthScene.qml", "AuthStyle.qml", "AuthClock.qml", "PositionShift.qml", "StatusLabel.qml",
    "StartupIndicator.qml", "HarmonyMark.qml", "AuthButton.qml", "AuthIcon.qml",
    "AuthChoice.qml", "ChoiceRow.qml", "CredentialField.qml", "CredentialMask.qml", "PowerMenu.qml",
)
SHARED_FILES = (
    *(f"components/auth/{name}" for name in AUTH_FILES),
    "components/PanelStyle.js", "components/PopupPalette.js", "components/ContentEntrance.qml",
    "components/assets/symbols/HarmonyOutlines.js",
    "components/assets/symbols/mochiy-pop-one-OFL.txt",
)
LICENSES = Path("usr/share/licenses/harmony-sddm")
DESTINATIONS = {
    **{f"sddm:integrations/sddm/{name}": THEME / name
       for name in ("Main.qml", "SddmController.qml", "metadata.desktop", "theme.conf")},
    **{f"sddm:{name}": THEME / name for name in SHARED_FILES},
    "sddm:LICENSE": LICENSES / "LICENSE",
    "sddm:integrations/sddm/NOTICE": LICENSES / "NOTICE",
}
# Recognize old journal entries without staging those files on new installs.
LEGACY_DESTINATIONS = {
    "sddm:NOTICE": LICENSES / "NOTICE",
    "sddm:components/assets/symbols/dela-gothic-one-OFL.txt":
        THEME / "components/assets/symbols/dela-gothic-one-OFL.txt",
}


def destination_for(origin):
    return DESTINATIONS.get(str(origin)) or LEGACY_DESTINATIONS.get(str(origin))


def safe_target(root, target, *, directory=False):
    transaction.check(target.is_relative_to(root), "destination escapes install root")
    transaction.safe_path(target, directory=directory)
    owner = 0 if root == Path("/") else os.geteuid()
    for path in (target, *target.parents):
        if not path.is_relative_to(root):
            break
        try:
            info = path.lstat()
        except FileNotFoundError:
            continue
        transaction.check(info.st_uid == owner and not info.st_mode & 0o022,
                          f"unexpected owner or writable destination: {path}")


def check_isolated_root(root):
    transaction.check(os.geteuid() != 0, "run isolated system-login operations as an unprivileged user")
    transaction.safe_path(root, directory=True)
    transaction.check(root.is_dir(), "create the isolated system-root directory before installing")
    for path in (root, *root.parents):
        info = path.lstat()
        transaction.check(stat.S_ISDIR(info.st_mode) and info.st_uid in {0, os.geteuid()}
                          and (not info.st_mode & 0o022 or info.st_mode & stat.S_ISVTX),
                          f"untrusted install-root directory: {path}")


def preflight(root, source):
    safe_target(root, root / BACKUPS, directory=True)
    changes = []
    for origin, destination in DESTINATIONS.items():
        local = source / origin.removeprefix("sddm:")
        transaction.check(not local.is_symlink() and local.is_file()
                          and local.resolve(strict=True).is_relative_to(source),
                          f"missing or unsafe theme source: {local}")
        data = local.read_bytes()
        target = root / destination
        safe_target(root, target)
        before = transaction.fingerprint(target)
        after = transaction.metadata(data, 0o644)
        if before != after:
            changes.append({"path": str(destination), "source": origin,
                            "before": before, "after": after, "data": data})
    return changes


def restore(root, backup):
    transaction.check(backup.parent == root / BACKUPS, "backup is outside the system-login backup directory")
    safe_target(root, backup / "manifest.json")
    manifest = json.loads(transaction.read_file(backup / "manifest.json")[0])
    for entry in manifest["files"]:
        relative = transaction.relative(entry["path"])
        transaction.check(destination_for(entry["source"]) == Path(relative),
                          "backup contains files outside the SDDM theme; use the installer that created it")
        safe_target(root, root / relative)
        if entry["before"] is not None:
            safe_target(root, backup / "files" / relative)
    transaction.restore_system_files(root, backup, backup_root=BACKUPS,
                                     destination_for=destination_for, expected_kind=KIND)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--system-login", action="store_true", help="select SDDM theme installation")
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--check", action="store_true", help="check host dependencies")
    action.add_argument("--dry-run", action="store_true", help="preview without writing")
    action.add_argument("--install", action="store_true", help="install without selecting the theme")
    action.add_argument("--restore", type=Path, metavar="BACKUP", help="restore an SDDM theme backup")
    parser.add_argument("--destdir", type=Path, help="isolated system-root tree, not a home directory")
    args = parser.parse_args()
    root = Path(os.path.abspath(args.destdir)) if args.destdir else Path("/")
    source = Path(__file__).resolve().parents[1]
    old_umask = os.umask(0o022)
    try:
        transaction.check(sys.version_info >= (3, 11), "Python 3.11 or later is required")
        if args.destdir:
            transaction.check(root != Path("/") and not args.check,
                              "--destdir requires an isolated root and cannot be used with --check")
            check_isolated_root(root)
        elif (args.install or args.restore) and os.geteuid() != 0:
            sudo = "/usr/bin/sudo"
            transaction.check(os.access(sudo, os.X_OK), "sudo is required for live system-login install/restore")
            print("Requesting sudo for SDDM theme files.", flush=True)
            os.execv(sudo, [sudo, "-u", "root", "--", "/usr/bin/python3", "-B",
                            str(Path(__file__).resolve()), *sys.argv[1:]])
        if args.check or (args.install and not args.destdir):
            transaction.check(os.access("/usr/bin/sddm-greeter-qt6", os.X_OK),
                              "missing sddm-greeter-qt6; install SDDM through the OS package manager")
        if args.check:
            print("system-login: sddm-greeter-qt6 available")
        elif args.restore:
            restore(root, Path(os.path.abspath(args.restore)))
        else:
            changes = preflight(root, source)
            for entry in changes:
                print(f"{'replace + back up' if entry['before'] else 'create'} {entry['path']}")
            print(f"{len(changes)} SDDM theme file(s) would change. The selected theme and services are untouched.")
            if args.install:
                transaction.install_system_files(root, changes, {"kind": KIND, **stage.provenance(source)},
                                                 backup_root=BACKUPS, destination_for=destination_for,
                                                 expected_kind=KIND)
    except (transaction.InstallError, OSError, RuntimeError, ValueError, KeyError, TypeError) as error:
        print(f"install-login: {error}", file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        print("install-login: interrupted", file=sys.stderr)
        return 130
    finally:
        os.umask(old_umask)
    return 0


if __name__ == "__main__":
    sys.exit(main())
