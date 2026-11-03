"""Exercise the actual router with private executable stubs, never desktop actions."""

import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

PANEL = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("osd_client_fixture", PANEL / "osd_client.py")
CLIENT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CLIENT)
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
        rejected = os.environ.get("REJECT") or (
            method == "present" and
            len(args[args.index("osd") + 4].encode("utf-16-le")) // 2 > 160
        )
        print("false" if rejected else "true")
elif name == "wpctl":
    print("invalid" if os.environ.get("READ_FAIL") else "Volume: 0.55 [MUTED]")
elif name == "hyprland-monitor-focused":
    print("DP-test")
elif name == "brightnessctl":
    print("backlight,backlight,25,25%,100")
elif name == "playerctl":
    if args[0] == "metadata":
        sequence = json.loads(os.environ.get("MEDIA", "[null]"))
        counter = Path(os.environ["CALLS"] + ".metadata")
        index = int(counter.read_text()) if counter.exists() else 0
        counter.write_text(str(index + 1))
        reading = sequence[min(index, len(sequence) - 1)]
        if reading is None:
            print("untrusted\\nplayer error\\x1b[31m", file=sys.stderr)
            sys.exit(1)
        if reading == "hang":
            time.sleep(10)
        print(reading)
    elif os.environ.get("PLAYER_FAIL"):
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
        self.log.with_suffix(".metadata").unlink(missing_ok=True)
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

    def reading(self, status="Playing", player="Player", track="track", artist="Artist", title="Title"):
        return "\x1f".join((status, player, track, artist, title))

    def media(self, action, readings, **env):
        return self.invoke("--playerctl", action, MEDIA=json.dumps(readings), **env)

    def assert_media(self, calls, action, kind=None, text="Artist - Title"):
        self.assertEqual([call for call in calls if call[0] == "playerctl" and call[1] != "metadata"], [["playerctl", action]])
        self.assertEqual(calls[0], ["playerctl", "metadata", "--format", "{{status}}\x1f{{playerName}}\x1f{{mpris:trackid}}\x1f{{artist}}\x1f{{title}}"])
        presents = [call for call in calls if call[0] == "quickshell"]
        if kind:
            self.assertEqual(len(presents), 1)
            self.assertIn("--", presents[0])
            self.assertEqual(presents[0][-5:], ["present", kind, "-1.0", text, ""])
            self.assertEqual(presents[0][4:7], ["call", "--", "osd"])
        else:
            self.assertEqual(presents, [])
        self.assertNotIn("swayosd-client", [call[0] for call in calls])

    def test_play_pause_presents_the_confirmed_state(self):
        for before, after, kind in (("Playing", "Paused", "media-pause"), ("Paused", "Playing", "media"), ("Stopped", "Playing", "media")):
            with self.subTest(before=before):
                result, calls = self.media("play-pause", [self.reading(before), self.reading(before), self.reading(after)])
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stderr, "")
                self.assert_media(calls, "play-pause", kind)

    def test_play_on_a_playing_player_presents_without_waiting(self):
        result, calls = self.media("play", [self.reading()])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assert_media(calls, "play", "media")
        self.assertEqual(sum(call[1] == "metadata" for call in calls if call[0] == "playerctl"), 2)

    def test_pause_and_stop_present_their_own_glyph(self):
        for action, status, kind in (("pause", "Paused", "media-pause"), ("stop", "Stopped", "media-stop")):
            with self.subTest(action=action):
                result, calls = self.media(action, [self.reading(), self.reading(status)])
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assert_media(calls, action, kind)

    def test_next_and_previous_present_after_the_track_changes(self):
        for action in ("next", "previous", "prev"):
            for field in ("track", "artist", "title"):
                with self.subTest(action=action, field=field):
                    after = {field: "Changed"}
                    result, calls = self.media(action, [self.reading(), self.reading(**after)])
                    self.assertEqual(result.returncode, 0, result.stderr)
                    canonical = "previous" if action == "prev" else action
                    self.assert_media(calls, canonical, "media-" + canonical, f"{after.get('artist', 'Artist')} - {after.get('title', 'Title')}")

    def test_unsettled_action_shows_nothing_and_is_never_replayed(self):
        for action in ("play-pause", "pause", "stop", "next", "previous"):
            with self.subTest(action=action):
                started = time.monotonic()
                result, calls = self.media(action, [self.reading()])
                self.assertGreaterEqual(time.monotonic() - started, 0.65)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assert_media(calls, action)
                self.assertEqual(result.stderr.splitlines(), ["harmony-osd: media readback: not confirmed before deadline"])

    def test_failing_action_keeps_the_exit_and_the_message(self):
        result, calls = self.invoke("--playerctl", "next", PLAYER_FAIL="1")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stderr, "harmony-osd: playerctl failed; exit=1; \n")
        self.assert_media(calls, "next")
        self.assertEqual(len(calls), 2)

    def test_unreadable_player_still_runs_the_action_once(self):
        for reading in (None, "bad", self.reading(status="Unknown"), self.reading(status=""), "hang"):
            with self.subTest(reading=reading):
                result, calls = self.media("play-pause", [reading])
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assert_media(calls, "play-pause")
                self.assertEqual(len(calls), 2)
                self.assertEqual(result.stderr.splitlines(), ["harmony-osd: media readback: initial reading unavailable"])

    def test_failed_post_action_read_is_sanitized_and_never_replayed(self):
        for after in (None, "bad", self.reading(status="Unknown"), "hang"):
            with self.subTest(after=after):
                result, calls = self.media("pause", [self.reading(), after])
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assert_media(calls, "pause")
                self.assertEqual(len(calls), 3)
                self.assertEqual(result.stderr.splitlines(), ["harmony-osd: media readback: reading unavailable"])

    def test_media_text_rules(self):
        for artist, title, player, text in (("Artist", "", "Player", "Artist"), ("", "Title", "Player", "Title"), ("", "", "Player", "Player"), (" \t ", "\x00\x7f", "Player", "Player"), (" A\n\tB\x1b ", " C\x00\u200b D ", "Player", "A B - C D"), ("", "x" * 200, "Player", "x" * 160), ("", "--<b>Title</b>; $(false)", "Player", "--<b>Title</b>; $(false)")):
            with self.subTest(title=title):
                result, calls = self.media("play", [self.reading(artist=artist, title=title, player=player)])
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assert_media(calls, "play", "media", text)

    def test_media_text_obeys_utf16_boundary_without_splitting_characters(self):
        for title, expected in (
            ("é" * 160, "é" * 160),
            ("é" * 161, "é" * 160),
            ("🎵" * 80, "🎵" * 80),
            ("🎵" * 81, "🎵" * 80),
            ("a" * 158 + "🎵", "a" * 158 + "🎵"),
            ("a" * 159 + "🎵", "a" * 159),
            ("a🎵" * 54, "a🎵" * 53 + "a"),
            ("🎵" * 79 + "ab🎵", "🎵" * 79 + "ab"),
        ):
            with self.subTest(title=title):
                actual = CLIENT.media_text(("Playing", "Player", "track", "", title))
                self.assertEqual(actual, expected)
                self.assertLessEqual(len(actual.encode("utf-16-le")) // 2, 160)

    def test_media_emoji_presentation_fits_receiver_utf16_limit(self):
        for artist, title, expected in (
            ("", "🎵" * 81, "🎵" * 80),
            ("Artist", "🎵" * 80, "Artist - " + "🎵" * 75),
            ("", "a" * 158 + "🎵", "a" * 158 + "🎵"),
        ):
            with self.subTest(artist=artist, title=title):
                result, calls = self.media(
                    "play", [self.reading(artist=artist, title=title)]
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stderr, "")
                self.assert_media(calls, "play", "media", expected)
                self.assertLessEqual(len(calls[-1][-2].encode("utf-16-le")) // 2, 160)

    def test_settle_deadline_bounds_each_read_and_poll_delay(self):
        clock = [0.0]
        reads = []

        def checked(argv, timeout=4):
            if argv[1] == "metadata":
                reads.append(timeout)
                if len(reads) > 1:
                    clock[0] += timeout
                    if timeout < 0.5:
                        raise subprocess.TimeoutExpired(argv, timeout)
                return self.reading()
            self.assertEqual(argv, ["playerctl", "pause"])
            return ""

        def sleep(delay):
            self.assertLessEqual(delay, 0.03)
            clock[0] += delay

        with patch.object(CLIENT, "checked", side_effect=checked) as command, patch.object(CLIENT.time, "monotonic", side_effect=lambda: clock[0]), patch.object(CLIENT.time, "sleep", side_effect=sleep), patch.object(CLIENT, "feedback") as feedback, patch("sys.stderr") as stderr:
            self.assertEqual(CLIENT.native(CLIENT.parse(["--playerctl", "pause"])), 0)
        self.assertEqual(command.call_count, 4)
        self.assertEqual(reads[:2], [0.5, 0.5])
        self.assertAlmostEqual(reads[2], 0.12)
        self.assertAlmostEqual(clock[0], 0.65)
        feedback.assert_not_called()
        self.assertEqual(stderr.write.call_args_list[0].args, ("harmony-osd: media readback: not confirmed before deadline",))

    def test_presentation_failure_does_not_fail_the_key(self):
        result, calls = self.media("play", [self.reading()], REJECT="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "harmony-osd: IPC present rejected\n")
        self.assert_media(calls, "play", "media")

    def test_media_text_preserves_unicode_and_uses_the_confirmed_reading(self):
        title = "--<b>Track</b> \ue000 🎵"
        result, calls = self.media("play", [self.reading(title="Before"), self.reading(artist="", title=title)])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assert_media(calls, "play", "media", title)

    def test_native_off_still_routes_playerctl_to_swayosd(self):
        result, calls = self.invoke("--playerctl", "play-pause", HARMONY_NATIVE_OSD="0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls, [["hyprland-monitor-focused"], ["swayosd-client", "--monitor", "DP-test", "--playerctl", "play-pause"]])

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
