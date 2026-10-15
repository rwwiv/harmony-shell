"""Headless lock-controller fixtures with fake holders, never real idle actions."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest

PANEL = Path(__file__).resolve().parents[1]


class IdleInhibitionTests(unittest.TestCase):
    def fixture(self, helper, body):
        with tempfile.TemporaryDirectory(prefix="idle-lock-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            (root / "IdleInhibition.qml").symlink_to(PANEL / "IdleInhibition.qml")
            (root / "holder.py").write_text(helper)
            (root / "shell.qml").write_text("""import QtQuick
import Quickshell
Scope {
    property int step: 0
    property int ticks: 0
    property double disabledAt: 0
    IdleInhibition {
        id: state
        helperFile: "holder.py"
        startupTimeoutMs: 1000
        retryIntervalMs: 100
    }
    Timer {
        interval: 20; running: true; repeat: true
        onTriggered: {
            if (++ticks > 200) throw new Error("Fixture timed out");
""" + body + """
        }
    }
}
""")
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "XDG_RUNTIME_DIR": str(runtime),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
            }
            result = subprocess.run(["quickshell", "--path", str(root)], env=env,
                                    capture_output=True, text=True, timeout=8, check=False)
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("FIXTURE_OK", output)
            self.assertNotIn("Error:", output)
            return {p.name: p.read_text() for p in root.glob("*.record")}

    def test_disabled_does_not_start_holder(self):
        records = self.fixture("""from pathlib import Path
Path(__file__).with_suffix('.record').write_text('unexpected')
""", """
            if (state.active || state.errorText) throw new Error("Disabled state not clean");
            if (ticks > 10) { console.log("FIXTURE_OK"); Qt.quit(); }
""")
        self.assertEqual(records, {})

    def test_enabled_confirms_then_disabled_releases_holder(self):
        records = self.fixture("""import json, signal, sys
from pathlib import Path
def stop(*args):
    Path(__file__).with_suffix('.record').write_text('released')
    sys.exit(0)
signal.signal(signal.SIGTERM, stop)
print(json.dumps(dict(version=1, active=True)), flush=True)
sys.stdin.read()
stop()
""", """
            if (step === 0) { state.enabled = true; step = 1; }
            else if (step === 1 && state.active) {
                if (state.errorText) throw new Error("Successful lock has error");
                state.enabled = false; step = 2; ticks = 0;
            } else if (step === 2 && ticks > 10) {
                if (state.active || state.errorText) throw new Error("Disable retained lock or error");
                console.log("FIXTURE_OK"); Qt.quit();
            }
""")
        self.assertEqual(records, {"holder.record": "released"})

    def test_failed_holder_retries_and_confirms_without_mapping_window(self):
        records = self.fixture("""import json, sys
from pathlib import Path
path = Path(__file__).with_suffix('.record')
count = int(path.read_text()) + 1 if path.exists() else 1
path.write_text(str(count))
if count == 1:
    sys.exit(1)
print(json.dumps(dict(version=1, active=True)), flush=True)
sys.stdin.read()
""", """
            if (step === 0) { state.enabled = true; step = 1; }
            else if (step === 1 && state.errorText) {
                if (state.active) throw new Error("Failure reported active lock");
                step = 2;
            } else if (step === 2 && state.active) {
                if (state.errorText) throw new Error("Recovery retained failure");
                console.log("FIXTURE_OK"); Qt.quit();
            }
""")
        self.assertEqual(records, {"holder.record": "2"})

    def test_silent_holder_times_out_and_disable_cancels_retry(self):
        records = self.fixture("""import sys
from pathlib import Path
path = Path(__file__).with_suffix('.record')
path.write_text(path.read_text() + 'start' if path.exists() else 'start')
sys.stdin.read()
""", """
            if (step === 0) { state.enabled = true; step = 1; }
            else if (step === 1 && state.errorText) {
                if (state.active) throw new Error("Unconfirmed holder is active");
                state.enabled = false; step = 2; ticks = 0;
            } else if (step === 2 && ticks > 20) {
                if (state.active || state.errorText) throw new Error("Disable retained error");
                console.log("FIXTURE_OK"); Qt.quit();
            }
""")
        self.assertEqual(records, {"holder.record": "start"})

    def test_malformed_confirmation_is_not_active(self):
        self.fixture("""import sys
print('{"version":1,"active":false}', flush=True)
sys.stdin.read()
""", """
            if (step === 0) { state.enabled = true; step = 1; }
            else if (step === 1 && state.errorText) {
                if (state.active) throw new Error("Malformed reply confirmed lock");
                state.enabled = false;
                console.log("FIXTURE_OK"); Qt.quit();
            }
""")

    def test_rapid_disable_reenable_ignores_retiring_holder_acknowledgement(self):
        records = self.fixture("""import json, signal, sys, time
from pathlib import Path
path = Path(__file__).with_suffix('.record')
count = int(path.read_text()) + 1 if path.exists() else 1
path.write_text(str(count))
def emit():
    print(json.dumps(dict(version=1, active=True)), flush=True)
def stop(*args):
    time.sleep(.2)
    emit()  # A buffered acknowledgement from the retiring generation.
    time.sleep(.4)
    sys.exit(0)
signal.signal(signal.SIGTERM, stop)
emit()
sys.stdin.read()
""", """
            if (step === 0) { state.enabled = true; step = 1; }
            else if (step === 1 && state.active) {
                state.enabled = false;
                state.enabled = true;
                disabledAt = Date.now();
                step = 2;
            } else if (step === 2 && state.active) {
                if (Date.now() - disabledAt < 500)
                    throw new Error("Retiring holder confirmed a new lock");
                console.log("FIXTURE_OK"); Qt.quit();
            }
""")
        self.assertEqual(records, {"holder.record": "2"})


if __name__ == "__main__":
    unittest.main()
