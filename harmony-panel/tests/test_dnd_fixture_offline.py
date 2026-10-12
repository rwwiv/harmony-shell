"""Check native fixture packaging without importing or running its class C suite."""

import ast
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


def fixture_sources():
    source = Path(__file__).with_name("test_dnd_native.py").read_text()
    tree = ast.parse(source)
    method = next(
        node for node in ast.walk(tree)
        if isinstance(node, ast.FunctionDef)
        and node.name == "test_hidden_controller_readback_busy_failure_and_recovery"
    )
    files = {}
    for node in ast.walk(method):
        if not isinstance(node, ast.Call) or not isinstance(node.func, ast.Attribute):
            continue
        target = node.func.value
        if node.func.attr == "write_text" and isinstance(target, ast.BinOp):
            files[ast.literal_eval(target.right)] = ast.literal_eval(node.args[0])
    return files


class DndFixtureOfflineTests(unittest.TestCase):
    def run_intent_helper(self, root, *args):
        helper = root / "idle_intent.py"
        helper.write_text(fixture_sources()["idle_intent.py"])
        return subprocess.run(
            [sys.executable, "-B", str(helper), *args],
            capture_output=True, text=True, timeout=5, check=False,
        )

    def test_packaged_intent_helper_loads_disabled_without_warnings(self):
        with tempfile.TemporaryDirectory(prefix="dnd-offline-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            result = self.run_intent_helper(root, "load")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stderr, "")
            self.assertEqual(json.loads(result.stdout), {
                "version": 1, "ok": True, "found": False, "enabled": False,
            })
            self.assertEqual((root / "idle-intent-requests").read_text(), '["load"]\n')

    def test_packaged_intent_helper_rejects_unexpected_writes(self):
        with tempfile.TemporaryDirectory(prefix="dnd-offline-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            result = self.run_intent_helper(root, "save", "true")
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("Unexpected Keep awake persistence write", result.stderr)
            self.assertEqual(result.stdout, "")
            self.assertEqual((root / "idle-intent-requests").read_text(), '["save", "true"]\n')

    def test_initial_read_waits_for_delivery_not_expected_enabled_value(self):
        shell = fixture_sources()["shell.qml"]
        initial = shell.split("if (step === 0) {", 1)[1].split("} else if (step === 1)", 1)[0]
        guard = "if (!state.received || !idleController.loaded || idleController.pending) return;"
        self.assertIn(guard, initial)
        self.assertLess(initial.index(guard), initial.index('throw new Error("Initial read missing")'))
        self.assertIn('if (state.enabled !== false) throw new Error("Initial read missing");', initial)
        self.assertIn("idleController.enabled !== false", initial)
        self.assertLess(initial.index(guard), initial.index("state.refresh(true)"))

    def test_initial_read_guard_behaves_before_and_after_both_deliveries(self):
        shell = fixture_sources()["shell.qml"]
        initial = shell.split("if (step === 0) {", 1)[1].split("} else if (step === 1)", 1)[0]
        source = '''import QtQuick
import QtTest
TestCase {
    name: "DndFixtureReadiness"
    QtObject {
        id: state
        property bool received: false
        property var enabled: null
        property bool actionBusy: false
        property int requests: 0
        function refresh(toggle) { requests++; actionBusy = toggle; }
    }
    QtObject {
        id: idleController
        property bool loaded: false
        property bool pending: false
        property var enabled: false
        property bool actionBusy: false
        property string errorText: ""
    }
    function inspect() { INITIAL }
    function init() {
        state.received = false; state.enabled = null; state.actionBusy = false; state.requests = 0;
        idleController.loaded = false; idleController.pending = false;
        idleController.enabled = false; idleController.actionBusy = false; idleController.errorText = "";
    }
    function test_no_dnd_delivery_cannot_toggle() {
        idleController.loaded = true;
        inspect(); compare(state.requests, 0);
    }
    function test_no_idle_delivery_cannot_toggle() {
        state.received = true; state.enabled = false;
        inspect(); compare(state.requests, 0);
    }
    function test_pending_idle_delivery_cannot_toggle() {
        state.received = true; state.enabled = false; idleController.loaded = true; idleController.pending = true;
        inspect(); compare(state.requests, 0);
    }
    function test_delivered_wrong_value_still_fails() {
        state.received = true; state.enabled = true; idleController.loaded = true;
        let message = "";
        try { inspect(); } catch (error) { message = String(error); }
        verify(message.includes("Initial read missing")); compare(state.requests, 0);
    }
    function test_both_disabled_deliveries_start_the_original_actions() {
        state.received = true; state.enabled = false; idleController.loaded = true;
        inspect(); compare(state.requests, 2); verify(state.actionBusy);
    }
}
'''.replace("INITIAL", initial)
        with tempfile.TemporaryDirectory(prefix="dnd-readiness-", dir="/tmp/opencode") as directory:
            fixture = Path(directory) / "tst_Readiness.qml"
            fixture.write_text(source)
            env = {key: value for key, value in os.environ.items()
                   if not key.startswith("HARMONY_") and key not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")}
            env |= {"QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "rhi", "QSG_RHI_BACKEND": "opengl"}
            result = subprocess.run(
                ["/usr/lib/qt6/bin/qmltestrunner", "-input", str(fixture)],
                env=env, capture_output=True, text=True, timeout=10,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("7 passed, 0 failed", result.stdout)


if __name__ == "__main__":
    unittest.main()
