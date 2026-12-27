"""Compositor-specific operations for resident helpers."""

import json


def resume_command(compositor):
    if compositor != "hyprland":
        return None
    return ["hyprctl", "dispatch", "hl.dsp.dpms({ action = 'enable' })"]


def display_model(compositor, output, run):
    """Resolve the current model of a named output for DDC discovery."""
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
    model = matches[0].get("model", "")
    if not isinstance(model, str):
        raise ValueError("invalid display model")
    return model
