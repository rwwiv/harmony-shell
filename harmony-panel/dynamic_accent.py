#!/usr/bin/env python3
"""Derive Harmony's dynamic accent from a wallpaper with matugen.

    dynamic_accent.py [IMAGE] [--out PATH]

Without IMAGE, the wallpaper awww is currently displaying (first output).

One matugen run (tonal-spot, preferring saturated source colors) yields the
primary palette for numeric tone overrides, plus the named tone sets:

    material  matugen's primary / on_primary (tone 80 dark, 40 light)
    zenbones  the primary palette at Zenbones' lightness (tone 70 dark,
              40 light), so it sits where the Zenbones accents sit

The result replaces OUT atomically; readers never see a partial file.
"""

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

TIMEOUT = 20
SCHEME = "scheme-tonal-spot"
DEFAULT_OUT = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "harmony/dynamic-accent.json"
# Zenbones light's background: text on the light zenbones accent.
LIGHT_FOREGROUND = "#F0EDEC"


def current_wallpaper():
    """The image awww displays on its first output, e.g. from
    ': eDP-1: 1536x960, scale: 2, currently displaying: image: /path.jpg'."""
    try:
        done = subprocess.run(["awww", "query"], capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise RuntimeError(f"awww query: {error}") from error
    if done.returncode != 0:
        raise RuntimeError(f"awww query exit {done.returncode}: {done.stderr.strip()}")
    for line in done.stdout.splitlines():
        marker = "currently displaying: image: "
        if marker in line:
            return Path(line.split(marker, 1)[1].strip())
    raise RuntimeError("awww query: no output is displaying an image")


def run_matugen(image):
    argv = ["matugen", "image", str(image), "--dry-run", "--json", "hex", "--quiet", "--prefer", "saturation", "--type", SCHEME]
    try:
        done = subprocess.run(argv, capture_output=True, text=True, timeout=TIMEOUT)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise RuntimeError(f"matugen: {error}") from error
    if done.returncode != 0:
        raise RuntimeError(f"matugen exit {done.returncode}: {done.stderr.strip()[-400:]}")
    try:
        return json.loads(done.stdout)
    except json.JSONDecodeError as error:
        raise RuntimeError(f"matugen output is not JSON: {error}") from error


def tone_sets(data):
    """Both tone sets for both schemes, from one matugen result."""
    try:
        colors = data["colors"]
        palette = data["palettes"]["primary"]

        def pick(role, mode):
            return colors[role][mode]["color"]

        return {
            "material": {
                "dark": {"color": pick("primary", "dark"), "foreground": pick("on_primary", "dark")},
                "light": {"color": pick("primary", "light"), "foreground": pick("on_primary", "light")},
            },
            "zenbones": {
                "dark": {"color": palette["70"]["color"], "foreground": palette["10"]["color"]},
                "light": {"color": palette["40"]["color"], "foreground": LIGHT_FOREGROUND},
            },
            # Tone is perceptual lightness. At tone 50 and up black
            # contrasts better than white; below 50 use white.
            "primary": {
                tone: {"color": entry["color"], "foreground": palette["0" if int(tone) >= 50 else "100"]["color"]}
                for tone, entry in palette.items()
            },
        }
    except (KeyError, TypeError, ValueError) as error:
        raise RuntimeError(f"matugen output lacks {error}") from error


def write_atomic(path, payload):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=path.name + ".")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(payload, handle)
            handle.write("\n")
        os.replace(tmp, path)
    except BaseException:
        Path(tmp).unlink(missing_ok=True)
        raise


def main(argv):
    parser = argparse.ArgumentParser(description="Derive Harmony's dynamic accent from a wallpaper.")
    parser.add_argument("image", type=Path, nargs="?")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    args = parser.parse_args(argv[1:])
    try:
        image = (args.image or current_wallpaper()).resolve()
    except RuntimeError as error:
        print(f"dynamic_accent: {error}", file=sys.stderr)
        return 1
    if not image.is_file():
        print(f"dynamic_accent: no such image: {image}", file=sys.stderr)
        return 1
    try:
        payload = {"image": str(image), **tone_sets(run_matugen(image))}
        write_atomic(args.out, payload)
    except (RuntimeError, OSError) as error:
        print(f"dynamic_accent {image}: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
