"""Load production reminder controller/routing offscreen with fake boundaries."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

PANEL = Path(__file__).parents[1]


class ReminderNativeTests(unittest.TestCase):
    def run_fixture(self, source, helper=""):
        with tempfile.TemporaryDirectory(prefix="reminder-native-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            for name in ("ReminderState.qml", "ReminderRouting.qml"):
                (root / name).symlink_to(PANEL / name)
            (root / "runtime").mkdir(mode=0o700)
            (root / "shell.qml").write_text(source)
            (root / "reminder_menu.py").write_text(helper)
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "XDG_RUNTIME_DIR": str(root / "runtime"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
            }
            env.pop("WAYLAND_DISPLAY", None)
            env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
            result = subprocess.run(["quickshell", "--path", directory], env=env,
                                    capture_output=True, text=True, timeout=8)
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("REMINDER_OK", output)
            self.assertNotIn("TypeError", output)
            if "fake listing failure" in helper:
                self.assertIn("fake listing failure", output)
            calls = root / "calls"
            return [json.loads(line) for line in calls.read_text().splitlines()] if calls.exists() else []

    def test_controller_confirmation_busy_success_failure_and_literal_argv(self):
        calls = self.run_fixture('''import QtQuick
import Quickshell
import "." as Panel
Scope {
    id: root
    property int step: 0
    Panel.ReminderState { id: state }
    Timer {
        interval: 40; repeat: true; running: true
        onTriggered: {
            if (root.step === 0) {
                if (state.busy) throw new Error("Execution on construction");
                if (state.activate("reminder.clear", "", "")) throw new Error("Unconfirmed clear accepted");
                if (state.activate("capture.screenshot", "", "")) throw new Error("Wrong scope");
                if (!state.activate("reminder.create", "9", "$(nope); <b>literal</b>")) throw new Error("Create rejected");
                if (!state.busy || state.activate("reminder.list", "", "")) throw new Error("Busy gate failed");
                root.step = 1;
            } else if (root.step === 1 && !state.busy) {
                if (state.successText !== "Reminder set." || state.errorText) throw new Error("Missing success");
                state.activate("reminder.list", "", "");
                root.step = 2;
            } else if (root.step === 2 && !state.busy) {
                if (state.errorText !== "Could not show upcoming reminders." || state.successText) throw new Error("Missing contextual error");
                state.activate("reminder.clear", "", "", true);
                root.step = 3;
            } else if (root.step === 3 && !state.busy) {
                if (state.successText !== "Reminders cleared." || state.errorText) throw new Error("Missing clear success");
                console.log("REMINDER_OK"); Qt.quit();
            }
        }
    }
}
''', '''import json, pathlib, sys, time
with pathlib.Path(__file__).with_name("calls").open("a") as file:
    file.write(json.dumps(sys.argv[1:]) + "\\n")
time.sleep(.05)
if sys.argv[2] == "reminder.list":
    print("fake listing failure", file=sys.stderr, flush=True)
    sys.exit(7)
''')
        self.assertEqual(calls, [["run", "reminder.create", "9", "$(nope); <b>literal</b>"],
                                 ["run", "reminder.list"], ["run", "reminder.clear"]])

    def test_routing_focus_idempotence_and_capture_isolation(self):
        calls = self.run_fixture('''import QtQuick
import Quickshell
import "." as Panel
Scope {
    QtObject {
        id: coordinator
        property int dismissals: 0
        function dismiss() { dismissals++; }
    }
    QtObject {
        id: session
        property int closes: 0
        function close() { closes++; }
    }
    QtObject {
        id: capture
        property bool launchPending: false
        property var controller: ({busy: false})
        property int closes: 0
        function close() { closes++; }
    }
    QtObject {
        id: surface
        property bool shown: false
        property string selected: ""
        property int opens: 0
        function open(screen) { selected = screen.name; shown = true; opens++; }
    }
    Panel.ReminderRouting {
        id: route
        coordinator: coordinator; surface: surface
        sessionSurface: session; captureSurface: capture
        screens: [{name: "left"}, {name: "right"}]
        focusedScreen: "right"
    }
    Timer {
        interval: 40; running: true
        onTriggered: {
            if (surface.opens || coordinator.dismissals) throw new Error("Execution on construction");
            if (!route.ready() || !route.open()) throw new Error("Not ready");
            if (surface.selected !== "right" || surface.opens !== 1 || capture.closes !== 1 || session.closes !== 1) throw new Error("Wrong owner or monitor");
            route.open();
            if (surface.opens !== 1) throw new Error("Repeated open reset state");
            surface.shown = false;
            capture.launchPending = true;
            if (route.open() || capture.closes !== 1) throw new Error("Capture handoff interrupted");
            capture.launchPending = false;
            route.focusedScreen = "gone";
            route.open();
            if (surface.selected !== "left") throw new Error("Fallback failed");
            route.screens = [];
            if (route.ready() || route.open()) throw new Error("Headless open accepted");
            console.log("REMINDER_OK"); Qt.quit();
        }
    }
}
''')
        self.assertEqual(calls, [])


if __name__ == "__main__":
    unittest.main()
