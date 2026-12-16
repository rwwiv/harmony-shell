#!/usr/bin/env python3
"""Build an offline Harmony payload from a checkout or unpacked source archive."""

import argparse
from dataclasses import dataclass
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import stat
import subprocess
import sys


class StageError(Exception):
    """The source or destination cannot safely be staged."""


RUNTIME_ROOTS = ("components", "dmenu", "harmony-panel", "harmony-polkit", "lock")
ENTRYPOINTS = ("panel.qml", "notifications.qml", "screenshot.qml", "polkit.qml", "lock.qml")
# Restore-only paths from before the auth components moved.
LEGACY_AUTH_FILES = (
    "AuthScene.qml", "AuthStyle.qml", "PositionShift.qml", "StatusLabel.qml",
    "StartupIndicator.qml", "HarmonyMark.qml", "AuthButton.qml", "AuthIcon.qml",
    "AuthChoice.qml", "ChoiceRow.qml", "CredentialField.qml", "PowerMenu.qml",
    "PreviewPosition.qml", "PreviewSlider.qml",
)
LEGACY_AUTH_DEPENDENCIES = ("DisplayScale.js", "PowerController.qml", "PowerPolicy.js")
LOCK_PAM_EXAMPLES = ("integrations/pam/harmony-lock", "integrations/pam/harmony-lock-fingerprint")
LOCK_WALLPAPER_ASSETS = ("lock/shaders/gaussian.frag.qsb", "lock/shaders/finish.frag.qsb",
                         "lock/shaders/blue-noise.png")
INSTALLER_FILES = ("setup.sh", "deploy/install.py", "deploy/stage.py", "dependencies.json")
RELEASE_DOCS = ("README.md", "DESIGN.md", "docs/DEPENDENCIES.md", "docs/INTEGRATIONS.md",
                "docs/RELEASING.md", "docs/ACTION_HELPERS.md", "docs/LOCK.md", "deploy/README.md",
                "harmony-panel/README.md", "harmony-notifications/README.md",
                "dmenu/README.md", "components/README.md", "components/STYLE.md",
                "components/ACTIONS.md", "harmony-panel/STYLE.md",
                "harmony-panel/DESIGN_LANGUAGE.md", "harmony-panel/AGENTS.md",
                "harmony-panel/TUNNELS.md", "harmony-polkit/README.md",
                "integrations/voxtype/osd/harmony/README.md")
IGNORED_DIRS = {"tests", "docs", "__pycache__", "node_modules", "migration"}
RESOURCE_SUFFIXES = {".qml", ".js", ".svg", ".png", ".jpg", ".jpeg", ".webp",
                     ".gif", ".ttf", ".otf", ".woff", ".woff2"}


def destination(path):
    """Classify only explicitly owned runtime roots; never scan the whole repo."""
    parts = path.parts
    if str(path) in RELEASE_DOCS:
        return PurePosixPath("share/harmony", path)
    if str(path) in LOCK_PAM_EXAMPLES:
        # Inactive examples only. The home installer never writes /etc/pam.d.
        return PurePosixPath("share/harmony/examples/pam", path.name)
    if parts[:2] == ("lock", "shaders"):
        if path.suffix == ".frag":
            return None
        if path.suffix == ".qsb":
            return PurePosixPath("share/harmony", path)
    license_file = (path.name.startswith("LICENSE") or path.name.endswith("-LICENSE")
                    or path.name in {"COPYING", "NOTICE"})
    if any(part.startswith(".") or part in IGNORED_DIRS for part in parts):
        return None
    if parts[0] == "licenses" or (len(parts) == 1 and path.name in {"LICENSE", "LICENSE.txt", "LICENSE.md", "COPYING", "NOTICE"}):
        return PurePosixPath("share/harmony", path)
    if path.suffix in {".pyc", ".pyo"} or (path.suffix == ".md" and not license_file):
        return None
    if str(path) in INSTALLER_FILES:
        return path
    if parts[0] == "bin":
        if len(parts) != 2:
            raise StageError(f"wrapper must be directly in bin/: {path}")
        return path
    if parts[:2] == ("config", "harmony") and path.suffix == ".json":
        return path
    if parts[0] == "systemd" and path.suffix in {".service", ".conf", ".socket", ".timer", ".target"}:
        return PurePosixPath("templates", path)
    if path == PurePosixPath("integrations/hyprland/harmony.lua"):
        return path
    if parts[:4] == ("integrations", "voxtype", "osd", "harmony"):
        if (path.suffix in RESOURCE_SUFFIXES or path.name in {"qmldir", "voxtype-osd.toml"}
                or license_file):
            return path
    if str(path) in ENTRYPOINTS:
        return PurePosixPath("share/harmony", path)
    if parts[0] in RUNTIME_ROOTS:
        # Superseded integration templates are not installed as helper scripts.
        if len(parts) > 1 and parts[1] in {"systemd", "hyprland"}:
            return None
        if path == PurePosixPath("dmenu/calculator/numbat/config.toml"):
            return PurePosixPath("lib/harmony", path)
        if path.suffix in {".py", ".sh", ".lua"}:
            return PurePosixPath("lib/harmony", path)
        if (path.suffix in RESOURCE_SUFFIXES or path.name == "qmldir" or license_file
                or ("assets" in parts and path.suffix in {".json", ".txt"})):
            return PurePosixPath("share/harmony", path)
    raise StageError(f"unknown runtime file, add an explicit staging rule: {path}")


