"""Actual shell entrypoint with an allowlisted private PATH, no desktop actions."""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PANEL = Path(__file__).resolve().parents[1]
BIN = Path.home() / ".local/bin"
STUB = """#!/usr/bin/python3
import json, os, sys, time
from pathlib import Path
name = Path(sys.argv[0]).name
args = sys.argv[1:]
with open(os.environ['CALLS'], 'a') as log:
    log.write(json.dumps([name, *args]) + '\\n')
if name == 'quickshell':
    method = args[args.index('osd') + 1]
    if method == 'admitV1':
        mode = os.environ.get('MODE', 'accepted')
        if mode == 'hang': time.sleep(10)
        if mode == 'lost': sys.exit(1)
        if mode == 'absent':
            print('No running instances for "' + os.environ['HOME'] + '/.config/quickshell/panel.qml"')
            sys.exit(255)
        if mode == 'oldabsent':
            print('No running instances for "' + os.environ['HOME'] + '/.config/quickshell/harmony-panel/shell.qml"')
            sys.exit(255)
        if mode == 'uncertain255': sys.exit(255)
        print(mode)
    elif method == 'ready': print('true')
    elif method == 'audio': print('{"ticket":7,"node":42}')
    elif method == 'confirm': print('shown')
    elif method == 'present' and os.environ.get('PRESENT_FAIL'): sys.exit(1)
    else: print('true')
elif name == 'wpctl' and args[0] == 'get-volume': print('Volume: 0.55')
elif name == 'pactl': print('Mute: yes')
elif name == 'brightnessctl' and '--machine-readable' in args: print('backlight,backlight,25,25%,100')
elif name == 'hyprland-monitor-focused': print('fixture')
elif name == 'playerctl':
    if args[0] == 'metadata':
        sequence = json.loads(os.environ.get('MEDIA', '[null]'))
        counter = Path(os.environ['CALLS'] + '.metadata')
        index = int(counter.read_text()) if counter.exists() else 0
        counter.write_text(str(index + 1))
        reading = sequence[min(index, len(sequence) - 1)]
        if reading is None: sys.exit(1)
        print(reading)
    elif os.environ.get('PLAYER_FAIL'): sys.exit(1)
"""


class OsdFastTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="osd-fast-", dir="/tmp/opencode")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        bin_dir = self.root / "bin"
        bin_dir.mkdir()
        self.calls = self.root / "calls"
        config = self.root / ".config/quickshell"
        config.mkdir(parents=True)
        (config / "harmony-panel").symlink_to(PANEL)
        for name in ("timeout", "mktemp", "rm"):
            (bin_dir / name).symlink_to(shutil.which(name))
        # A mise shim needs the HOME and PATH this fixture replaces, so link the interpreter itself.
        (bin_dir / "python3").symlink_to(sys.executable)
        for name in (
            "quickshell",
            "wpctl",
            "pactl",
            "brightnessctl",
            "playerctl",
            "swayosd-client",
            "hyprland-monitor-focused",
        ):
            path = bin_dir / name
            path.write_text(STUB)
            path.chmod(0o755)
        for name in ("harmony-swayosd-client", "mic-mute-toggle", "vol-mute-toggle"):
            (bin_dir / name).symlink_to(BIN / name)
        self.env = os.environ | {
            "HOME": str(self.root),
            "XDG_CONFIG_HOME": str(self.root / ".config"),
            "PATH": str(bin_dir),
            "XDG_RUNTIME_DIR": str(self.root),
            "CALLS": str(self.calls),
            "HARMONY_NATIVE_OSD": "1",
            "PYTHONDONTWRITEBYTECODE": "1",
        }
        self.env.pop("WAYLAND_DISPLAY", None)
        self.env.pop("HARMONY_OSD_FAST_PATH", None)

    def invoke(self, *args, **env):
        self.calls.write_text("")
        Path(str(self.calls) + ".metadata").unlink(missing_ok=True)
        result = subprocess.run(
            [str(BIN / "harmony-swayosd-client"), *args],
            env=self.env | env,
            capture_output=True,
            text=True,
            timeout=6,
            check=False,
        )
        calls = [json.loads(line) for line in self.calls.read_text().splitlines()]
        for call in calls:
            if call[0] == "quickshell":
                self.assertEqual(call[1:4], ["ipc", "--path", str(self.root / ".config/quickshell/panel.qml")])
        self.assertEqual(list(self.root.glob("harmony-osd-ipc.*")), [])
        return result, calls

    def test_playerctl_goes_to_the_router_which_presents_once(self):
        media = json.dumps([
            "Playing\x1ffixture\x1ftrack\x1fArtist\x1fTitle",
            "Paused\x1ffixture\x1ftrack\x1fArtist\x1fTitle",
        ])
        result, calls = self.invoke("--playerctl", "play-pause", MEDIA=media)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        metadata = [
            "playerctl", "metadata", "--format",
            "{{status}}\x1f{{playerName}}\x1f{{mpris:trackid}}\x1f{{artist}}\x1f{{title}}",
        ]
        self.assertEqual(calls, [
            metadata,
            ["playerctl", "play-pause"],
            metadata,
            ["quickshell", "ipc", "--path",
             str(self.root / ".config/quickshell/panel.qml"), "call", "--", "osd",
             "present", "media-pause", "-1.0", "Artist - Title", ""],
        ])

    def test_playerctl_outside_the_set_goes_to_swayosd(self):
        result, calls = self.invoke("--playerctl", "shuffle")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls, [
            ["hyprland-monitor-focused"],
            ["swayosd-client", "--monitor", "fixture", "--playerctl", "shuffle"],
        ])

    def test_playerctl_with_native_off_goes_to_swayosd(self):
        for override in ("0", None):
            with self.subTest(override=override):
                if override is None:
                    self.env.pop("HARMONY_NATIVE_OSD", None)
                result, calls = self.invoke(
                    "--playerctl", "play-pause",
                    **({} if override is None else {"HARMONY_NATIVE_OSD": override}),
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(calls, [
                    ["hyprland-monitor-focused"],
                    ["swayosd-client", "--monitor", "fixture", "--playerctl", "play-pause"],
                ])

    def test_playerctl_prev_fallback_preserves_original_argv(self):
        args = ["--monitor", 'literal "quotes"; $(no-command)',
                "--playerctl", "prev", "--unsupported", "literal value"]
        result, calls = self.invoke(*args)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls, [["swayosd-client", *args]])

    def test_playerctl_action_failure_never_presents_or_replays(self):
        media = json.dumps(["Playing\x1ffixture\x1ftrack\x1fArtist\x1fTitle"])
        result, calls = self.invoke(
            "--playerctl", "play-pause", MEDIA=media, PLAYER_FAIL="1",
        )
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("playerctl failed; exit=1", result.stderr)
        self.assertEqual([c[:2] for c in calls], [
            ["playerctl", "metadata"], ["playerctl", "play-pause"],
        ])

    def test_playerctl_feedback_failure_never_replays_the_action(self):
        media = json.dumps([
            "Playing\x1ffixture\x1ftrack\x1fArtist\x1fTitle",
            "Paused\x1ffixture\x1ftrack\x1fArtist\x1fTitle",
        ])
        result, calls = self.invoke(
            "--playerctl", "play-pause", MEDIA=media, PRESENT_FAIL="1",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("feedback failed after hardware action", result.stderr)
        self.assertEqual([c[:2] for c in calls], [
            ["playerctl", "metadata"], ["playerctl", "play-pause"],
            ["playerctl", "metadata"], ["quickshell", "ipc"],
        ])
        self.assertEqual(calls[-1][-5:], [
            "present", "media-pause", "-1.0", "Artist - Title", "",
        ])

    def test_audio_one_ipc_no_python_readiness_or_readback(self):
        for value, delta in (
            ("raise", "5"),
            ("lower", "-5"),
            ("+001", "1"),
            ("-100", "-100"),
            ("+0", "0"),
        ):
            with self.subTest(value=value):
                result, calls = self.invoke("--output-volume", value)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(len(calls), 1)
                self.assertEqual(
                    calls[0][-5:], ["admitV1", "audio-output", delta, "", ""]
                )

    def test_missing_old_method_uses_ticketed_compatibility_once(self):
        result, calls = self.invoke(
            "--output-volume", "raise", MODE="Function not found."
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        methods = [
            call[call.index("osd") + 1] for call in calls if call[0] == "quickshell"
        ]
        self.assertEqual(methods, ["admitV1", "ready", "audio", "confirm"])

    def test_explicit_rejection_is_only_fallback_boundary(self):
        for mode in ("unavailable", "rejected", "absent"):
            result, calls = self.invoke("--output-volume", "raise", MODE=mode)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(sum("audio" in c for c in calls), 1)
        for mode in ("lost", "uncertain255", "oldabsent", "hang", "true", "", "invalid", "busy"):
            result, calls = self.invoke("--output-volume", "raise", MODE=mode)
            self.assertEqual(result.returncode, 1, (mode, result.stderr))
            self.assertEqual(len(calls), 1)

    def test_mute_helpers_toggle_once_then_admit_read_only_feedback(self):
        for direction in ("input", "output"):
            result, calls = self.invoke(f"--{direction}-volume", "mute-toggle")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(sum(c[0:2] == ["wpctl", "set-mute"] for c in calls), 1)
            ipc = [c for c in calls if c[0] == "quickshell"]
            self.assertEqual(len(ipc), 1)
            self.assertEqual(
                ipc[0][-5:], ["admitV1", f"audio-{direction}", "0", "", ""]
            )
            self.assertEqual(sum(c[0] == "pactl" for c in calls), 1)
            self.assertEqual(sum(c[0] == "brightnessctl" for c in calls), 1)

    def test_brightness_write_never_replayed_on_missing_or_uncertain_feedback(self):
        for mode in ("accepted", "Function not found.", "lost"):
            result, calls = self.invoke("--brightness", "-5", MODE=mode)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(sum(c[0] == "brightnessctl" for c in calls), 1)
            self.assertNotIn("swayosd-client", [c[0] for c in calls])
            self.assertIn(
                ["admitV1", "present-brightness", "0.25", "", ""],
                [c[-5:] for c in calls],
            )

    def test_custom_feedback_zero_and_argv_remain_literal(self):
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
        self.assertEqual(
            calls[0][-5:], ["admitV1", "present-keyboard", "0.00", "", "B"]
        )
        text = 'literal "quotes"; $(no-command)'
        result, calls = self.invoke(
            "--custom-message", text, "--custom-icon", "unknown"
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[0][-5:], ["admitV1", "present-info", "-1", text, ""])

    def test_optout_and_argument_bounds(self):
        result, calls = self.invoke(
            "--output-volume", "raise", HARMONY_OSD_FAST_PATH="0"
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("admitV1", str(calls))
        result, calls = self.invoke("--output-volume", "+101")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(calls, [])


if __name__ == "__main__":
    unittest.main()
