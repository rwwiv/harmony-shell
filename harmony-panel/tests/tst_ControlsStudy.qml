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

    function test_brightness_identity_unknown_no_fallback_and_passive_readback() {
        const brightness = createTemporaryObject(brightnessFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, {
            "brightnessController": brightness
        });
        const a = findChild(menu, "brightnessSlider_A");
        const b = findChild(menu, "brightnessSlider_B");
        const c = findChild(menu, "brightnessSlider_C");
        verify(a && b && c);
        compare(a.value, 66);
        compare(a.to, 100);
        verify(a.enabled && !b.enabled && !c.enabled);
        verify(!b.handle.visible && !c.handle.visible);
        compare(findChild(menu, "brightnessReading_B").text, "Unknown");
        compare(findChild(menu, "brightnessReading_C").text, "Unsupported");
        for (const id of ["A", "B", "C"]) {
            const reading = findChild(menu, "brightnessReading_" + id);
            verify(reading.width >= reading.implicitWidth);
        }
        compare(brightness.writes.length, 0);
        a.value = 70;
        a.moved();
        compare(brightness.writes[0].id, "A");
        compare(brightness.writes[0].percent, 70);
        compare(a.value, 66);
        brightness.mutationBusy = true;
        verify(!a.enabled && !b.enabled && !c.enabled);
        brightness.mutationBusy = false;
        b.moved();
        c.moved();
        compare(brightness.writes.length, 1);
        menu.reset();
        compare(brightness.refreshes, 1);
        compare(brightness.writes.length, 1);
        brightness.rows = [brightness.rows[2], brightness.rows[0]];
        verify(findChild(menu, "brightnessSlider_B") === null);
        findChild(menu, "brightnessSlider_A").moved();
        compare(brightness.writes[1].id, "A");
        brightness.rows = [Object.assign({}, brightness.rows[1], {
                "supported": null,
                "available": false,
                "value": null
            })];
        compare(findChild(menu, "brightnessReading_A").text, "Unknown");
    }

    function test_brightness_drag_commits_final_target_once_on_release() {
        const brightness = createTemporaryObject(brightnessFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, {
            "brightnessController": brightness
        });
        const slider = findChild(menu, "brightnessSlider_A");
        mousePress(slider, slider.width / 2, slider.height / 2);
        mouseMove(slider, slider.width * 0.9, slider.height / 2);
        compare(brightness.writes.length, 0);
        brightness.rows = [Object.assign({}, brightness.rows[0], {
                "value": 75
            }), brightness.rows[1]];
        compare(findChild(menu, "brightnessSlider_A"), slider);
        verify(slider.pressed);
        mouseRelease(slider, slider.width * 0.9, slider.height / 2);
        compare(brightness.writes.length, 1);
        compare(brightness.writes[0].id, "A");
        verify(brightness.writes[0].percent > 80);
        compare(slider.value, 75);
        slider.forceActiveFocus(Qt.TabFocusReason);
        brightness.rows = [brightness.rows[1], Object.assign({}, brightness.rows[0], {
                "value": 72
            })];
        compare(findChild(menu, "brightnessSlider_A"), slider);
        verify(slider.activeFocus);
        compare(slider.value, 72);
    }

    function test_connector_only_labels_share_one_row_with_track_and_readout() {
        const brightness = createTemporaryObject(brightnessFactory, testCase);
        const description = "Dell UltraSharp U2723QE high resolution studio display";
        brightness.rows = ["DP-1", "DP-2"].map(id => ({
                    id: id,
                    name: id + " · " + description,
                    supported: true,
                    available: true,
                    value: 66,
                    busy: false,
                    error: ""
                }));
        const menu = createTemporaryObject(menuFactory, testCase, {
            brightnessController: brightness
        });
        wait(0);
        for (const id of ["DP-1", "DP-2"]) {
            const row = findChild(menu, "brightnessRow_" + id);
            const identity = findChild(menu, "brightnessIdentity_" + id);
            const slider = findChild(menu, "brightnessSlider_" + id);
            const reading = findChild(menu, "brightnessReading_" + id);
            compare(identity.text, id);
            compare(identity.Accessible.name, id + " · " + description);
            verify(identity.width >= identity.implicitWidth);
            compare(identity.elide, Text.ElideNone);
            compare(row.height, 32);
            verify(slider.mapToItem(row, 0, 0).x >= identity.width + 8);
            verify(slider.width > 220);
            compare(reading.mapToItem(row, reading.width, 0).x, row.width);
        }
    }

    function test_routine_poll_preserves_value_enabled_delegate_and_focus_then_failure_unknown() {
        const brightness = createTemporaryObject(brightnessFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, {
            brightnessController: brightness
        });
        const slider = findChild(menu, "brightnessSlider_A");
        const reading = findChild(menu, "brightnessReading_A");
        slider.forceActiveFocus(Qt.TabFocusReason);
        const value = slider.value;
        const opacity = slider.opacity;
        brightness.busy = true;
        brightness.observationBusy = true;
        brightness.rows = brightness.rows.map(row => Object.assign({}, row));
        compare(findChild(menu, "brightnessSlider_A"), slider);
        verify(slider.enabled && slider.activeFocus);
        compare(slider.value, value);
        compare(slider.opacity, opacity);
        compare(reading.text, "66%");
        brightness.busy = false;
        brightness.observationBusy = false;
        brightness.rows = brightness.rows.map(row => Object.assign({}, row));
        verify(slider.enabled && slider.activeFocus);
        compare(slider.value, value);
        brightness.rows = brightness.rows.map(row => Object.assign({}, row, {
                available: false,
                value: null,
                error: "DDC read failed"
            }));
        compare(findChild(menu, "brightnessSlider_A"), slider);
        verify(!slider.enabled && !slider.handle.visible);
        compare(reading.text, "Unknown");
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

    Component {
        id: brightnessFactory

        QtObject {
            property bool busy: false
            property bool observationBusy: false
            property bool mutationBusy: false
            property var rows: [
                {
                    "id": "A",
                    "name": "Studio A",
                    "supported": true,
                    "available": true,
                    "value": 66,
                    "busy": false,
                    "error": ""
                },
                {
                    "id": "B",
                    "name": "Studio B",
                    "supported": true,
                    "available": false,
                    "value": 42,
                    "busy": false,
                    "error": ""
                },
                {
                    "id": "C",
                    "name": "Studio C",
                    "supported": false,
                    "available": false,
                    "value": null,
                    "busy": false,
                    "error": ""
                }
            ]
            property var writes: []
            property int refreshes: 0

            function refresh() {
                refreshes++;
            }

            function setBrightness(id, percent) {
                writes = writes.concat([
                    {
                        "id": id,
                        "percent": percent
                    }
                ]);
            }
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
