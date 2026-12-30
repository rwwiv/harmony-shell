#!/usr/bin/env python3
"""Stage a Harmony development checkout in a user's home directory."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

import stage
from install import (
    CORE_MODULES, SYSTEM_PYTHON, InstallError, check, check_xdg, install_home_files,
    install_path, missing_python_modules, preflight,
    built_helpers,
)


SOURCE = Path(__file__).resolve().parents[1]
REQUIRED_COMMANDS = (SYSTEM_PYTHON, "quickshell", "systemctl", "systemd-run", "setpriv", "timeout",
                     "prlimit", "make", "c++", "pkg-config")
SYSTEM_RUNTIME = (Path("/usr/share/harmony/panel.qml"), Path("/usr/lib/systemd/user/harmony-shell.service"))


def dev_path(path):
    if path.parts[0] == "integrations":
        # Leave the developer's active Hyprland and Voxtype configuration alone.
        return Path(".local/share/harmony", path)
    return install_path(path)


def check_dependencies():
    missing = [command for command in REQUIRED_COMMANDS if not shutil.which(command)]
    if SYSTEM_PYTHON not in missing:
        missing.extend(f"{SYSTEM_PYTHON} module {name}" for name in sorted(missing_python_modules(CORE_MODULES)))
    if "pkg-config" not in missing:
        for module in ("Qt6Gui", "tinysparql-3.0"):
            if subprocess.run(["pkg-config", "--exists", module], timeout=10).returncode:
                missing.append(f"{module} development files")
    check(not missing, "missing development dependencies: " + ", ".join(missing))
    print("Core development dependencies available. See docs/DEPENDENCIES.md for optional features.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_mutually_exclusive_group()
    actions.add_argument("--check", action="store_true", help="check core development dependencies")
    actions.add_argument("--dry-run", action="store_true", help="preview file changes (default)")
    actions.add_argument("--install", action="store_true", help="copy files without activating them")
    parser.add_argument("--destdir", type=Path, help="stage into a separate home-like directory instead of your home")
    args = parser.parse_args()
    try:
        check(sys.version_info >= (3, 11), "Python 3.11 or later is required")
        check(os.geteuid() != 0, "run as your desktop user, not root")
        if args.check:
            check(not args.destdir, "--check checks the host and does not accept --destdir")
            check_dependencies()
            return 0

        user_home = Path.home()
        home = Path(os.path.abspath(args.destdir)) if args.destdir else user_home
        check(home != Path("/"), "refusing to install into /")
        if args.destdir:
            check(home != user_home, "--destdir must be separate from your home")
        else:
            check_xdg(home)
            if conflicts := [str(path) for path in SYSTEM_RUNTIME if path.exists()]:
                raise InstallError("system Harmony install present: " + ", ".join(conflicts)
                                   + "; use --destdir for isolated staging")
            if args.install:
                check_dependencies()

        changes = preflight(home, stage.plan(SOURCE), destination_for=dev_path)
        changes.extend(built_helpers(home, SOURCE, install=args.install))
        if args.install:
            install_home_files(changes)
        else:
            print(f"{len(changes)} file(s) would change. Dry run; use --install to apply.")
    except (InstallError, stage.StageError, OSError, RuntimeError, subprocess.SubprocessError) as error:
        parser.exit(2, f"dev-setup: {error}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
