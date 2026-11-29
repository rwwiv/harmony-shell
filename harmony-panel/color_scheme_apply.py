#!/usr/bin/env python3
"""Apply a light or dark desktop scheme to platform-level settings.

Run by the panel whenever org.gnome.desktop.interface color-scheme changes, so
every source of a change (Controls, gsettings, a settings app) reaches the
same settings. color-scheme itself is the input and is never written here.

    color_scheme_apply.py light|dark

Steps are independent: each failure is reported on stderr and the exit
status is nonzero if any step failed.
"""

import os
import subprocess
import sys
import tempfile
from pathlib import Path

TIMEOUT = 5
INTERFACE = "org.gnome.desktop.interface"
GTK_THEMES = {"light": "Adwaita", "dark": "Adwaita-dark"}
ICON_DIRS = (
    Path.home() / ".local/share/icons",
    Path.home() / ".icons",
    Path("/usr/local/share/icons"),
    Path("/usr/share/icons"),
)
THEME_ICONS = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "harmony/current/theme/icons.theme"
GTK_SETTINGS = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "gtk-3.0/settings.ini"


def run(argv):
    """Run argv; return its stdout, raising RuntimeError on failure."""
    try:
        done = subprocess.run(argv, capture_output=True, text=True, timeout=TIMEOUT)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise RuntimeError(f"{argv[0]}: {error}") from error
    if done.returncode != 0:
        raise RuntimeError(f"{' '.join(argv)}: exit {done.returncode}: {done.stderr.strip()}")
    return done.stdout.strip()


def icon_theme_exists(name):
    return any((directory / name / "index.theme").is_file() for directory in ICON_DIRS)


def icon_theme_for(scheme, base):
    """The theme's -dark variant on dark when it is installed, else the base."""
    base = base.removesuffix("-dark")
    if scheme == "dark" and icon_theme_exists(base + "-dark"):
        return base + "-dark"
    return base


def current_icon_base():
    try:
        name = THEME_ICONS.read_text(encoding="utf-8").strip()
        if name:
            return name
    except OSError:
        pass
    return run(["gsettings", "get", INTERFACE, "icon-theme"]).strip("'")


def apply_gtk_theme(scheme):
    run(["gsettings", "set", INTERFACE, "gtk-theme", GTK_THEMES[scheme]])


def gtk_dark_settings(text, dark):
    """Update only GTK's dark preference, preserving comments and other keys."""
    setting = f"gtk-application-prefer-dark-theme={'true' if dark else 'false'}\n"
    lines = text.splitlines(keepends=True)
    start = next((index + 1 for index, line in enumerate(lines) if line.strip() == "[Settings]"), None)
    if start is None:
        return text + ("\n" if text and not text.endswith("\n") else "") + "[Settings]\n" + setting
    end = next((index for index in range(start, len(lines)) if lines[index].lstrip().startswith("[")), len(lines))
    for index in range(start, end):
        if lines[index].split("=", 1)[0].strip() == "gtk-application-prefer-dark-theme":
            lines[index] = setting
            return "".join(lines)
    if not lines[start - 1].endswith("\n"):
        lines[start - 1] += "\n"
    lines.insert(start, setting)
    return "".join(lines)


def apply_gtk_dark_preference(scheme):
    try:
        text = GTK_SETTINGS.read_text(encoding="utf-8")
    except FileNotFoundError:
        text = ""
    updated = gtk_dark_settings(text, scheme == "dark")
    if updated == text:
        return
    GTK_SETTINGS.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(dir=GTK_SETTINGS.parent, prefix=GTK_SETTINGS.name + ".")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(updated)
        os.replace(temporary, GTK_SETTINGS)
    finally:
        Path(temporary).unlink(missing_ok=True)


def apply_icon_theme(scheme):
    run(["gsettings", "set", INTERFACE, "icon-theme", icon_theme_for(scheme, current_icon_base())])


def apply_hyprland(scheme):
    # ~/.config/hypr/scheme.lua reads color-scheme at load. A reload rather than
    # `hyprctl eval HarmonyScheme(...)`: toggling a window rule does not
    # re-apply rules to open windows, and a reload re-evaluates them all.
    reply = run(["hyprctl", "reload"])
    if reply != "ok":
        raise RuntimeError(f"hyprctl reload: {reply}")


STEPS = (("gtk-dark-preference", apply_gtk_dark_preference), ("gtk-theme", apply_gtk_theme),
         ("icon-theme", apply_icon_theme), ("hyprland", apply_hyprland))


def main(argv):
    if len(argv) != 2 or argv[1] not in GTK_THEMES:
        print("usage: color_scheme_apply.py light|dark", file=sys.stderr)
        return 2
    scheme = argv[1]
    failed = False
    for name, step in STEPS:
        try:
            step(scheme)
        except (RuntimeError, OSError, UnicodeError) as error:
            failed = True
            print(f"color_scheme_apply {scheme} {name}: {error}", file=sys.stderr)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
