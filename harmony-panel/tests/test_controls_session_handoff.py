"""Offline regression coverage for the Controls-to-Session handoff."""

import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest


PANEL = Path(__file__).parents[1]


def balanced_block(source, start):
    """Return the braced block beginning at *start*, including its braces."""
    opening = source.index("{", start)
    depth = 0
    for index in range(opening, len(source)):
        if source[index] == "{":
            depth += 1
        elif source[index] == "}":
            depth -= 1
            if depth == 0:
                return source[opening : index + 1]
    raise ValueError("unbalanced QML block")


def production_request_session():
    source = (PANEL / "shell.qml").read_text()
    marker = "function requestSession(screen, keyboard = false)"
    start = source.index(marker)
    return balanced_block(source, start)


def production_panel_handoff():
    source = (PANEL / "PanelInstance.qml").read_text()
    match = re.search(r"onSessionRequested:\s*([^\n]+)", source)
    if not match:
        raise ValueError("PanelInstance session handler not found")
    return match.group(1).strip()


class ControlsSessionHandoffTests(unittest.TestCase):
    def package_panel(self, root):
        for path in PANEL.iterdir():
            if path.name == "tests" or path.suffix not in {".qml", ".js"}:
                continue
            (root / path.name).symlink_to(path)
        for name in ("components", "assets"):
            (root / name).symlink_to(PANEL / name)
        (root / "FakeQuickshell.js").write_text(""".pragma library
var screens = [];
function setScreens(value) { screens = value; }
""")

    def test_controls_handoff_keeps_owner_screen_and_consumes_held_keys(self):
        request_session = production_request_session()
        panel_handoff = production_panel_handoff()
        self.assertEqual(panel_handoff, "keyboard => root.services.requestSession(root.screen, keyboard)")

        fixture = r'''import QtQuick
import QtTest
import "." as Panel
import "FakeQuickshell.js" as Quickshell

TestCase {
    id: testCase
    name: "ControlsSessionHandoff"
    visible: true
    when: windowShown
    width: 420
    height: 520
    property var ownerScreen: ({ name: "owner" })
    property var focusedFirstScreen: ({ name: "focused-first" })
    property var missingScreen: ({ name: "gone" })
    property var events: []
    property var actualSession: null

    QtObject {
        id: popovers
        function dismiss() { testCase.events.push("dismiss"); }
    }
    QtObject {
        id: sessionHost
        property bool shown: false
        property var screen: null
        property bool keyboardOpening: false
        function open(target, keyboard = false) {
            testCase.events.push("open:" + target.name);
            screen = target;
            keyboardOpening = keyboard;
            shown = true;
            actualSession.forceActiveFocus(Qt.OtherFocusReason);
            actualSession.keyboardInput = keyboard;
            testCase.find(actualSession, "session.lock").forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
        }
    }
    QtObject {
        id: controller
        property bool busy: false
        property bool checking: false
        property string errorText: ""
        property int activations: 0
        property var rows: [
            { id: "session.lock", text: "Lock", available: true, confirmation: "" },
            { id: "session.suspend", text: "Sleep", available: false, confirmation: "" }
        ]
        function refresh() {}
        function activate(id, confirmed) {
            if (id !== "session.lock" || confirmed) return false;
            activations++;
            return true;
        }
    }
    Component {
        id: sessionFactory
        Panel.SessionMenu {
            animationsEnabled: false
            visible: true
            focus: true
        }
    }
    Item {
        id: root
        property var screen: testCase.ownerScreen
        property var services: testCase
        width: 32
        height: 28
        Panel.ControlsButton {
            id: nativeButton
            desktopStudyEnabled: true
            animationsEnabled: false
            onSessionRequested: PANEL_HANDOFF
        }
    }

    function find(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children || []) {
            const found = find(child, name);
            if (found) return found;
        }
        return null;
    }
    function menuEntry() {
        const menu = createTemporaryObject(nativeButton.menuComponent, testCase);
        verify(waitForRendering(menu));
        return find(menu, "sessionEntry");
    }
    function resetHandoff() {
        Quickshell.setScreens([ownerScreen, focusedFirstScreen]);
        events = [];
        sessionHost.shown = false;
        sessionHost.screen = null;
        controller.activations = 0;
        if (actualSession) actualSession.destroy();
        actualSession = sessionFactory.createObject(testCase, { controller: controller });
        verify(actualSession);
    }
    function requestSession(screen, keyboard = false) REQUEST_SESSION

    function test_invalid_screen_warns_and_does_not_open() {
        resetHandoff();
        verify(!requestSession(missingScreen));
        compare(events, []);
        verify(!sessionHost.shown);
    }

    function test_return_handoff_dismisses_then_opens_owner_screen() {
        resetHandoff();
        const entry = menuEntry();
        entry.forceActiveFocus(Qt.TabFocusReason);
        keyPress(Qt.Key_Return);
        compare(events, ["dismiss", "open:owner"]);
        compare(sessionHost.screen, ownerScreen);
        verify(sessionHost.keyboardOpening);
        verify(find(actualSession, "session.lock").visualFocus);
        verify(find(find(actualSession, "session.lock"), "popupFocusRing").visible);
        keyRelease(Qt.Key_Return);
        compare(controller.activations, 0);
        actualSession.choose(controller.rows[0]);
        compare(controller.activations, 1);
        actualSession.buttonKey({ key: Qt.Key_Return, isAutoRepeat: true, accepted: false });
        compare(controller.activations, 1);
    }

    function test_space_handoff_release_cannot_activate_session_lock() {
        resetHandoff();
        const entry = menuEntry();
        entry.forceActiveFocus(Qt.MouseFocusReason);
        keyPress(Qt.Key_Space);
        compare(events, []);
        keyRelease(Qt.Key_Space);
        compare(events, ["dismiss", "open:owner"]);
        verify(sessionHost.keyboardOpening);
        verify(find(actualSession, "session.lock").visualFocus);
        compare(controller.activations, 0);
        actualSession.choose(controller.rows[0]);
        compare(controller.activations, 1);
    }

    function test_pointer_handoff_clears_keyboard_modality_and_opens_owner_screen() {
        resetHandoff();
        const entry = menuEntry();
        entry.forceActiveFocus(Qt.TabFocusReason);
        mouseClick(entry);
        compare(events, ["dismiss", "open:owner"]);
        compare(sessionHost.screen, ownerScreen);
        verify(!sessionHost.keyboardOpening);
        const first = find(actualSession, "session.lock");
        verify(first.activeFocus);
        verify(!first.visualFocus);
        verify(!find(first, "popupFocusRing").visible);
        compare(controller.activations, 0);
        resetHandoff();
        entry.forceActiveFocus(Qt.MouseFocusReason);
        keyClick(Qt.Key_Return);
        compare(events, ["dismiss", "open:owner"]);
        verify(sessionHost.keyboardOpening);
        verify(find(actualSession, "session.lock").visualFocus);
        compare(controller.activations, 0);
    }
}
'''.replace("REQUEST_SESSION", request_session).replace("PANEL_HANDOFF", panel_handoff)

        with tempfile.TemporaryDirectory(prefix="controls-session-handoff-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            self.package_panel(root)
            qml = root / "tst_ControlsSessionHandoff.qml"
            qml.write_text(fixture)
            env = {
                key: value for key, value in os.environ.items()
                if not key.startswith("HARMONY_")
                and key not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")
            }
            env |= {
                "PYTHONDONTWRITEBYTECODE": "1",
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "rhi",
                "QSG_RHI_BACKEND": "opengl",
            }
            result = subprocess.run(
                ["dbus-run-session", "/usr/lib/qt6/bin/qmltestrunner", "-input", str(qml)],
                cwd=root, env=env, capture_output=True, text=True, timeout=20,
            )
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("Session handoff skipped, screen unavailable", output)
            self.assertIn("Totals: 6 passed, 0 failed", output)
            self.assertNotRegex(output, r"(?:RuntimeError|TypeError|ReferenceError|Cannot assign|is not a function)")


if __name__ == "__main__":
    unittest.main()
