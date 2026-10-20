"""Exercise the production ring-to-Capture route without platform hosts or actions."""

import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

from test_controls_session_handoff import balanced_block


PANEL = Path(__file__).parents[1]


class RecordingCaptureHandoffTests(unittest.TestCase):
    def test_ring_routes_screenshot_to_own_screen_and_preserves_admission(self):
        panel = (PANEL / "PanelInstance.qml").read_text()
        corner = "CornerIndicators " + balanced_block(panel, panel.index("        CornerIndicators {"))
        host_handler = re.search(r"^    onCaptureRequested: (.+)$", panel, re.MULTILINE).group(1)
        shell = (PANEL / "PanelShell.qml").read_text()
        request = balanced_block(shell, shell.index("function requestCapture(screen, mode)"))
        fixture = '''import QtQuick
import QtTest
import "."
import "FakeQuickshell.js" as Quickshell
import "CaptureRules.js" as CaptureRules

TestCase {
    id: root
    name: "RecordingCaptureHandoff"
    visible: true
    when: windowShown
    width: 400
    height: 100
    property bool animationsEnabled: false
    property int edgeInset: 12
    property int barHeight: 38
    property var screen: null
    property var events: []
    property var coordinator: popovers
    property var services: serviceData
    signal captureRequested(string mode, var screen)
    onCaptureRequested: HOST_HANDLER
    QtObject { id: firstScreen; property string name: "first" }
    QtObject { id: barScreen; property string name: "bar" }
    QtObject {
        id: serviceData
        property var recordingState: recordingService
        property var dndState: null
        property var idleState: null
        function requestCapture(screen, mode) { return root.requestCapture(screen, mode); }
    }
    QtObject {
        id: recordingService
        property var active: null
        property bool indicatorVisible: true
        property bool stopBusy: false
        property string errorText: "Recording status unavailable."
        property int stops: 0
        function stop() { stops++; }
    }
    QtObject {
        id: captureService
        property bool busy: false
    }
    QtObject {
        id: popovers
        property bool visible: false
        function dismiss() { root.events.push("dismiss"); }
    }
    QtObject {
        id: sessionHost
        function close() { root.events.push("close-session"); }
    }
    QtObject {
        id: captureHost
        property bool launchPending: false
        property var openedScreen: null
        property string mode: ""
        function open(screen, mode) {
            openedScreen = screen;
            this.mode = mode;
            root.events.push("open");
        }
    }
    Item {
        width: root.width
        height: 38
        Item { id: frame; width: parent.width; height: 38 }
        Item { id: content; property var loadedContent: null; x: 320; width: 58 }
        PRODUCTION_CORNER
    }
    SignalSpy { id: requested; target: root; signalName: "captureRequested" }
    function requestCapture(screen, mode) REQUEST_CAPTURE
    function init() {
        failOnWarning(/.*/);
        Quickshell.setScreens([firstScreen, barScreen]);
        screen = Quickshell.screens[1];
        events = [];
        requested.clear();
        recordingService.active = null;
        recordingService.stopBusy = false;
        recordingService.stops = 0;
        captureService.busy = false;
        captureHost.launchPending = false;
        captureHost.openedScreen = null;
        captureHost.mode = "";
    }
    function activateRing() {
        const ring = findChild(root, "panelRecording");
        verify(ring.visible);
        ring.Accessible.pressAction();
        compare(requested.count, 1);
        compare(requested.signalArguments[0][0], "screenshot");
        compare(requested.signalArguments[0][1], screen);
        compare(recordingService.stops, 0);
    }
    function test_own_screen_data() {
        return [{tag: "first", index: 0}, {tag: "second", index: 1}];
    }
    function test_own_screen(data) {
        screen = Quickshell.screens[data.index];
        verify(Quickshell.screens.includes(screen));
        verify(CaptureRules.allowed("screenshot", recordingService.active, recordingService.stopBusy, captureService.busy, captureHost.launchPending));
        activateRing();
        compare(events, ["dismiss", "close-session", "open"]);
        compare(captureHost.openedScreen, screen);
        compare(captureHost.mode, "screenshot");
    }
    function test_refused_data() {
        return [{tag: "busy"}, {tag: "launch-pending"}, {tag: "stop-busy"}, {tag: "missing-screen"}];
    }
    function test_refused(data) {
        captureService.busy = data.tag === "busy";
        captureHost.launchPending = data.tag === "launch-pending";
        recordingService.stopBusy = data.tag === "stop-busy";
        if (data.tag === "missing-screen") screen = {name: "gone"};
        activateRing();
        compare(events, [], "refusal must not close surfaces or open Capture");
        compare(captureHost.openedScreen, null);
        compare(captureHost.mode, "");
    }
    function test_confirmed_recording_stops_without_opening_capture() {
        recordingService.active = true;
        findChild(root, "panelRecording").Accessible.pressAction();
        compare(recordingService.stops, 1);
        compare(requested.count, 0);
        compare(events, []);
    }
}
'''.replace("HOST_HANDLER", host_handler).replace("PRODUCTION_CORNER", corner).replace("REQUEST_CAPTURE", request)
        with tempfile.TemporaryDirectory(prefix="recording-capture-handoff-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            for path in PANEL.iterdir():
                if path.suffix in {".qml", ".js"} or path.name in {"components", "assets"}:
                    (root / path.name).symlink_to(path)
            (root / "FakeQuickshell.js").write_text(".pragma library\nvar screens = [];\nfunction setScreens(value) { screens = value; }\n")
            qml = root / "tst_RecordingCaptureHandoff.qml"
            qml.write_text(fixture)
            env = {
                key: value for key, value in os.environ.items()
                if not key.startswith("HARMONY_")
                and key not in {"WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "DBUS_SESSION_BUS_ADDRESS"}
            }
            env |= {
                "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "rhi", "QSG_RHI_BACKEND": "opengl",
                "PYTHONDONTWRITEBYTECODE": "1",
            }
            run = subprocess.run(
                ["dbus-run-session", "/usr/lib/qt6/bin/qmltestrunner", "-input", str(qml)],
                cwd=root, env=env, capture_output=True, text=True, timeout=20,
            )
            output = run.stdout + run.stderr
            self.assertEqual(run.returncode, 0, output)
            self.assertIn("Totals: 9 passed, 0 failed", output)
            self.assertNotRegex(output, r"(?:TypeError|ReferenceError|Cannot assign|is not a function)")


if __name__ == "__main__":
    unittest.main()