def restore_destination(path):
    if path.parent == PurePosixPath("authui") and path.name in LEGACY_AUTH_FILES:
        return PurePosixPath("share/harmony", path)
    if path.parent == PurePosixPath("login") and path.name in LEGACY_AUTH_DEPENDENCIES:
        return PurePosixPath("share/harmony", path)
    if path.parts[:2] == ("lock", "shaders") and path.suffix == ".frag":
        return PurePosixPath("share/harmony", path)
    return destination(path)


@dataclass(frozen=True)
class Entry:
    source: Path
    origin: str
    destination: PurePosixPath


def plan(source):
    """Include working-tree bytes, including untracked runtime additions."""
    entries = []
    visited = set()

    def visit(local, path, ancestors=()):
        if path in visited:
            return
        visited.add(path)
        if (str(path) not in RELEASE_DOCS
                and any(part.startswith(".") or part in IGNORED_DIRS for part in path.parts)):
            return
        if path.parts[0] in RUNTIME_ROOTS and len(path.parts) > 1 and path.parts[1] in {"systemd", "hyprland"}:
            return
        # These consumers import the canonical tree, not the panel's local alias.
        if (path.parts[:3] == ("harmony-panel", "components", "auth")
                or path.parts[:4] == ("harmony-panel", "components", "assets", "symbols")):
            return
        resolved = local.resolve(strict=True)
        if not resolved.is_relative_to(source):
            raise StageError(f"symlink escapes source: {path}")
        if resolved.is_dir():
            if resolved in ancestors:
                raise StageError(f"directory symlink cycle: {path}")
            if local.is_symlink() and path.name != "components":
                raise StageError(f"unsupported directory symlink: {path}")
            for child in sorted(resolved.iterdir()):
                visit(child, path / child.name, (*ancestors, resolved))
        else:
            dest = destination(path)
            if dest is not None:
                if not stat.S_ISREG(resolved.stat().st_mode):
                    raise StageError(f"source is not a regular file: {path}")
                entries.append(Entry(resolved, str(path), dest))

    roots = (*RUNTIME_ROOTS, *ENTRYPOINTS, *LOCK_PAM_EXAMPLES, "bin", "config/harmony", "systemd",
             "integrations/hyprland/harmony.lua", "integrations/voxtype/osd/harmony",
             "licenses", "LICENSE", "LICENSE.txt", "LICENSE.md", "COPYING", "NOTICE",
             *INSTALLER_FILES, *RELEASE_DOCS)
    for name in roots:
        local = source / name
        if local.exists() or local.is_symlink():
            visit(local, PurePosixPath(name))
    paths = {entry.destination for entry in entries}
    missing_shaders = set(LOCK_WALLPAPER_ASSETS) - {entry.origin for entry in entries}
    if missing_shaders:
        raise StageError("missing lock wallpaper assets; run make wallpaper-noise wallpaper-shaders: " + ", ".join(sorted(missing_shaders)))
    if len(paths) != len(entries):
        raise StageError("staged file collision")
    for path in paths:
        if any(parent in paths for parent in path.parents):
            raise StageError(f"staged file/directory collision: {path}")
    return entries


def provenance(source):
    """Git is optional metadata, never the authority for payload membership."""
    try:
        def git(*args):
            return subprocess.run(["git", "-C", str(source), *args], check=True,
                                  capture_output=True, timeout=10).stdout.decode().strip()
        return {"source_revision": git("rev-parse", "HEAD"),
                "source_dirty": bool(git("status", "--porcelain"))}
    except (OSError, subprocess.SubprocessError, UnicodeError):
        return {"source_revision": None, "source_dirty": None}


def stage(source, output):
    source = Path(source).resolve(strict=True)
    output = Path(os.path.abspath(output))
    if any(path.is_symlink() for path in (output, *output.parents)):
        raise StageError(f"output must not traverse symlinks: {output}")
    if output == source or source.is_relative_to(output) or output.is_relative_to(source):
        raise StageError("output must be outside the source tree")
    existed = output.exists()
    if existed and (not output.is_dir() or any(output.iterdir())):
        raise StageError(f"output collision, expected a new or empty directory: {output}")
    entries = plan(source)
    manifest = {"schema_version": 1, **provenance(source), "files": []}
    created = False
    try:
        if not existed:
            output.mkdir()
            created = True
        for entry in entries:
            target = output / entry.destination
            target.parent.mkdir(parents=True, exist_ok=True)
            with entry.source.open("rb") as reader, target.open("xb") as writer:
                shutil.copyfileobj(reader, writer)
            mode = stat.S_IMODE(entry.source.stat().st_mode) & 0o777
            target.chmod(mode)
            manifest["files"].append({"source": entry.origin, "destination": str(entry.destination),
                                      "mode": oct(mode), "sha256": hashlib.sha256(target.read_bytes()).hexdigest()})
        with (output / "manifest.json").open("x") as stream:
            json.dump(manifest, stream, indent=2)
            stream.write("\n")
    except BaseException:
        if created:
            shutil.rmtree(output)
        elif existed:
            for child in output.iterdir():
                if child.is_dir() and not child.is_symlink():
                    shutil.rmtree(child)
                else:
                    child.unlink()
        raise
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        manifest = stage(args.source, args.output)
    except (StageError, OSError, RuntimeError, subprocess.SubprocessError) as error:
        print(f"stage: {error}", file=sys.stderr)
        return 2
    print(f"Staged {len(manifest['files'])} files in {args.output}; not installed or activated.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
