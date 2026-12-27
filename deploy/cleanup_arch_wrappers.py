#!/usr/bin/env python3
"""Move the old setup.sh wrappers aside after installing harmony-shell."""

import argparse
import os
from pathlib import Path
import subprocess
import tempfile

from install import InstallError, check, safe_path


WRAPPERS = ("harmony-ipc", "harmony-lock", "tunnelctl")


def check_packaged_wrapper(name):
    path = Path("/usr/bin") / name
    safe_path(path)
    check(path.is_file() and os.access(path, os.X_OK), f"missing executable: {path}")
    result = subprocess.run(
        ["/usr/bin/pacman", "-Qqo", "--", str(path)],
        capture_output=True, text=True, timeout=5,
    )
    if result.returncode != 0:
        raise InstallError(f"cannot verify package ownership of {path}: {result.stderr.strip()}")
    owner = result.stdout.strip()
    check(owner == "harmony-shell", f"{path} is owned by {owner!r}, not harmony-shell")


def cleanup(bin_dir, apply):
    candidates = []
    for name in WRAPPERS:
        wrapper = bin_dir / name
        safe_path(wrapper)
        if wrapper.exists():
            check_packaged_wrapper(name)
            candidates.append(wrapper)
    if not candidates:
        print("No old Harmony wrappers to move.")
        return
    if not apply:
        for wrapper in candidates:
            print(f"Would back up {wrapper}")
        print("Dry run. Use --apply to move these wrappers aside.")
        return

    backup = Path(tempfile.mkdtemp(prefix=".harmony-arch-backup-", dir=bin_dir))
    print(f"Backup directory: {backup}", flush=True)
    for wrapper in candidates:
        wrapper.rename(backup / wrapper.name)
        print(f"Moved {wrapper}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="move the files; default is read-only")
    args = parser.parse_args()
    try:
        check(os.geteuid() != 0, "run as the desktop user, not root")
        cleanup(Path.home() / ".local/bin", args.apply)
    except (InstallError, OSError, subprocess.TimeoutExpired) as error:
        parser.exit(2, f"cleanup-arch-wrappers: {error}\n")


if __name__ == "__main__":
    main()
