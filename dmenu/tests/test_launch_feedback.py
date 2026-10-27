"""Exercise Launcher.qml's handoff callbacks with inert process/state fakes."""

import importlib.util
import json
from pathlib import Path
import re
import unittest


@unittest.skipUnless(importlib.util.find_spec("PySide6"), "PySide6 is not installed")
class LaunchFeedbackTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from PySide6.QtCore import QCoreApplication

        cls.app = QCoreApplication.instance() or QCoreApplication([])
        cls.source = (Path(__file__).parents[1] / "Launcher.qml").read_text()

    def setUp(self):
        from PySide6.QtQml import QJSEngine

        self.engine = QJSEngine()
        self.evaluate("""
            var events = [], notifications = [], attempts = [];
            var stopping = false, stopDepth = 0, handoffActive = false, launchQueue = [];
            var applications = [{desktopId: 'fixture.Editor'}];
            var state = {opened: true, close() { this.opened = false; events.push('close'); }};
            var launcherState = state;
            var launch = {desktopId: '', targetKind: 'app', startedSuccessfully: false,
                set running(value) {
                    if (value) { attempts.push(this.command); events.push(state.opened ? 'focused-launch' : 'released-launch'); }
                }};
            var launchError = {command: [],
                set running(value) { if (value) notifications.push(this.command); },
                get running() { return false; }};
            var fileSearch = {busy: false}, contentSearch = {busy: false}, calculator = {busy: false};
            var pendingCallbacks = [];
            var Qt = {callLater(callback) {
                if (!pendingCallbacks.includes(callback)) pendingCallbacks.push(callback);
            }, quit() { events.push('quit'); }};
            function flushCallbacks() {
                while (pendingCallbacks.length) pendingCallbacks.shift()();
            }
            var console = {error() {}, warn() {}};
            var root = this;
        """)
        # Execute the production callbacks, not a second implementation. Native
        # hosts, IPC, Process and notification delivery are deliberately absent.
        for name in ("chooseApplication", "startNextLaunch", "finishLaunch", "notifyLaunchError", "maybeQuit", "quitIfReady", "stop"):
            match = re.search(rf"^    function {name}\([^\n]*\n.*?^    }}", self.source, re.M | re.S)
            self.assertIsNotNone(match, name)
            self.evaluate(match[0].replace("): string {", ") {"))
        callback = re.search(r"onExited: \(exitCode, exitStatus\) => (\{.*?^        })", self.source, re.M | re.S)
        self.assertIsNotNone(callback)
        self.evaluate("function exited(exitCode, exitStatus) { with (launch) " + callback[1] + " }")

    def evaluate(self, source):
        result = self.engine.evaluate(source)
        self.assertFalse(result.isError(), result.toString())
        return result

    def value(self, expression):
        return json.loads(self.evaluate(f"JSON.stringify({expression})").toString())

    def start(self, kind="app"):
        if kind == "app":
            self.evaluate("chooseApplication('fixture.Editor');")
        else:
            self.evaluate("state.close(); launchQueue.push({kind: 'file', value: '/fixture/report.txt'}); startNextLaunch();")

    def test_success_releases_focus_before_handoff_without_notification(self):
        self.start()
        self.evaluate("launch.startedSuccessfully = true; exited(0, 0); finishLaunch();")
        self.assertEqual(self.value("events"), ["close", "released-launch"])
        self.assertEqual(self.value("attempts"), [["harmony-launcher", "--launch-app", "fixture.Editor"]])
        self.assertEqual(self.value("notifications"), [])
        self.assertFalse(self.value("handoffActive"))
        self.assertFalse(self.value("state.opened"))

    def test_helper_start_failure_notifies_once_without_reopening_or_retry(self):
        self.start()
        self.evaluate("finishLaunch(); finishLaunch();")
        self.assertEqual(len(self.value("attempts")), 1)
        notifications = self.value("notifications")
        self.assertEqual(len(notifications), 1)
        self.assertEqual(notifications[0][:3], ["notify-send", "--app-name=Harmony Launcher", "--urgency=normal"])
        self.assertEqual(notifications[0][3], "Could not start launch helper")
        self.assertFalse(self.value("state.opened"))

    def test_handoff_error_and_crash_preserve_uncertainty_without_retry(self):
        for code, status in ((2, 0), (0, 1)):
            with self.subTest(code=code, status=status):
                self.evaluate("attempts = []; notifications = []; events = []; state.opened = true;")
                self.start()
                self.evaluate(f"launch.startedSuccessfully = true; exited({code}, {status}); finishLaunch();")
                self.assertEqual(len(self.value("attempts")), 1)
                notification, = self.value("notifications")
                self.assertEqual(notification[3], "Application launch not confirmed")
                self.assertIn("may have started; check before trying again", notification[4])
                self.assertFalse(self.value("state.opened"))

    def test_file_error_keeps_feedback_and_shutdown_waits_for_active_handoff(self):
        self.start("file")
        self.evaluate("stop(); flushCallbacks();")
        self.assertNotIn("quit", self.value("events"))
        self.evaluate("launch.startedSuccessfully = true; exited(2, 0); finishLaunch(); flushCallbacks();")
        self.assertEqual(self.value("attempts"), [["harmony-launcher", "--open-file", "/fixture/report.txt"]])
        notification, = self.value("notifications")
        self.assertEqual(notification[3], "File open not confirmed")
        self.assertIn("may still open", notification[4])
        self.assertIn("quit", self.value("events"))

    def test_queued_quit_rechecks_every_worker_before_exiting(self):
        self.evaluate("launchError = {running: false};")
        for gate in ("handoffActive", "fileSearch.busy", "contentSearch.busy", "calculator.busy", "launchError.running", "stopDepth"):
            with self.subTest(gate=gate):
                self.evaluate(f"events = []; stopping = true; maybeQuit(); {gate} = 1; flushCallbacks();")
                self.assertNotIn("quit", self.value("events"))
                self.evaluate(f"{gate} = 0; maybeQuit(); flushCallbacks();")
                self.assertEqual(self.value("events"), ["quit"])

    def test_unavailable_application_never_starts_handoff(self):
        self.evaluate("chooseApplication('fixture.Removed');")
        self.assertEqual(self.value("attempts"), [])
        self.assertEqual(self.value("notifications"), [])


if __name__ == "__main__":
    unittest.main()
