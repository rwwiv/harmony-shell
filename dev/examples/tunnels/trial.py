"""Remove a running pre-release tunnel trial. New tunnels use the panel."""

import argparse
import os
from pathlib import Path
import re
import subprocess


def stop(name):
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]{0,47}", name):
        raise ValueError("invalid tunnel name")
    unit = f"harmony-trial@{name}.service"
    path = Path(os.environ["XDG_RUNTIME_DIR"]) / "systemd/user" / unit
    if path.is_symlink() or not path.read_text().startswith("# Temporary Harmony tunnel trial\n"):
        raise ValueError(f"not a trial unit: {path}")
    subprocess.run(["systemctl", "--user", "stop", unit], check=True, timeout=40)
    path.unlink()
    subprocess.run(["systemctl", "--user", "daemon-reload"], check=True, timeout=40)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["stop"])
    parser.add_argument("name")
    args = parser.parse_args()
    try:
        stop(args.name)
    except (KeyError, OSError, ValueError, subprocess.SubprocessError) as error:
        raise SystemExit(str(error))
