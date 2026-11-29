#!/usr/bin/env python3
"""Prepare external Harmony integrations, never install or activate them."""

import argparse
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import sys


INTEGRATIONS = (
    ".local/bin/harmony-menu",
    ".local/bin/harmony-launcher",
    ".local/bin/harmony-swayosd-client",
    ".local/bin/theme-set",
    ".config/systemd/user/harmony-panel.service",
    ".config/systemd/user/harmony-notifications.service",
    ".config/hypr/bindings/bindings.lua",
    ".config/voxtype/osd/harmony/HarmonyOsd.qml",
    ".local/bin/qs-dmenu",
)
CONFIG_FILES = ("settings.json", "native-osd", "notification-service")


class PreparationError(Exception):
    """An unsafe input or conflicting destination prevents preparation."""


def check_xdg(home):
    for variable, suffix in {
        "XDG_CONFIG_HOME": ".config", "XDG_DATA_HOME": ".local/share",
        "XDG_STATE_HOME": ".local/state", "XDG_CACHE_HOME": ".cache",
    }.items():
        value = os.environ.get(variable)
        if value and value != str(home / suffix):
            raise PreparationError(f"unsupported {variable} override")


@contextmanager
def open_directory(path):
    """Open each component without following links, including ancestor links."""
    path = Path(os.path.abspath(path))
    fd = os.open("/", os.O_RDONLY | os.O_DIRECTORY)
    try:
        for part in path.parts[1:]:
            child = os.open(
                part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd
            )
            os.close(fd)
            fd = child
        yield fd
    finally:
        os.close(fd)


def read_input(home, relative):
    """Return bytes and mode, or None for absent files; links are errors."""
    path = home / relative
    try:
        with open_directory(path.parent) as parent:
            fd = os.open(
                path.name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=parent
            )
            with os.fdopen(fd, "rb") as source:
                metadata = os.fstat(source.fileno())
                if not stat.S_ISREG(metadata.st_mode):
                    raise PreparationError(f"not a regular file: {relative}")
                return source.read(), stat.S_IMODE(metadata.st_mode)
    except FileNotFoundError:
        return None
    except OSError as error:
        # Do not include contents or values from the file in diagnostics.
        raise PreparationError(f"cannot safely read: {relative}") from error


def transform(relative, data, home):
    """Replace only known integration paths, not names or unrelated roots."""
    if relative == ".local/bin/qs-dmenu":
        data = data.replace(
            b'Path.home() / ".config/quickshell/dmenu"',
            b'Path.home() / ".local/lib/harmony/dmenu"',
        )
    mappings = (
        (".config/quickshell/dmenu/launcher_entry.py", ".local/lib/harmony/dmenu/launcher_entry.py"),
        (".config/quickshell/panel.qml", ".local/share/harmony/panel.qml"),
        (".config/quickshell/notifications.qml", ".local/share/harmony/notifications.qml"),
        (".config/quickshell/harmony-panel", ".local/lib/harmony/harmony-panel"),
        (".config/quickshell/dmenu", ".local/share/harmony/dmenu"),
        (".config/harmony-panel/settings.json", ".config/harmony/settings.json"),
        (".config/harmony-panel/native-osd", ".config/harmony/native-osd"),
        (".config/harmony-panel/notification-service", ".config/harmony/notification-service"),
    )
    # All observed shell, systemd and Lua home expressions, plus literal homes.
    prefixes = (b"$HOME/", b"${HOME}/", b"~/", b"%h/", os.fsencode(home) + b"/", b'"/')
    for old, new in mappings:
        for prefix in prefixes:
            before = prefix + old.encode()
            after = prefix + new.encode()
            # Directories may have children; leaf filenames must end here.
            directory = old.endswith(("/harmony-panel", "/dmenu"))
            boundary = rb"(?=/|[^A-Za-z0-9_./-]|$)" if directory else rb"(?=[^A-Za-z0-9_./-]|$)"
            data = re.sub(re.escape(before) + boundary, lambda _: after, data)
    # The XDG fallback is deliberately retained, only its known child changes.
    data = re.sub(
        re.escape(b'${XDG_CONFIG_HOME:-$HOME/.config}/harmony-panel/native-osd')
        + rb"(?=[^A-Za-z0-9_./-]|$)",
        lambda _: b'${XDG_CONFIG_HOME:-$HOME/.config}/harmony/native-osd',
        data,
    )
    if relative == ".config/voxtype/osd/harmony/HarmonyOsd.qml":
        data = data.replace(b'"/harmony-panel/settings.json"', b'"/harmony/settings.json"')
    if relative == ".local/bin/harmony-launcher":
        data = data.replace(
            b'"$config/launcher_entry.py"',
            b'"$HOME/.local/lib/harmony/dmenu/launcher_entry.py"',
        )
    return data


def prepare(home, output):
    home = Path(os.path.abspath(home))
    output = Path(os.path.abspath(output))
    check_xdg(home)
    if output == home or home in output.parents:
        raise PreparationError("output must be outside the input home")
    originals = {}
    staged = {}

    def inspect(relative):
        result = read_input(home, relative)
        originals[relative] = None if result is None else {
            "sha256": hashlib.sha256(result[0]).hexdigest(), "mode": result[1]
        }
        return result

    for relative in INTEGRATIONS:
        source = inspect(relative)
        if source is None:
            raise PreparationError(f"required integration is missing: {relative}")
        staged[relative] = (transform(relative, source[0], home), source[1])

    pairs = [
        (f".config/harmony-panel/{name}", f".config/harmony/{name}")
        for name in CONFIG_FILES
    ] + [
        (".local/state/harmony-panel/capture.ini", ".local/state/harmony/capture.ini")
    ]
    for legacy, destination in pairs:
        old = inspect(legacy)
        existing = inspect(destination)
        if old is not None and existing is not None and old[0] != existing[0]:
            raise PreparationError(f"different existing destination: {destination}")
        # Existing identical content keeps the destination's own mode.
        selected = existing if existing is not None else old
        if selected is not None:
            staged[destination] = selected

    manifest = {
        "version": 1,
        "home": str(home),
        "originals": originals,
        "staged": {
            name: {"sha256": hashlib.sha256(data).hexdigest(), "mode": mode}
            for name, (data, mode) in staged.items()
        },
    }
    # Resolve nothing: a linked output ancestor must fail rather than redirect writes.
    # Output must be new; all input validation happens before it is created.
    try:
        with open_directory(output.parent) as parent:
            os.mkdir(output.name, mode=0o700, dir_fd=parent)
    except OSError as error:
        raise PreparationError("output must be new with an existing, unlinked parent") from error
    for relative, (data, mode) in staged.items():
        target = output / "home" / relative
        target.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        with target.open("xb") as destination:
            destination.write(data)
        target.chmod(mode)
    with (output / "manifest.json").open("x", encoding="utf-8") as destination:
        json.dump(manifest, destination, indent=2, sort_keys=True)
        destination.write("\n")
    (output / "manifest.json").chmod(0o600)
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--home", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    try:
        manifest = prepare(args.home, args.output)
    except (PreparationError, OSError) as error:
        if isinstance(error, PreparationError):
            print(f"prepare: {error}", file=sys.stderr)
        else:
            print("prepare: staging I/O failed; discard the incomplete output", file=sys.stderr)
        return 1
    print(f"Prepared {len(manifest['staged'])} files; no live files changed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
