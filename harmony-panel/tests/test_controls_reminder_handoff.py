"""Offline Controls-to-Reminder handoff, with fake screens and surfaces only."""

import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

import test_controls_session_handoff as handoff


PANEL = Path(__file__).parents[1]


class ControlsReminderHandoffTests(unittest.TestCase):
    def test_controls_handoff_uses_routing_on_owner_screen(self):
        source = (PANEL / "PanelShell.qml").read_text()
        request = handoff.balanced_block(source, source.index("function requestReminder(screen)"))
        source = (PANEL / "PanelInstance.qml").read_text()
        handler = re.search(r"onReminderRequested:\s*([^\n]+)", source).group(1).strip()
        self.assertEqual(handler, "root.services.requestReminder(root.screen)")
        fixture = r'''import QtQuick
import QtTest
import "." as Panel

TestCase {
    id: testCase
    name: "ControlsReminderHandoff"
    when: windowShown
    visible: true
    width: 420
    height: 520
    property var ownerScreen: ({name: "owner"})
    property var focusedScreen: ({name: "focused"})
    property var events: []
    QtObject {
        id: coordinator
        function dismiss() { testCase.events.push("dismiss"); }
    }
    QtObject {
        id: session
        function close() { testCase.events.push("session-close"); }
    }
    QtObject {
        id: capture
        property bool launchPending: false
        property var controller: ({busy: false})
        function close() { testCase.events.push("capture-close"); }
    }
    QtObject {
        id: surface
        property bool shown: false
        property var screen: null
        function open(target) {
            testCase.events.push("open:" + target.name);
            screen = target;
            shown = true;
        }
    }
    Panel.ReminderRouting {
        id: reminderRouting
        coordinator: coordinator
        sessionSurface: session
        captureSurface: capture
        surface: surface
        screens: [testCase.focusedScreen, testCase.ownerScreen]
        focusedScreen: testCase.focusedScreen.name
    }
    Item {
        id: root
        property var screen: testCase.ownerScreen
        property var services: testCase
        Panel.ControlsButton {
            id: button
            desktopStudyEnabled: true
            animationsEnabled: false
            onReminderRequested: PANEL_HANDLER
        }
    }
    function requestReminder(screen) REQUEST
    function init() {
        events = [];
        surface.shown = false;
        surface.screen = null;
        capture.launchPending = false;
        capture.controller = {busy: false};
    }
    function test_entry_handoff_data() {
        return [{tag: "pointer", key: 0}, {tag: "return", key: Qt.Key_Return}, {tag: "space", key: Qt.Key_Space}];
    }
    function test_entry_handoff(data) {
        const menu = button.menuComponent.createObject(testCase);
        verify(menu);
        const entry = findChild(menu, "reminderEntry");
        verify(entry);
        verify(waitForPolish(menu));
        verify(waitForRendering(entry));
        if (data.key) {
            entry.forceActiveFocus(Qt.TabFocusReason);
            keyPress(data.key);
            if (data.key === Qt.Key_Space) compare(events, []);
            keyRelease(data.key);
        } else {
            mouseClick(entry);
        }
        compare(events, ["dismiss", "session-close", "capture-close", "open:owner"]);
        compare(surface.screen, ownerScreen);
        verify(surface.shown);
        menu.destroy();
    }
    function test_missing_screen_does_not_dismiss_or_open() {
        verify(!requestReminder({name: "gone"}));
        compare(events, []);
        verify(!surface.shown);
    }
    function test_pending_capture_is_never_interrupted() {
        capture.launchPending = true;
        verify(!requestReminder(ownerScreen));
        compare(events, []);
        capture.launchPending = false;
        capture.controller = {busy: true};
        verify(!requestReminder(ownerScreen));
        compare(events, []);
    }
}
'''.replace("REQUEST", request).replace("PANEL_HANDLER", handler)
        with tempfile.TemporaryDirectory(prefix="controls-reminder-handoff-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            handoff.ControlsSessionHandoffTests().package_panel(root)
            # Keep routing logic, replace only the process-owned IPC endpoint.
            (root / "ReminderRouting.qml").unlink()
            routing = (PANEL / "ReminderRouting.qml").read_text()
            routing = routing.replace("import Quickshell.Io", "import QtQuick")
            routing = routing.replace("IpcHandler {", "Item {\n    property string target")
            (root / "ReminderRouting.qml").write_text(routing)
            qml = root / "tst_ControlsReminderHandoff.qml"
            qml.write_text(fixture)
            env = {
                key: value for key, value in os.environ.items()
                if not key.startswith("HARMONY_")
                and key not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")
            }
            env |= {
                "PYTHONDONTWRITEBYTECODE": "1", "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "rhi", "QSG_RHI_BACKEND": "opengl",
            }
            result = subprocess.run(
                ["dbus-run-session", "/usr/lib/qt6/bin/qmltestrunner", "-input", str(qml)],
                cwd=root, env=env, capture_output=True, text=True, timeout=20,
            )
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("Reminder handoff skipped, screen unavailable", output)
            self.assertRegex(output, r"Totals: \d+ passed, 0 failed")
            self.assertNotRegex(output, r"(?:TypeError|ReferenceError|Cannot assign|is not a function)")


if __name__ == "__main__":
    unittest.main()
