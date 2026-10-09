import importlib.util
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock

panel = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location(
    "recording_status", panel / "recording_status.py"
)
recording = importlib.util.module_from_spec(spec)
spec.loader.exec_module(recording)


class RecordingTests(unittest.TestCase):
    def test_liveness_not_output_marker_controls_status(self):
        for code, active in [(0, True), (1, False)]:
            runner = Mock(return_value=subprocess.CompletedProcess([], code, "", ""))
            self.assertEqual(recording.collect(runner), {"active": active, "error": ""})
            self.assertEqual(runner.call_args.kwargs["timeout"], 2)

    def test_read_errors_never_report_stopped(self):
        for error in [
            FileNotFoundError("pgrep"),
            subprocess.TimeoutExpired("pgrep", 2),
        ]:
            value = recording.collect(Mock(side_effect=error))
            self.assertIsNone(value["active"])
            self.assertTrue(value["error"])
        value = recording.collect(
            Mock(return_value=subprocess.CompletedProcess([], 2, "", "denied"))
        )
        self.assertIsNone(value["active"])
        self.assertIn("denied", value["error"])

    def test_explicit_stop_after_recorder_exit_never_starts_picker(self):
        # Run the real dispatch with an isolated PATH: no live backend can run.
        with tempfile.TemporaryDirectory(
            prefix="recording-test-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            (root / "Videos").mkdir()
            (root / "pgrep").write_text("#!/bin/bash\nexit 1\n")
            (root / "pgrep").chmod(0o700)
            result = subprocess.run(
                [
                    "/bin/bash",
                    str(Path.home() / ".local/bin/capture-screenrecording"),
                    "--stop-recording",
                ],
                env={
                    "HOME": str(root),
                    "PATH": str(root),
                    "OMARCHY_SCREENRECORD_DIR": str(root / "Videos"),
                },
                capture_output=True,
                text=True,
                timeout=5,
                check=False,
            )
            self.assertEqual(result.returncode, 1)
            self.assertEqual(result.stderr, "")

    def test_idle_toggle_tolerates_absent_waybar_but_propagates_errors(self):
        with tempfile.TemporaryDirectory(
            prefix="idle-helper-test-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            for name, body in {
                "systemctl": 'exit "${SYSTEMCTL_STATUS:-0}"',
                "notify-send": "exit 0",
                "pkill": 'exit "${PKILL_STATUS:-0}"',
            }.items():
                path = root / name
                path.write_text("#!/bin/bash\n" + body + "\n")
                path.chmod(0o700)
            for pkill_status, systemctl_status, expected in [
                (1, 0, 0),
                (2, 0, 2),
                (0, 3, 3),
            ]:
                result = subprocess.run(
                    ["/bin/bash", str(Path.home() / ".local/bin/idle-toggle")],
                    env={
                        "PATH": str(root),
                        "PKILL_STATUS": str(pkill_status),
                        "SYSTEMCTL_STATUS": str(systemctl_status),
                    },
                    capture_output=True,
                    text=True,
                    timeout=5,
                    check=False,
                )
                self.assertEqual(result.returncode, expected)


if __name__ == "__main__":
    unittest.main()
