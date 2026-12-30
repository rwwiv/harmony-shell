#!/usr/bin/env python3
"""Preview or back up unowned files that conflict with built Harmony packages."""

import argparse
from dataclasses import dataclass
import os
from pathlib import Path, PurePosixPath
import subprocess
import tarfile

import audit_arch_session
from install import BUILT_HELPERS, InstallError, LEGACY_LOCK_PASSWORD_PROFILES, check, relative
import install_login
import stage
import stage_arch


SOURCE = stage_arch.SOURCE
PAM_FILES = {
    PurePosixPath("etc/pam.d", Path(origin).name): SOURCE / origin
    for origin in stage.LOCK_PAM_EXAMPLES
}
ARCHIVE_METADATA = {PurePosixPath(name) for name in (".PKGINFO", ".BUILDINFO", ".MTREE")}
PACMAN_LOCK = PurePosixPath("var/lib/pacman/db.lck")


@dataclass(frozen=True)
class Conflict:
    path: PurePosixPath
    identity: tuple


def package_paths():
    shell = {stage_arch.package_path(entry.destination) for entry in stage.plan(SOURCE)}
    shell.update(PAM_FILES)
    shell.add(PurePosixPath("usr/lib/harmony/lock/fingerprint-auth"))
    shell.update(stage_arch.package_path(destination.relative_to(".local")) for destination, _, _ in BUILT_HELPERS)
    shell.update(PurePosixPath("usr/share/licenses/harmony-shell", name)
                 for name in ("LICENSE", "NOTICE"))
    return {
        "harmony-shell": shell,
        "harmony-sddm": set(install_login.DESTINATIONS.values()),
    }


def archive_paths(archive, expected):
    with tarfile.open(archive, "r:*") as package:
        members = {}
        for member in package:
            name = relative(member.name)
            if member.isdir():
                continue
            check(member.isfile() and name not in members,
                  f"{archive}: unexpected entry type or duplicate path: {name}")
            members[name] = member
        info = members.get(PurePosixPath(".PKGINFO"))
        check(info is not None and info.size <= 16384, f"{archive}: missing or oversized .PKGINFO")
        with package.extractfile(info) as stream:
            names = [line.removeprefix("pkgname = ") for line in stream.read().decode().splitlines()
                     if line.startswith("pkgname = ")]
        check(len(names) == 1 and names[0] in expected, f"{archive}: not a Harmony package")
        name = names[0]
        paths = members.keys() - ARCHIVE_METADATA
        check(paths == expected[name], f"{archive}: payload differs from this checkout; rebuild first")
        for path in paths & PAM_FILES.keys():
            with package.extractfile(members[path]) as stream:
                stock = PAM_FILES[path].read_bytes()
                check(members[path].size == len(stock) and stream.read() == stock,
                      f"{archive}: {path} differs from the stock profile in this checkout; rebuild first")
    return name, paths


def installed_owners(paths):
    listing = command("/usr/bin/pacman", "-Ql", capture=True)
    wanted = {str(Path("/") / path): path for path in paths}
    owners = {}
    for line in listing.splitlines():
        package, separator, destination = line.partition(" ")
        if separator and destination.rstrip("/") in wanted:
            owners.setdefault(wanted[destination.rstrip("/")], set()).add(package)
    return owners


def file_identity(path):
    info = path.lstat()
    return (info.st_dev, info.st_ino, info.st_mode, info.st_uid, info.st_gid,
            info.st_size, info.st_mtime_ns, info.st_ctime_ns)


def find_conflicts(root, incoming, owners):
    result = []
    # Keep existing authentication profiles in place until the other moves succeed.
    for path in sorted(incoming, key=lambda entry: (entry in PAM_FILES, entry)):
        live = root / path
        install_login.safe_target(root, live)
        other_owners = owners.get(path, set()) - {incoming[path]}
        check(not other_owners, f"{live} belongs to {', '.join(sorted(other_owners))}; resolve manually")
        if not live.exists() or path in owners:
            continue
        identity = file_identity(live)
        if path in PAM_FILES:
            stock = (PAM_FILES[path].read_bytes(),)
            if path.name == "harmony-lock":
                stock += LEGACY_LOCK_PASSWORD_PROFILES
            check((identity[2] & 0o7777) == 0o644 and live.read_bytes() in stock,
                  f"{live} is not a stock PAM profile; review and move it manually")
        result.append(Conflict(path, identity))
    return result


