"""Compositor-specific operations for resident helpers."""

import json


def resume_command(compositor):
    if compositor != "hyprland":
        return None
    return ["hyprctl", "dispatch", "hl.dsp.dpms({ action = 'enable' })"]


def display_serial(compositor, output, run):
    """Resolve the current serial of a named output for DDC discovery."""
    if compositor == "default":
        # The caller has a live Wayland output but no DDC discovery provider.
        return ""
    if compositor != "hyprland":
        raise ValueError("unsupported compositor")
    monitors = json.loads(run(["hyprctl", "monitors", "-j"], timeout=2))
    if not isinstance(monitors, list) or any(not isinstance(item, dict) for item in monitors):
        raise ValueError("invalid display inventory")
    matches = [item for item in monitors if item.get("name") == output]
    if len(matches) != 1:
        raise ValueError("admitted monitor disappeared")
    serial = matches[0].get("serial", "")
    if not isinstance(serial, str):
        raise ValueError("invalid display serial")
    return serial.strip()


def lock_state(compositor, kind, run):
    """Read Caps or Num Lock from the compositor's main keyboard."""
    if compositor != "hyprland":
        raise ValueError("lock state unsupported on this compositor")
    keyboards = json.loads(run(["hyprctl", "devices", "-j"]))["keyboards"]
    main = [keyboard for keyboard in keyboards if keyboard.get("main") is True]
    state = kind + "Lock"
    if len(main) != 1 or type(main[0].get(state)) is not bool:
        raise ValueError("main keyboard lock state unavailable")
    return main[0][state]
