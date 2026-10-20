"""Exercise the actual router with private executable stubs, never desktop actions."""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PANEL = Path(__file__).resolve().parents[1]
STUB = """#!/usr/bin/python3
import json, os, sys, time
from pathlib import Path
name = Path(sys.argv[0]).name
args = sys.argv[1:]
with open(os.environ["CALLS"], "a") as log:
    log.write(json.dumps([name, *args]) + "\\n")
if name == "quickshell":
    method = args[args.index("osd") + 1]
    if method == "ready":
        print("false" if os.environ.get("UNREADY") else "true")
    elif os.environ.get("HANG"):
        time.sleep(10)
    elif method == "audio" and not os.environ.get("REJECT"):
        print(json.dumps({"ticket": 7, "node": 42}))
    elif method == "confirm" and not os.environ.get("REJECT"):
        print("shown")
    else:
        print("false" if os.environ.get("REJECT") else "true")
elif name == "wpctl":
    print("invalid" if os.environ.get("READ_FAIL") else "Volume: 0.55 [MUTED]")
elif name == "hyprland-monitor-focused":
    print("DP-test")
elif name == "brightnessctl":
    print("backlight,backlight,25,25%,100")
elif name == "playerctl" and os.environ.get("PLAYER_FAIL"):
    sys.exit(1)
"""


class OsdClientTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(
            prefix="osd-client-", dir="/tmp/opencode"
        )
        self.addCleanup(self.directory.cleanup)
        root = Path(self.directory.name)
        self.log = root / "calls"
        bin_dir = root / "bin"
        bin_dir.mkdir()
        for name in (
            "quickshell",
            "swayosd-client",
            "hyprland-monitor-focused",
            "brightnessctl",
            "playerctl",
            "vol-mute-toggle",
            "mic-mute-toggle",
            "wpctl",
        ):
            path = bin_dir / name
            path.write_text(STUB)
            path.chmod(0o755)
        self.env = os.environ | {
            "PATH": str(bin_dir),
            "CALLS": str(self.log),
            "HOME": str(root),
            "XDG_CONFIG_HOME": str(root / "config"),
            "HARMONY_NATIVE_OSD": "1",
            "PYTHONDONTWRITEBYTECODE": "1",
        }
        self.env.pop("WAYLAND_DISPLAY", None)

    def invoke(self, *args, **env):
        self.log.write_text("")
        result = subprocess.run(
            [sys.executable, str(PANEL / "osd_client.py"), *args],
            env=self.env | env,
            capture_output=True,
            text=True,
            timeout=6,
            check=False,
        )
        calls = [json.loads(line) for line in self.log.read_text().splitlines()]
        for call in calls:
            if call[0] == "quickshell":
                self.assertEqual(call[1:4], ["ipc", "--path", str(Path(self.env["HOME"]) / ".config/quickshell/panel.qml")])
        return result, calls

    def test_default_off_and_unavailable_preflight_preserve_legacy(self):
        self.env.pop("HARMONY_NATIVE_OSD")
        result, calls = self.invoke("--output-volume", "raise")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            calls,
            [
                ["hyprland-monitor-focused"],
                ["swayosd-client", "--monitor", "DP-test", "--output-volume", "raise"],
            ],
        )
        result, calls = self.invoke(
            "--output-volume", "raise", HARMONY_NATIVE_OSD="1", UNREADY="1"
        )
        self.assertEqual(result.returncode, 0)
        self.assertEqual(calls[-1][0], "swayosd-client")

    def test_xdg_native_marker_does_not_change_home_ipc_selector(self):
        self.env.pop("HARMONY_NATIVE_OSD")
        marker = Path(self.env["XDG_CONFIG_HOME"]) / "harmony-panel/native-osd"
        marker.parent.mkdir(parents=True)
        marker.touch()
        result, calls = self.invoke("--output-volume", "raise")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[0][-1], "ready")
        self.assertNotIn("swayosd-client", [call[0] for call in calls])

    def test_native_delta_precise_zero_and_mute_helpers(self):
        for action, expected in (
            ("raise", "5"),
            ("lower", "-5"),
            ("+1", "1"),
            ("-1", "-1"),
            ("+0", "0"),
        ):
            with self.subTest(action=action):
                result, calls = self.invoke("--output-volume", action)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(calls[1][-4:], ["audio", "output", expected, ""])
                self.assertEqual(calls[2], ["wpctl", "get-volume", "42"])
                self.assertEqual(calls[3][-4:], ["confirm", "7", "0.55", "true"])
        for direction, helper in (
            ("output", "vol-mute-toggle"),
            ("input", "mic-mute-toggle"),
        ):
            result, calls = self.invoke(f"--{direction}-volume", "mute-toggle")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(calls[-1], [helper])

    def test_zero_brightness_and_allowlisted_icon(self):
        result, calls = self.invoke(
            "--custom-icon",
            "keyboard-brightness-symbolic",
            "--custom-progress",
            "0.01",
            "--custom-progress-text",
            "0%",
            "--monitor",
            "B",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[-1][-5:], ["present", "keyboard", "0.0", "", "B"])
        result, calls = self.invoke(
            "--custom-icon", "$(touch /bad)", "--custom-message", "arbitrary; text"
        )
        self.assertEqual(result.returncode, 0)
        self.assertEqual(
            calls[-1][-5:], ["present", "info", "-1.0", "arbitrary; text", ""]
        )

    def test_no_fallback_after_dispatched_timeout_or_rejection(self):
        for mode in ("HANG", "REJECT"):
            result, calls = self.invoke("--output-volume", "+5", **{mode: "1"})
            self.assertEqual(result.returncode, 1)
            self.assertEqual(len(calls), 2)
            self.assertTrue(all(call[0] == "quickshell" for call in calls))
            self.assertIn("harmony-osd:", result.stderr)

    def test_feedback_failure_does_not_fail_completed_brightness(self):
        result, calls = self.invoke("--brightness", "-5", REJECT="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(sum(call[0] == "brightnessctl" for call in calls), 1)
        self.assertEqual(calls[-1][-5:], ["present", "brightness", "0.25", "", ""])
        self.assertNotIn("swayosd-client", [call[0] for call in calls])

    def test_player_transport_is_independent_and_failure_is_logged(self):
        result, calls = self.invoke("--playerctl", "previous")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[-1], ["playerctl", "previous"])
        result, calls = self.invoke("--playerctl", "next", PLAYER_FAIL="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("playerctl failed", result.stderr)
        self.assertEqual(len(calls), 1)

    def test_passive_host_has_no_input_or_popup_ownership(self):
        surface = (PANEL / "OsdSurface.qml").read_text()
        for required in (
            "mask: Region",
            "focusable: false",
            "WlrKeyboardFocus.None",
            "WlrLayer.Overlay",
            "ExclusionMode.Ignore",
            "exclusiveZone: 0",
        ):
            self.assertIn(required, surface)
        for forbidden in (
            "FocusGrab",
            "PopupCoordinator",
            "MouseArea",
            "exclusiveZone: 36",
        ):
            self.assertNotIn(forbidden, surface)


if __name__ == "__main__":
    unittest.main()
