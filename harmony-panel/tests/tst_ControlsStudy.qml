import ".."
import "../components"
import "../components/PopupPalette.js" as PopupColors
import QtQuick
import QtTest

TestCase {
    id: testCase

    function cleanup() {
        PopupStyle.palette = PopupColors.defaults();
    }

    function test_headerless_geometry_mode_readback_busy_and_accent() {
        const neutralPalette = JSON.parse(JSON.stringify(PopupColors.defaults()));
        neutralPalette.accent.enabled = false;
        PopupStyle.palette = neutralPalette;
        const menu = createTemporaryObject(menuFactory, testCase, {
            "dndEnabled": false,
            "inhibited": true
        });
        compare(findChild(menu, "controlsTitle"), null);
        compare(findChild(menu, "bluetoothTile"), null);
        for (const name of ["dndToggle", "idleToggle"]) {
            const tile = findChild(menu, name);
            const label = findChild(tile, "toggleLabel");
            compare(tile.width, 160);
            compare(tile.height, 44);
            compare(tile.cornerRadius, 6);
            compare(label.font.pixelSize, 15);
            verify(label.width >= label.implicitWidth);
            verify(label.mapToItem(tile, 0, 0).y >= 0);
            verify(label.mapToItem(tile, label.width, label.height).y <= tile.height);
        }
        const tile = findChild(menu, "dndToggle");
        modeSpy.target = menu;
        modeSpy.clear();
        mouseClick(tile);
        compare(modeSpy.count, 1);
        compare(menu.dndEnabled, false);
        menu.dndEnabled = true;
        compare(tile.stateAmount, 1);
        verify(!tile.usesAccent);
        compare(tile.activeFill, PopupStyle.foreground);
        const palette = JSON.parse(JSON.stringify(PopupColors.defaults()));
        palette.accent = {
            "enabled": true,
            "color": "#a86040",
            "foreground": "#101010"
        };
        PopupStyle.palette = palette;
        compare(tile.activeFill.toString(), "#a86040");
        compare(tile.foregroundColor.toString(), "#101010");
        palette.accent.enabled = false;
        PopupStyle.palette = Object.assign({}, palette);
        compare(tile.activeFill, PopupStyle.foreground);
        menu.dndBusy = true;
        verify(!tile.enabled);
        compare(tile.inverted, true);
        mouseClick(tile);
        compare(modeSpy.count, 1);
        menu.cornerScale = 0;
        compare(tile.cornerRadius, 0);
    }

    function test_commands_unknown_busy_active_and_held_return() {
        const recorder = createTemporaryObject(recordingFactory, testCase);
        const capture = createTemporaryObject(captureFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, {
            "recordingController": recorder,
            "captureController": capture
        });
        const start = findChild(menu, "recordCommand");
        const screenshot = findChild(menu, "captureCommand");
        const stop = findChild(menu, "stopRecordingCommand");
        captureSpy.target = menu;
        captureSpy.clear();
        recorder.active = null;
        verify(!start.enabled && !screenshot.enabled && !stop.visible);
        verify(start.text.includes("unknown"));
        mouseClick(start);
        compare(captureSpy.count, 0);
        recorder.active = false;
        capture.busy = true;
        verify(!start.enabled);
        capture.busy = false;
        screenshot.clicked();
        compare(captureSpy.signalArguments[0][0], "screenshot");
        start.forceActiveFocus(Qt.TabFocusReason);
        keyPress(Qt.Key_Return);
        compare(captureSpy.signalArguments[1][0], "record");
        recorder.active = true;
        verify(!start.visible && !screenshot.visible && stop.visible);
        keyRelease(Qt.Key_Return);
        compare(recorder.stops, 0);
        compare(findChild(menu, "captureCommands").height, 44);
        compare(findChild(menu, "recordingStatus").text, "Recording");
        recorder.elapsedSeconds = 42;
        compare(findChild(menu, "recordingStatus").text, "Recording · 0:42");
        recorder.stopBusy = true;
        verify(!stop.enabled);
        stop.clicked();
        compare(recorder.stops, 0);
        recorder.stopBusy = false;
        tryCompare(stop, "x", 168);
        mouseClick(stop);
        compare(recorder.stops, 1);
        recorder.active = null;
        menu.stopRecording();
        compare(recorder.stops, 1);
    }

    function test_held_space_release_after_replacement_cannot_stop() {
        const recorder = createTemporaryObject(recordingFactory, testCase);
        const capture = createTemporaryObject(captureFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, {
            "recordingController": recorder,
            "captureController": capture
        });
        const start = findChild(menu, "recordCommand");
        start.forceActiveFocus(Qt.TabFocusReason);
        keyPress(Qt.Key_Space);
        recorder.active = true;
        keyRelease(Qt.Key_Space);
        compare(recorder.stops, 0);
    }

    function test_gate_retains_legacy_and_empty_tray_has_no_gap() {
        const button = createTemporaryObject(buttonFactory, testCase);
        compare(button.desktopStudyEnabled, false);
        let menu = button.menuComponent.createObject(testCase);
        verify(findChild(menu, "controlsTitle"));
        menu.destroy();
        button.desktopStudyEnabled = true;
        menu = button.menuComponent.createObject(testCase);
        compare(findChild(menu, "controlsTitle"), null);
        const emptyHeight = menu.implicitHeight;
        menu.trayItems = [
            {
                "id": "fixture",
                "title": "Fixture",
                "icon": "",
                "status": 0
            }
        ];
        tryVerify(() => {
            return menu.implicitHeight > emptyHeight;
        });
        menu.trayItems = [];
        tryCompare(menu, "implicitHeight", emptyHeight);
        menu.destroy();
    }

    name: "ControlsStudy"
    visible: true
    when: windowShown
    width: 420
    height: 520

    Component {
        id: menuFactory

        ControlsMenu {
            animationsEnabled: false
        }
    }

    Component {
        id: buttonFactory

        ControlsButton {}
    }

    Component {
        id: recordingFactory

        QtObject {
            property var active: false
            property var elapsedSeconds: null
            property bool stopBusy: false
            property string errorText: ""
            property int stops: 0

            function stop() {
                stops++;
            }
        }
    }

    Component {
        id: captureFactory

        QtObject {
            property bool busy: false
        }
    }

    SignalSpy {
        id: captureSpy

        signalName: "captureRequested"
    }

    SignalSpy {
        id: modeSpy

        signalName: "dndToggleRequested"
    }
}