def command(*args, capture=False, timeout=30):
    result = subprocess.run(args, check=True, text=True, capture_output=capture, timeout=timeout)
    return result.stdout


def require_idle_locker_retired():
    lockers = [str(resident.pid) for resident in audit_arch_session.residents(Path.home())
               if resident.purpose == "locker"]
    check(not lockers, "Harmony locker is still running (PID "
          + ", ".join(lockers) + "); retire it while unlocked before moving PAM profiles")


def apply(root, conflicts, incoming):
    moving_pam = any(conflict.path in PAM_FILES for conflict in conflicts)
    if moving_pam:
        require_idle_locker_retired()
    # Authenticate sudo without executing the checkout as root, then recheck the plan.
    command("/usr/bin/sudo", "-v", timeout=120)
    db_lock = root / PACMAN_LOCK
    check(not db_lock.exists(), f"package database is locked: {db_lock}")
    check(find_conflicts(root, incoming, installed_owners(incoming)) == conflicts,
          "conflicts changed since preview; rerun the script")
    backup_parent = root / "var/lib"
    install_login.safe_target(root, backup_parent, directory=True)
    backup = Path(command("/usr/bin/sudo", "-n", "/usr/bin/mktemp", "-d",
                          str(backup_parent / "harmony-arch-backup.XXXXXXXX"), capture=True).strip())
    print(f"Backup directory: {backup}", flush=True)
    for conflict in conflicts:
        check(not db_lock.exists(), f"package database is locked: {db_lock}")
        live = root / conflict.path
        saved = backup / conflict.path
        if conflict.path in PAM_FILES:
            require_idle_locker_retired()
        install_login.safe_target(root, live)
        check(file_identity(live) == conflict.identity, f"{live} changed; stopped with backups in {backup}")
        command("/usr/bin/sudo", "-n", "/usr/bin/mkdir", "-p", "--", str(saved.parent))
        command("/usr/bin/sudo", "-n", "/usr/bin/mv", "-T", "--update=none-fail", "--", str(live), str(saved))
        print(f"Moved {live}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="move unowned conflicts; default is read-only")
    parser.add_argument("archives", nargs="+", type=Path, help="the exact package archives to install")
    args = parser.parse_args()
    try:
        check(os.geteuid() != 0, "run as the desktop user, not root")
        expected = package_paths()
        incoming = {}
        packages = set()
        for archive in args.archives:
            name, paths = archive_paths(archive, expected)
            check(name not in packages and not paths.intersection(incoming),
                  f"{archive}: duplicate package or overlapping archives")
            packages.add(name)
            incoming.update(dict.fromkeys(paths, name))
        root = Path("/")
        if "harmony-shell" in packages:
            audit_arch_session.report(Path.home())
        conflicts = find_conflicts(root, incoming, installed_owners(incoming))
        if not conflicts:
            print("No unowned Harmony package conflicts.")
            return
        for conflict in conflicts:
            print(f"Would back up /{conflict.path}")
        if args.apply:
            apply(root, conflicts, incoming)
        else:
            print("Dry run. Use --apply while unlocked to move these files aside.")
    except (InstallError, stage.StageError, OSError, ValueError, tarfile.TarError,
            subprocess.SubprocessError) as error:
        if isinstance(error, subprocess.CalledProcessError) and error.stderr:
            parser.exit(2, f"prepare-arch-install: {error.stderr.strip()}\n")
        parser.exit(2, f"prepare-arch-install: {error}\n")


if __name__ == "__main__":
    main()
