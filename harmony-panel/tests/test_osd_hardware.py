"""DDC routing/readback fixtures. No hardware commands are launched."""

import importlib.machinery
import importlib.util
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

SOURCE = Path.home() / ".local/bin/uni-brightness"
loader = importlib.machinery.SourceFileLoader("uni_brightness_fixture", str(SOURCE))
spec = importlib.util.spec_from_loader(loader.name, loader)
brightness = importlib.util.module_from_spec(spec)
loader.exec_module(brightness)


class OsdHardwareTests(unittest.TestCase):
    def test_mute_helpers_toggle_once_then_present_and_stop_on_failure(self):
        stub = """#!/usr/bin/python3
import json, os, sys
from pathlib import Path
name = Path(sys.argv[0]).name
with open(os.environ["CALLS"], "a") as log:
    log.write(json.dumps([name, *sys.argv[1:]]) + "\\n")
if name == "wpctl" and os.environ.get("FAIL_WRITE"):
    sys.exit(1)
if name == "pactl":
    print("Mute: yes")
"""
        with tempfile.TemporaryDirectory(
            prefix="osd-mute-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            for name in (
                "wpctl",
                "pactl",
                "brightnessctl",
                "brightness-keyboard-mute",
                "harmony-swayosd-client",
            ):
                path = root / name
                path.write_text(stub)
                path.chmod(0o755)
            log = root / "calls"
            env = os.environ | {"PATH": str(root) + ":/usr/bin", "CALLS": str(log)}
            env.pop("WAYLAND_DISPLAY", None)
            for helper in ("mic-mute-toggle", "vol-mute-toggle", "audio-input-mute"):
                for failure in (False, True):
                    with self.subTest(helper=helper, failure=failure):
                        log.write_text("")
                        result = subprocess.run(
                            ["bash", str(Path.home() / ".local/bin" / helper)],
                            env=env | ({"FAIL_WRITE": "1"} if failure else {}),
                            capture_output=True,
                            text=True,
                            timeout=5,
                            check=False,
                        )
                        calls = [
                            json.loads(line) for line in log.read_text().splitlines()
                        ]
                        self.assertEqual(
                            result.returncode, 1 if failure else 0, result.stderr
                        )
                        self.assertEqual(calls[0][0:2], ["wpctl", "set-mute"])
                        self.assertEqual(sum(call[0] == "wpctl" for call in calls), 1)
                        if failure:
                            self.assertEqual(len(calls), 1)
                        else:
                            self.assertEqual(calls[-1][0], "harmony-swayosd-client")
                            if helper != "audio-input-mute":
                                self.assertEqual(calls[-1][-1], "+0")

    def test_ddc_displays_actual_readback_including_zero(self):
        for current, delta, actual in ((50, 5, 54), (1, -5, 0), (100, 5, 100)):
            with (
                self.subTest(current=current, actual=actual),
                patch.object(
                    brightness.subprocess,
                    "check_output",
                    side_effect=[
                        f"vcp_current_value: {current}\nvcp_max_value: 100",
                        f"vcp_current_value: {actual}\nvcp_max_value: 100",
                    ],
                ),
                patch.object(
                    brightness.subprocess,
                    "run",
                    return_value=subprocess.CompletedProcess([], 0),
                ) as run,
            ):
                self.assertEqual(
                    brightness.set_external_brightness(delta, "7", "DP-test"), 0
                )
                calls = [call.args[0] for call in run.call_args_list]
                self.assertEqual(
                    calls[-1],
                    [
                        "harmony-swayosd-client",
                        "--custom-icon",
                        "display-brightness-symbolic",
                        "--custom-progress",
                        f"{actual / 100:.2f}",
                        "--monitor",
                        "DP-test",
                    ],
                )
                self.assertEqual(len(calls), 1 if current == 100 else 2)
                self.assertTrue(
                    all(call.kwargs["timeout"] == 5 for call in run.call_args_list)
                )

    def test_failed_write_never_presents_and_failed_feedback_never_replays(self):
        reading = "vcp_current_value: 50\nvcp_max_value: 100"
        with (
            patch.object(brightness.subprocess, "check_output", return_value=reading),
            patch.object(
                brightness.subprocess,
                "run",
                side_effect=subprocess.CalledProcessError(1, "ddcutil-client"),
            ) as run,
        ):
            self.assertEqual(brightness.set_external_brightness(5, "7", "DP-test"), 1)
            self.assertEqual(run.call_count, 1)
        with (
            patch.object(brightness.subprocess, "check_output", return_value=reading),
            patch.object(
                brightness.subprocess,
                "run",
                side_effect=[
                    subprocess.CompletedProcess([], 0),
                    subprocess.TimeoutExpired("harmony-swayosd-client", 5),
                ],
            ) as run,
        ):
            self.assertEqual(brightness.set_external_brightness(5, "7", "DP-test"), 0)
            self.assertEqual(run.call_count, 2)

    def test_invalid_readback_never_mutates_or_displays(self):
        with (
            patch.object(
                brightness.subprocess,
                "check_output",
                return_value="vcp_current_value: 50\nvcp_max_value: 0",
            ),
            patch.object(brightness.subprocess, "run") as run,
        ):
            self.assertEqual(brightness.set_external_brightness(5, "7", "DP-test"), 1)
            run.assert_not_called()


if __name__ == "__main__":
    unittest.main()
