"""Exercise the shared observer with a fake recorder, without mapping windows."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


class RecordingNativeTests(unittest.TestCase):
    def test_active_failed_read_and_stopped_preserve_truthful_indicator(self):
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(
            prefix="qs-recording-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            helper = root / "capture-screenrecording"
            helper.write_text("#!/bin/sh\nexit 1\n")
            helper.chmod(0o700)
            for name in ["RecordingState.qml", "CommandRunner.qml"]:
                (root / name).symlink_to(panel / name)
            (root / "recording_status.py").write_text("""
import json
from pathlib import Path
counter = Path(__file__).with_name("runtime") / "counter"
step = int(counter.read_text()) if counter.exists() else 0
counter.write_text(str(step + 1))
states = [{"active": True, "error": ""}, {"active": None, "error": "fake read failure"}, {"active": False, "error": ""}]
print(json.dumps(states[min(step, 2)]))
""")
            (root / "shell.qml").write_text("""
import QtQuick
import Quickshell
import "." as Panel
Scope {
    id: root
    property bool sawActive: false
    property bool sawUnknown: false
    property bool sawStopError: false
    Timer {
        interval: 5000
        running: true
        onTriggered: {
            console.log("RECORDING_SEQUENCE_FAILED", recording.active, recording.errorText, root.sawActive, root.sawUnknown);
            Qt.quit();
        }
    }
    Panel.RecordingState { id: recording }
    Timer {
        interval: 25
        running: true
        repeat: true
        onTriggered: {
            if (recording.active === true && recording.indicatorVisible && !root.sawActive) {
                root.sawActive = true;
                recording.stop();
            }
            if (recording.active === true && recording.errorText === "Could not complete stop recording.")
                root.sawStopError = true;
            if (root.sawActive && recording.active === null && recording.indicatorVisible && recording.errorText === "Recording status unavailable.")
                root.sawUnknown = true;
            if (root.sawStopError && root.sawUnknown && recording.active === false && !recording.indicatorVisible && recording.errorText === "Could not complete stop recording.") {
                console.log("RECORDING_SEQUENCE_PASSED");
                Qt.quit();
            }
        }
    }
}
""")
            result = subprocess.run(
                ["timeout", "--kill-after=1s", "7s", "quickshell", "--path", str(root)],
                env=os.environ
                | {
                    "QT_QPA_PLATFORM": "offscreen",
                    "QT_QUICK_BACKEND": "software",
                    "XDG_RUNTIME_DIR": str(runtime),
                    "XDG_CACHE_HOME": str(root / "cache"),
                    "XDG_STATE_HOME": str(root / "state"),
                    "PATH": str(root) + os.pathsep + os.environ["PATH"],
                },
                capture_output=True,
                text=True,
                timeout=10,
                check=False,
            )
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("RECORDING_SEQUENCE_PASSED", output)
            self.assertIn("fake read failure", output)
            self.assertIn("action failed: stop recording 1", output)
            self.assertNotIn("produced no status", output)


if __name__ == "__main__":
    unittest.main()
