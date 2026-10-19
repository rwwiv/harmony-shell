"""Load production reminder controller/routing offscreen with fake boundaries."""

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
from focus_fixture import install_focus_handoff

PANEL = Path(__file__).parents[1]


class ReminderNativeTests(unittest.TestCase):
    def run_fixture(self, source, helper="", surface=False):
        with tempfile.TemporaryDirectory(prefix="reminder-native-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            for name in ("ReminderState.qml", "ReminderRouting.qml"):
                (root / name).symlink_to(PANEL / name)
            if surface:
                install_focus_handoff(root)
                shutil.copytree(PANEL / "components", root / "components")
                shutil.copy2(PANEL / "ReminderMenu.qml", root / "ReminderMenu.qml")
                # Keep production lifecycle, menu, mask and entrance bindings.
                # Replace only the platform window and grab, never use Wayland.
                surface_source = (PANEL / "ReminderSurface.qml").read_text()
                surface_source = surface_source.replace("PanelWindow {", "FakePanelWindow {")
                surface_source = surface_source.replace("HyprlandFocusGrab {", "FakeFocusGrab {")
                surface_source = re.sub(r"\banchors \{", "windowAnchors {", surface_source)
                surface_source = re.sub(r"^\s*WlrLayershell\..*\n", "\n", surface_source, flags=re.MULTILINE)
                (root / "ReminderSurface.qml").write_text(surface_source)
                (root / "FakePanelWindow.qml").write_text('''import QtQuick
import Quickshell
Item {
    id: root
    property var screen: null
    property real exclusiveZone: 0
    property int exclusionMode: 0
    property color color
    property Region mask
    readonly property Item contentItem: root
    component WindowAnchors: QtObject {
        property bool top: false; property bool bottom: false
        property bool left: false; property bool right: false
    }
    property WindowAnchors windowAnchors: WindowAnchors {}
    width: 400; height: 600
}
''')
                (root / "FakeFocusGrab.qml").write_text(
                    "import QtQuick\nQtObject { property var windows: []; property bool active: false; signal cleared }"
                )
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
            for error in ("TypeError", "ReferenceError", "Error:"):
                self.assertNotIn(error, output)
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

    def test_surface_closes_only_for_confirmed_create_and_preserves_failed_draft(self):
        calls = self.run_fixture('''import QtQuick
import Quickshell
import "." as Panel
Scope {
    id: root
    property int step: 0
    property int completions: 0
    Panel.ReminderState { id: state }
    Connections {
        target: state
        function onActionFinished(success) { root.completions++; }
    }
    QtObject { id: coordinator; property var owner: null }
    QtObject { id: session; property bool shown: false }
    QtObject { id: capture; property bool shown: false }
    Panel.ReminderSurface {
        id: surface
        controller: state; coordinator: coordinator
        sessionSurface: session; captureSurface: capture
        presentationEnabled: false
    }
    property var menu: surface.window.contentItem.children[0].menu
    function checkDraft() {
        if (menu.selectedDuration !== 5 || menu.minutesInput.text !== "0009" || menu.messageInput.text !== "keep me")
            throw new Error("Draft lost");
    }
    Timer {
        interval: 40; repeat: true; running: true
        onTriggered: {
            if (root.step === 0) {
                if (surface.shown || state.busy || root.completions) throw new Error("Execution on construction");
                surface.open(null);
                menu.selectedDuration = 5;
                menu.minutesInput.text = "0009";
                menu.messageInput.text = "keep me";
                state.activate("reminder.create", "9", "fail");
                root.step = 1;
            } else if (root.step === 1 && !state.busy) {
                if (!surface.shown || root.completions !== 1 || state.errorText !== "Reminder not confirmed. Use Show reminders to check before retrying.")
                    throw new Error("Failed create closed or missing recovery copy");
                root.checkDraft();
                state.activate("reminder.create", "9", "ambiguous");
                root.step = 2;
            } else if (root.step === 2 && !state.busy) {
                if (!surface.shown || root.completions !== 2 || state.errorText !== "Reminder not confirmed. Use Show reminders to check before retrying.")
                    throw new Error("Ambiguous create closed or missing recovery copy");
                root.checkDraft();
                state.activate("reminder.list", "", "");
                root.step = 3;
            } else if (root.step === 3 && !state.busy) {
                if (!surface.shown || root.completions !== 3 || state.successText !== "Upcoming reminders sent to notifications.")
                    throw new Error("Show closed the surface");
                root.checkDraft();
                state.activate("reminder.clear", "", "", true);
                root.step = 4;
            } else if (root.step === 4 && !state.busy) {
                if (!surface.shown || root.completions !== 4 || state.successText !== "Reminders cleared.")
                    throw new Error("Clear closed the surface");
                root.checkDraft();
                state.activate("reminder.create", "9", "confirmed");
                root.step = 5;
            } else if (root.step === 5 && !state.busy) {
                if (surface.shown || root.completions !== 5 || state.errorText || state.successText !== "Reminder set.")
                    throw new Error("Confirmed create did not close");
                root.checkDraft();
                console.log("REMINDER_OK"); Qt.quit();
            }
        }
    }
}
''', '''import json, pathlib, sys, time
with pathlib.Path(__file__).with_name("calls").open("a") as file:
    file.write(json.dumps(sys.argv[1:]) + "\\n")
time.sleep(.05)
if sys.argv[-1] in ("fail", "ambiguous"):
    print("fake create failure or lost confirmation", file=sys.stderr, flush=True)
    sys.exit(7 if sys.argv[-1] == "fail" else 124)
''', surface=True)
        self.assertEqual(calls, [["run", "reminder.create", "9", "fail"],
                                 ["run", "reminder.create", "9", "ambiguous"],
                                 ["run", "reminder.list"], ["run", "reminder.clear"],
                                 ["run", "reminder.create", "9", "confirmed"]])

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
            surface.shown = false;
            const dismissals = coordinator.dismissals;
            if (route.openOnScreen({name: "gone"}) || coordinator.dismissals !== dismissals) throw new Error("Stale screen accepted");
            route.focusedScreen = "left";
            if (!route.openOnScreen(route.screens[1]) || surface.selected !== "right") throw new Error("Explicit screen ignored");
            const opens = surface.opens;
            if (!route.openOnScreen(route.screens[0]) || surface.opens !== opens || surface.selected !== "right") throw new Error("Explicit reopen reset draft");
            surface.shown = false;
            capture.controller = {busy: true};
            if (route.openOnScreen(route.screens[0]) || surface.opens !== opens) throw new Error("Busy capture interrupted");
            capture.controller = {busy: false};
            route.screens = [];
            if (route.ready() || route.open() || route.openOnScreen({name: "left"})) throw new Error("Headless open accepted");
            console.log("REMINDER_OK"); Qt.quit();
        }
    }
}
''')
        self.assertEqual(calls, [])


if __name__ == "__main__":
    unittest.main()
