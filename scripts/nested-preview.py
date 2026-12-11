#!/usr/bin/python3
"""Run the dummy greeter in a nested Wayland compositor."""

import argparse
import os
from pathlib import Path
import resource
import subprocess
import sys
import tempfile

from preview_session import environment, print_controls, run_session


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scene", choices=("greeter",), nargs="?", default="greeter")
    parser.add_argument("--outputs", type=int, choices=(1, 2), default=1)
    parser.add_argument("--scaling", choices=("native", "physical"), default="physical")
    parser.add_argument("--ui-scale", type=float, default=1)
    args = parser.parse_args()
    if not 0.5 <= args.ui_scale <= 3:
        parser.error("--ui-scale must be between 0.5 and 3")
    if os.geteuid() == 0:
        parser.error("run as your normal desktop user, never root")
    runtime = os.environ.get("XDG_RUNTIME_DIR", "")
    display = os.environ.get("WAYLAND_DISPLAY", "")
    if not runtime or not display:
        parser.error("launch from an existing Wayland desktop; TTY/DRM fallback is forbidden")
    parent_socket = Path(display) if Path(display).is_absolute() else Path(runtime) / display
    if not parent_socket.is_socket():
        parser.error("the parent Wayland socket is unavailable")
    for program in ("sway", "quickshell", "dbus-daemon"):
        if not Path("/usr/bin", program).is_file():
            parser.error(f"missing /usr/bin/{program}")
    source = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="harmony-nested-") as scratch:
        base = Path(scratch)
        env = environment(base, args.scaling, args.ui_scale)
        env.update({"WAYLAND_DISPLAY": str(parent_socket), "WLR_BACKENDS": "wayland",
                    "WLR_WL_OUTPUTS": str(args.outputs), "WLR_LIBINPUT_NO_DEVICES": "1",
                    "QT_QUICK_BACKEND": "software"})
        resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
        print(f"Harmony dummy greeter: {args.outputs} nested output(s), 1280x800 at scale 1.", flush=True)
        print_controls()
        return run_session(source, base, env)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        print(f"harmony-nested operation=run result=failed error={error}", file=sys.stderr)
        sys.exit(1)
