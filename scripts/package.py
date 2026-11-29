#!/usr/bin/env python3
"""Build a local, self-contained preview archive without publishing it."""

import argparse
import hashlib
from pathlib import Path
import sys
import tarfile
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "deploy"))
import stage


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=Path("dist/harmony-shell-preview.tar.gz"))
    args = parser.parse_args()
    source = Path(__file__).resolve().parents[1]
    output = args.output.absolute()
    created = False
    try:
        if any(path.is_symlink() for path in (output, *output.parents)):
            raise stage.StageError("archive output must not traverse symlinks")
        if output.exists():
            raise stage.StageError(f"archive already exists, choose a new output: {output}")
        # Stage independently of Git or a dirty index, just like setup itself.
        with tempfile.TemporaryDirectory(prefix="harmony-package-") as temporary:
            payload = Path(temporary) / "harmony-shell"
            manifest = stage.stage(source, payload)
            output.parent.mkdir(parents=True, exist_ok=True)
            with output.open("xb") as stream:
                created = True
                with tarfile.open(fileobj=stream, mode="w:gz") as archive:
                    archive.add(payload, arcname="harmony-shell")
        digest = hashlib.sha256(output.read_bytes()).hexdigest()
        print(f"Built {output} ({len(manifest['files'])} payload files)")
        print(f"SHA-256: {digest}")
        if not (source / "LICENSE").exists():
            print("Not cleared for public distribution: Harmony's license review is outstanding.")
    except (OSError, RuntimeError, tarfile.TarError, stage.StageError) as error:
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
