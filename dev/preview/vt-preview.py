#!/usr/bin/python3
"""Run the dummy greeter on physical outputs from an already logged-in VT."""

import argparse
import json
import os
from pathlib import Path
import re
import resource
import subprocess
import sys
import tempfile

from preview_session import environment, print_controls, run_session


def compositor_config(base, inputs=Path("/etc/harmony/login-input.sway")):
    original = Path(__file__).resolve().with_name("vt-preview-sway.conf")
    if not inputs.exists():
        return original
    if not inputs.is_file():
        raise RuntimeError("login input settings must be a regular Sway configuration file")
    # Compose only in the private runtime tree, never rewrite the source config.
    config = base / "sway.conf"
    config.write_text(original.read_text() + "\ninclude " + json.dumps(str(inputs.resolve())) + "\n")
    print(f"Using persistent login input settings: {inputs}", flush=True)
    return config


def current_session():
    if os.geteuid() == 0:
        raise RuntimeError("run as your normal VT user, never root or sudo")
    if not sys.stdin.isatty():
        raise RuntimeError("run directly from a logged-in Linux VT, not a pipe or desktop terminal")
    terminal = os.ttyname(sys.stdin.fileno())
    native = re.fullmatch(r"/dev/tty([1-9][0-9]*)", terminal)
    if not native:
        raise RuntimeError("run from a plain getty VT; kmscon handoff is unsafe and unsupported")
    if os.tcgetpgrp(sys.stdin.fileno()) != os.getpgrp():
        raise RuntimeError("run the preview in the foreground of the VT shell")
    # Verify the caller's existing logind session, never create or activate one.
    properties = ("Id", "User", "Type", "Class", "Active", "Remote", "VTNr", "Seat", "TTY")
    command = ["/usr/bin/loginctl", "show-session", "self", "--no-pager"]
    command.extend(f"--property={name}" for name in properties)
    result = subprocess.run(command, check=True, capture_output=True, text=True, timeout=5,
        env={"PATH": "/usr/bin:/bin", "LC_ALL": "C.UTF-8"})
    session = dict(line.split("=", 1) for line in result.stdout.splitlines() if "=" in line)
    if (session.get("User") != str(os.getuid()) or session.get("Type") != "tty"
            or session.get("Class") != "user" or session.get("Active") != "yes"
            or session.get("Remote") != "no"
            or not re.fullmatch(r"[1-9][0-9]*", session.get("VTNr", ""))
            or session.get("TTY") != terminal.removeprefix("/dev/")
            or (native is not None and session.get("VTNr") != native[1])
            or not session.get("Id") or not session.get("Seat")):
        raise RuntimeError("an active, local logind tty session owned by you is required")
    return session


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scene", choices=("greeter",), nargs="?", default="greeter")
    parser.add_argument("--scaling", choices=("native", "physical"), default="physical")
    parser.add_argument("--scale-owner", choices=("content", "compositor"), default="content")
    parser.add_argument("--ui-scale", type=float, default=1)
    parser.add_argument("--refresh", choices=("maximum", "unchanged"), default="maximum")
    parser.add_argument("--quickshell", choices=("/usr/bin/quickshell", "/opt/quickshell-greetd/bin/quickshell"),
                        default="/usr/bin/quickshell", help="explicit preview runtime; desktop PATH is unchanged")
    args = parser.parse_args()
    if not 0.5 <= args.ui_scale <= 3:
        parser.error("--ui-scale must be between 0.5 and 3")
    if args.scale_owner == "compositor" and args.scaling != "physical":
        parser.error("compositor-owned scaling requires --scaling physical")
    session = current_session()
    for program in ("sway", "swaymsg", "timeout", "dbus-daemon"):
        if not os.access(Path("/usr/bin", program), os.X_OK):
            parser.error(f"missing executable /usr/bin/{program}")
    if not os.access(args.quickshell, os.X_OK):
        parser.error(f"missing executable {args.quickshell}")
    source = Path(__file__).resolve().parents[2]
    with tempfile.TemporaryDirectory(prefix="harmony-vt-") as scratch:
        base = Path(scratch)
        env = environment(base, args.scaling, args.ui_scale)
        env.update({"WLR_BACKENDS": "drm,libinput", "LIBSEAT_BACKEND": "logind",
                    "HARMONY_PREVIEW_NATIVE": "1", "HARMONY_PREVIEW_SCALE_OWNER": args.scale_owner,
                    "HARMONY_PREVIEW_REFRESH": args.refresh,
                    "XDG_SESSION_ID": session["Id"], "XDG_SEAT": session["Seat"],
                    "XDG_VTNR": session["VTNr"]})
        resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
        print(f"Harmony dummy greeter: physical outputs on VT{session['VTNr']}, helper PID {os.getpid()}.", flush=True)
        print(f"Quickshell runtime: {args.quickshell}", flush=True)
        print("Your other session remains running. No login hooks or display-manager changes.", flush=True)
        print_controls()

        def recheck():
            if current_session() != session:
                raise RuntimeError("VT session changed before compositor launch")

        config = compositor_config(base)
        return run_session(source, base, env, config=config, label="vt-preview",
                           prelaunch=recheck, quickshell=args.quickshell)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        print(f"harmony-vt-preview operation=run result=failed error={error}", file=sys.stderr)
        sys.exit(1)
