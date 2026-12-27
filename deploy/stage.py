#!/usr/bin/env python3
"""Plan a Harmony install from a checkout or unpacked source archive."""

from dataclasses import dataclass
from pathlib import Path, PurePosixPath
import stat
import subprocess


class StageError(Exception):
    """The source or destination cannot safely be staged."""


RUNTIME_ROOTS = ("components", "dmenu", "harmony-panel", "harmony-polkit", "lock")
ENTRYPOINTS = ("panel.qml", "notifications.qml", "screenshot.qml", "polkit.qml", "lock.qml", "wallpaper.qml", "idle.qml")
LOCK_PAM_EXAMPLES = ("integrations/pam/harmony-lock", "integrations/pam/harmony-lock-fingerprint")
LOCK_PAM_RUNTIME = ("lock/pam/harmony-lock", "lock/pam/other")
LOCK_WALLPAPER_ASSETS = ("lock/shaders/kawase-down.frag.qsb", "lock/shaders/kawase-up.frag.qsb",
                         "lock/shaders/finish.frag.qsb",
                         "lock/shaders/blue-noise.png")
RELEASE_DOCS = ("README.md", "docs/ARCH_MIGRATION.md", "docs/DEPENDENCIES.md",
                "docs/DEVELOPMENT.md", "docs/INTEGRATIONS.md",
                "docs/ACTION_HELPERS.md", "docs/LOCK.md", "deploy/README.md",
                "harmony-notifications/README.md", "harmony-polkit/README.md",
                "integrations/voxtype/osd/harmony/README.md")
IGNORED_DIRS = {"tests", "docs", "__pycache__", "node_modules"}
RESOURCE_SUFFIXES = {".qml", ".js", ".svg", ".png", ".jpg", ".jpeg", ".webp",
                     ".gif", ".ttf", ".otf", ".woff", ".woff2"}


def destination(path):
    """Classify only explicitly owned runtime roots; never scan the whole repo."""
    parts = path.parts
    # Only the panel imports the catalogue, through its components alias.
    if path == PurePosixPath("components/ActionCatalogue.js"):
        return None
    if str(path) in RELEASE_DOCS:
        return PurePosixPath("share/harmony", path)
    if str(path) in LOCK_PAM_EXAMPLES:
        # Inactive examples only. The home installer never writes /etc/pam.d.
        return PurePosixPath("share/harmony/examples/pam", path.name)
    if str(path) in LOCK_PAM_RUNTIME:
        return PurePosixPath("share/harmony", path)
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
    if parts[0] == "bin":
        if len(parts) != 2:
            raise StageError(f"wrapper must be directly in bin/: {path}")
        return path
    if parts[:2] == ("config", "harmony") and path.suffix in {".json", ".jsonc"}:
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
                mode = resolved.stat().st_mode
                if not stat.S_ISREG(mode):
                    raise StageError(f"source is not a regular file: {path}")
                if path.parts[0] == "bin" and not mode & stat.S_IXUSR:
                    raise StageError(f"entrypoint must be executable: {path}")
                entries.append(Entry(resolved, str(path), dest))

    roots = (*RUNTIME_ROOTS, *ENTRYPOINTS, *LOCK_PAM_EXAMPLES, "bin", "config/harmony", "systemd",
             "integrations/hyprland/harmony.lua", "integrations/voxtype/osd/harmony",
             "licenses", "LICENSE", "LICENSE.txt", "LICENSE.md", "COPYING", "NOTICE", *RELEASE_DOCS)
    for name in roots:
        local = source / name
        if local.exists() or local.is_symlink():
            visit(local, PurePosixPath(name))
    origins = {entry.origin for entry in entries}
    missing_pam = set(LOCK_PAM_RUNTIME) - origins
    if missing_pam:
        raise StageError("missing locker PAM runtime files: " + ", ".join(sorted(missing_pam)))
    missing_shaders = set(LOCK_WALLPAPER_ASSETS) - origins
    if missing_shaders:
        raise StageError("missing lock wallpaper assets; run make wallpaper-noise wallpaper-shaders: "
                         + ", ".join(sorted(missing_shaders)))
    missing_entrypoints = set(ENTRYPOINTS) - origins
    if missing_entrypoints:
        raise StageError(f"missing release entrypoints: {', '.join(sorted(missing_entrypoints))}")
    paths = {entry.destination for entry in entries}
    if len(paths) != len(entries):
        raise StageError("staged file collision")
    for path in paths:
        if any(parent in paths for parent in path.parents):
            raise StageError(f"staged file/directory collision: {path}")
    return entries


def provenance(source):
    """Record optional Git metadata for the system-login journal."""
    try:
        def git(*args):
            return subprocess.run(["git", "-C", str(source), *args], check=True,
                                  capture_output=True, timeout=10).stdout.decode().strip()
        return {"source_revision": git("rev-parse", "HEAD"),
                "source_dirty": bool(git("status", "--porcelain"))}
    except (OSError, subprocess.SubprocessError, UnicodeError):
        return {"source_revision": None, "source_dirty": None}
