"""Isolated Quickshell fixtures: no real inhibitors or service access."""

import os
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

PANEL = Path(__file__).resolve().parents[1]
if not (PANEL / "IdleState.qml").exists():
    PANEL = Path(__file__).resolve().parent


class IdleNativeTests(unittest.TestCase):
    def fixture(self, directory, helper=None):
        root = Path(directory)
        for name in ("IdleState.qml", "IdleInhibition.qml", "ToggleState.qml", "idle_intent.py"):
            (root / name).symlink_to(PANEL / name)
        (root / "idle_inhibit.py").write_text("""import json, sys
print(json.dumps(dict(version=1, active=True)), flush=True)
sys.stdin.read()
""")
        (root / "toggle_monitor.py").write_text("""import json, pathlib, sys
print(json.dumps(dict(enabled=False,error='',actionError='',busy=False,requestId=0)),flush=True)
for line in sys.stdin:
    (pathlib.Path(__file__).parent / 'unexpected-service-write').write_text(line)
""")
        if helper:
            (root / "fake_intent.py").write_text(helper)
        runtime = root / "runtime"
        runtime.mkdir(mode=0o700)
        return root, os.environ | {
            "QT_QPA_PLATFORM": "offscreen",
            "XDG_RUNTIME_DIR": str(runtime),
            "XDG_CACHE_HOME": str(root / "cache"),
            "XDG_STATE_HOME": str(root / "state"),
            "HYPRLAND_INSTANCE_SIGNATURE": "test-session-a",
        }

    def run_fixture(
        self, root, env, body, crash=False, reload=False, helper="idle_intent.py"
    ):
        shell = root / "shell.qml"
        shell.write_text(
            '''import QtQuick
import Quickshell
Scope {
    IdleState { id: state; intentHelper: "'''
            + helper
            + """"; persistenceTimeoutMs: 500 }
    property int step: 0
    PersistentProperties { id: marker; reloadableId: "test"; property bool restored: false }
    Timer {
        interval: 20; running: true; repeat: true
        onTriggered: {
"""
            + body
            + """
        }
    }
}
"""
        )
        with (root / "log").open("w+") as log:
            process = subprocess.Popen(
                ["quickshell", "--path", str(root)],
                env=env,
                stdout=log,
                stderr=subprocess.STDOUT,
            )
            try:
                end = time.monotonic() + 8
                reloaded = False
                while time.monotonic() < end:
                    log.seek(0)
                    output = log.read()
                    if "FIXTURE_READY" in output:
                        if crash:
                            process.kill()
                            process.wait(timeout=2)
                            break
                        if reload and not reloaded:
                            shell.write_text(shell.read_text() + "\n// reload\n")
                            reloaded = True
                    if process.poll() is not None:
                        self.assertEqual(process.returncode, 0, output)
                        self.assertIn("FIXTURE_OK", output)
                        break
                    time.sleep(0.02)
                else:
                    self.fail("Fixture did not finish: " + output)
                self.assertNotIn("Error:", output)
                self.assertFalse((root / "unexpected-service-write").exists(), output)
            finally:
                if process.poll() is None:
                    process.terminate()
                    try:
                        process.wait(timeout=2)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait(timeout=2)

    def test_crash_restores_intent_but_new_session_starts_off(self):
        with tempfile.TemporaryDirectory(
            prefix="idle-native-", dir="/tmp/opencode"
        ) as directory:
            root, env = self.fixture(directory)
            self.run_fixture(
                root,
                env,
                """
                if (state.pending || state.enabled === null) return;
                if (step === 0) {
                    if (state.enabled !== false) throw new Error("New session must be off");
                    state.setEnabled(true);
                    if (state.actionBusy || state.enabled !== true) throw new Error("Toggle waited for persistence");
                    step = 1; return;
                }
                if (state.enabled !== true) throw new Error("Write did not settle");
                console.log("FIXTURE_READY"); running = false;
            """,
                crash=True,
            )
            self.run_fixture(
                root,
                env,
                """
                if (state.pending || state.enabled === null) return;
                if (state.enabled !== true) throw new Error("Crash lost intent");
                console.log("FIXTURE_OK"); Qt.quit();
            """,
            )
            self.run_fixture(
                root,
                env | {"HYPRLAND_INSTANCE_SIGNATURE": "test-session-b"},
                """
                if (state.pending || state.enabled === null) return;
                if (state.enabled !== false) throw new Error("New session inherited intent");
                console.log("FIXTURE_OK"); Qt.quit();
            """,
            )

    def test_reload_preserves_intent_and_off_is_durable(self):
        with tempfile.TemporaryDirectory(
            prefix="idle-native-", dir="/tmp/opencode"
        ) as directory:
            root, env = self.fixture(directory)
            self.run_fixture(
                root,
                env,
                """
                if (marker.restored && state.enabled !== true && step === 0)
                    throw new Error("Reload dropped active intent");
                if (state.pending || state.enabled === null) return;
                if (!marker.restored) {
                    if (!state.enabled) { state.setEnabled(true); return; }
                    marker.restored = true; console.log("FIXTURE_READY"); running = false; return;
                }
                if (step === 0) { state.setEnabled(false); step = 1; return; }
                if (state.enabled !== false) throw new Error("Off did not settle");
                console.log("FIXTURE_OK"); Qt.quit();
            """,
                reload=True,
            )
            self.run_fixture(
                root,
                env,
                """
                if (state.pending || state.enabled === null) return;
                if (state.enabled !== false) throw new Error("Off was not saved");
                console.log("FIXTURE_OK"); Qt.quit();
            """,
            )

    def test_first_persistence_reload_migrates_existing_enabled_intent(self):
        helper = """import json, sys
print(json.dumps(dict(version=1,ok=True,found=sys.argv[1]=='save',enabled=len(sys.argv)>2 and sys.argv[2]=='true')))
"""
        with tempfile.TemporaryDirectory(
            prefix="idle-native-", dir="/tmp/opencode"
        ) as directory:
            root, env = self.fixture(directory, helper)
            self.run_fixture(
                root,
                env,
                """
                if (marker.restored && state.enabled !== true)
                    throw new Error("Missing file overwrote reload intent");
                if (state.pending || state.enabled === null) return;
                if (!marker.restored) {
                    if (!state.enabled) { state.setEnabled(true); return; }
                    marker.restored = true; console.log("FIXTURE_READY"); running = false; return;
                }
                if (!state.loaded) throw new Error("Migration did not settle");
                console.log("FIXTURE_OK"); Qt.quit();
            """,
                reload=True,
                helper="fake_intent.py",
            )

    def test_failed_save_keeps_live_choice_without_visible_error(self):
        helper = """import json, sys
if sys.argv[1] == 'load':
    print(json.dumps(dict(version=1,ok=True,found=False,enabled=False)))
else:
    print(json.dumps(dict(version=1,ok=False,error='Synthetic write failure')))
    sys.exit(1)
"""
        with tempfile.TemporaryDirectory(
            prefix="idle-native-", dir="/tmp/opencode"
        ) as directory:
            root, env = self.fixture(directory, helper)
            self.run_fixture(
                root,
                env,
                """
                if (state.pending || state.enabled === null) return;
                if (step === 0) { state.setEnabled(true); step = 1; return; }
                if (state.enabled !== true || state.errorText.includes("Synthetic write failure"))
                    throw new Error("Save failure rolled back state or surfaced in UI");
                console.log("FIXTURE_OK"); Qt.quit();
            """,
                helper="fake_intent.py",
            )

    def test_rapid_clicks_are_immediate_and_latest_intent_is_saved_last(self):
        helper = """import json, pathlib, sys, time
enabled = False
if sys.argv[1] == 'save':
    time.sleep(.15)
    enabled = sys.argv[2] == 'true'
    with (pathlib.Path(__file__).parent / 'save-log').open('a') as stream:
        stream.write(sys.argv[2] + '\\n')
print(json.dumps(dict(version=1,ok=True,found=True,enabled=enabled)))
"""
        with tempfile.TemporaryDirectory(
            prefix="idle-native-", dir="/tmp/opencode"
        ) as directory:
            root, env = self.fixture(directory, helper)
            self.run_fixture(
                root,
                env,
                """
                if (state.enabled === null) return;
                if (step === 0) {
                    state.setEnabled(true);
                    if (state.enabled !== true || state.actionBusy) throw new Error("Delayed on");
                    state.setEnabled(false);
                    state.setEnabled(true);
                    state.setEnabled(false);
                    step = 1;
                }
                if (state.enabled !== false || state.actionBusy) throw new Error("Stale write replaced live choice");
                if (state.pending || state.queuedDesired !== null) return;
                console.log("FIXTURE_OK"); Qt.quit();
            """,
                helper="fake_intent.py",
            )
            self.assertEqual(
                (root / "save-log").read_text().splitlines(), ["true", "false"]
            )

    def test_timed_out_save_keeps_live_choice_and_ui_available(self):
        helper = """import json, sys, time
if sys.argv[1] == 'save': time.sleep(30)
print(json.dumps(dict(version=1,ok=True,found=True,enabled=False)))
"""
        with tempfile.TemporaryDirectory(
            prefix="idle-native-", dir="/tmp/opencode"
        ) as directory:
            root, env = self.fixture(directory, helper)
            self.run_fixture(
                root,
                env,
                """
                if (state.enabled === null) return;
                if (step === 0) { state.setEnabled(true); step = 1; return; }
                if (state.enabled !== true || state.actionBusy) throw new Error("Save blocked or rolled back toggle");
                if (state.pending) return;
                if (!state.loaded || state.errorText.includes("timed out")) throw new Error("Save timeout leaked into UI");
                console.log("FIXTURE_OK"); Qt.quit();
            """,
                helper="fake_intent.py",
            )

    def test_lock_acquisition_failure_surfaces_without_rolling_back_intent(self):
        with tempfile.TemporaryDirectory(
            prefix="idle-native-", dir="/tmp/opencode"
        ) as directory:
            root, env = self.fixture(directory)
            (root / "idle_inhibit.py").write_text("raise SystemExit(1)\n")
            self.run_fixture(
                root,
                env,
                """
                if (step === 0 && state.enabled === false && !state.errorText) {
                    state.setEnabled(true); step = 1;
                } else if (step === 1 && state.errorText.includes("idle lock")) {
                    if (state.enabled !== true) throw new Error("Lock failure rolled back intent");
                    state.setEnabled(false); step = 2;
                } else if (step === 2 && state.enabled === false && !state.errorText) {
                    console.log("FIXTURE_OK"); Qt.quit();
                }
            """,
            )

    def test_timed_out_load_reports_error_without_assuming_off(self):
        with tempfile.TemporaryDirectory(
            prefix="idle-native-", dir="/tmp/opencode"
        ) as directory:
            root, env = self.fixture(directory, "import time\ntime.sleep(30)\n")
            self.run_fixture(
                root,
                env,
                """
                if (state.actionBusy || !state.errorText.includes("timed out")) return;
                if (state.enabled !== null) throw new Error("Unknown intent became off");
                console.log("FIXTURE_OK"); Qt.quit();
            """,
                helper="fake_intent.py",
            )


if __name__ == "__main__":
    unittest.main()
