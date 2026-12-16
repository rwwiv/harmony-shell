#!/usr/bin/env python3
"""Build a local preview source archive from Git HEAD."""

import argparse
from pathlib import Path
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=Path("dist/harmony-shell-preview.tar.gz"))
    args = parser.parse_args()
    source = Path(__file__).resolve().parents[1]
    output = args.output.absolute()
    created = False
    try:
        if any(path.is_symlink() for path in (output, *output.parents)):
            raise ValueError("archive output must not traverse symlinks")
        output.parent.mkdir(parents=True, exist_ok=True)
        with output.open("xb") as stream:
            created = True
            subprocess.run(["git", "archive", "--format=tar.gz", "--prefix=harmony-shell/", "HEAD"],
                           cwd=source, stdout=stream, check=True, timeout=120)
        print(f"Built {output} from Git HEAD")
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        if created:
            output.unlink(missing_ok=True)
        print(f"package: {error}", file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        if created:
            output.unlink(missing_ok=True)
        print("package: interrupted", file=sys.stderr)
        return 130
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
