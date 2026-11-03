import QtQuick
import QtTest
import ".."
import "../components"
import "../Settings.js" as Settings
import "../components/PanelStyle.js" as Style

TestCase {
    id: testCase
    name: "CornerSettings"
    visible: true
    when: windowShown
    width: 900
    height: 700

    Component {
        id: frameFactory
        PanelPopupFrame {
            width: 360
            height: implicitHeight
            contentComponent: LegacyControlsMenu {
                animationsEnabled: false
                trayItems: [
                    {
                        id: "fixture",
                        title: "Fixture",
                        icon: "",
                        status: 0,
                        hasMenu: false
                    }
                ]
            }
        }
    }
    Component {
        id: sessionFrameFactory
        SessionFrame {
            y: 400
            height: implicitHeight
            contentComponent: SessionActionRow {
                text: "Lock"
                animationsEnabled: false
            }
        }
    }
    Component {
        id: switchFactory
        PopupSwitch {
            x: 400
            value: true
            animationsEnabled: false
        }
    }
    Component {
        id: sliderFactory
        VolumeSlider {
            x: 400
            y: 60
            width: 200
            height: 40
            appearance: "rounded"
            value: 0.65
            animationsEnabled: false
        }
    }
    Component {
        id: commandFactory
        PopupCommand {
            x: 400
            y: 120
            width: 200
            text: "Details"
            flat: true
            animationsEnabled: false
        }
    }
    Component {
        id: choiceFactory
        PopupSelector {
            x: 400
            y: 200
            width: 200
            model: ["One", "Two"]
            animationsEnabled: false
        }
    }
    Component {
        id: sessionFactory
        SessionActionRow {
            x: 400
            y: 280
            text: "Lock"
            animationsEnabled: false
        }
    }
    SignalSpy {
        id: clicks
        signalName: "clicked"
    }
    SignalSpy {
        id: moved
        signalName: "moved"
    }
    function cleanup() {
        PopupStyle.roundedCorners = true;
    }
    function bounds(item) {
        return Qt.rect(item.x, item.y, item.width, item.height);
    }
    Component {
        id: audioFactory
        AudioMenu {
            animationsEnabled: false
            available: true
            advancedExpanded: true
            volume: 0.65
            streamRows: [
                {
                    id: 7,
                    label: "Fixture",
                    node: {
                        ready: true,
                        audio: {
                            volume: 0.4,
                            muted: false
                        }
                    }
                }
            ]
        }
    }
    function test_audio_container_binding_preserves_rounded_main_and_stream_sliders() {
        const audio = createTemporaryObject(audioFactory, testCase);
        verify(waitForRendering(audio));
        const main = findChild(audio, "volumeSlider");
        const stream = findChild(audio, "stream-volume-7");
        verify(main && stream);
        for (const rounded of [false, true, false, true]) {
            PopupStyle.roundedCorners = rounded;
            compare(audio.popupRadius, rounded ? 8 : 0);
            compare(findChild(audio, "deviceButton").background.radius, rounded ? Style.popupPrimaryRadius : 0);
            for (const slider of [main, stream]) {
                compare(slider.background.radius, 2);
                compare(slider.handle.radius, 7);
                compare(findChild(slider, "sliderFocus").radius, 4);
            }
            compare(main.value, 0.65);
            compare(stream.value, 0.4);
        }
    }
    function test_live_roundtrip_preserves_geometry_state_and_blur() {
        const frame = createTemporaryObject(frameFactory, testCase);
        const sessionFrame = createTemporaryObject(sessionFrameFactory, testCase);
        const toggle = createTemporaryObject(switchFactory, testCase);
        const slider = createTemporaryObject(sliderFactory, testCase);
        const command = createTemporaryObject(commandFactory, testCase);
        const choice = createTemporaryObject(choiceFactory, testCase);
        const session = createTemporaryObject(sessionFactory, testCase);
        clicks.target = toggle;
        moved.target = slider;
        clicks.clear();
        moved.clear();
        verify(waitForRendering(frame));
        const tile = findChild(frame, "bluetoothTile");
        const grid = findChild(frame, "controlsTrayGrid");
        const tray = findChild(grid, "trayGridApp-0");
        const dropdown = findChild(grid, "trayGridDropdown");
        const switchTrack = findChild(toggle, "switchTrack");
        const switchThumb = findChild(toggle, "switchThumb");
        const items = [frame, tile, tile.mainButton, tile.detailsButton, tray, sessionFrame, toggle, switchTrack, switchThumb, slider, slider.background, slider.handle, command, choice, session];
        const geometry = items.map(bounds);
        const sessionColor = sessionFrame.color;
        command.forceActiveFocus(Qt.TabFocusReason);
        verify(command.visualFocus);
        for (const rounded of [false, true, false, true]) {
            const result = Settings.parse(JSON.stringify({
                appearance: {
                    roundedCorners: rounded
                }
            }));
            verify(!result.error);
            PopupStyle.roundedCorners = result.snapshot.appearance.roundedCorners;
            compare(frame.radius, rounded ? 8 : 0);
            compare(tile.mainButton.background.radius, rounded ? 4 : 0);
            compare(tile.detailsButton.background.radius, rounded ? 4 : 0);
            compare(tray.background.radius, rounded ? 4 : 0);
            compare(grid.menu.popupRadius, rounded ? 8 : 0);
            compare(dropdown.background.radius, rounded ? 8 : 0);
            compare(choice.field.background.radius, rounded ? Style.popupPrimaryRadius : 0);
            compare(sessionFrame.radius, rounded ? 8 : 0);
            compare(switchTrack.radius, 9);
            compare(switchThumb.radius, 7);
            compare(slider.background.radius, 2);
            compare(slider.handle.radius, 7);
            compare(findChild(slider, "sliderFocus").radius, 4);
            compare(command.background.radius, rounded ? 4 : 0);
            verify(!command.background.layer.enabled);
            compare(command.background.blurEnabled, false);
            compare(command.background.blurStrength, 1);
            compare(command.background.effectiveBlurMax, 2);
            compare(session.background.radius, rounded ? Style.popupPrimaryRadius : 0);
            compare(sessionFrame.menu.background.radius, rounded ? Style.popupPrimaryRadius : 0);
            compare(session.background.color.a, 1);
            compare(session.background.border.width, 0);
            compare(sessionFrame.color, sessionColor);
            items.forEach((item, i) => compare(bounds(item), geometry[i]));
            compare(toggle.value, true);
            compare(slider.value, 0.65);
            compare(clicks.count, 0);
            compare(moved.count, 0);
        }
    }
    function test_schema_default_and_reject_non_boolean() {
        compare(Settings.parse("{}").snapshot.appearance.roundedCorners, true);
        for (const value of ["false", 0, 1, null, [],
            {}
        ]) {
            const result = Settings.parse(JSON.stringify({
                appearance: {
                    roundedCorners: value
                }
            }));
            compare(result.error, "$.appearance.roundedCorners: expected boolean");
            compare(result.snapshot, undefined);
        }
    }
    function test_symbol_schema_default_enum_and_immutable_snapshot() {
        compare(Settings.parse("{}").snapshot.appearance.heavy, false);
        for (const symbol of ["mochiy", "dela"]) {
            const result = Settings.parse(JSON.stringify({
                appearance: {
                    harmonySymbol: symbol
                }
            }));
            compare(result.error, undefined);
            compare(result.snapshot.appearance.heavy, symbol === "dela");
            compare(result.snapshot.appearance.harmonySymbol, undefined);
            verify(Object.isFrozen(result.snapshot.appearance));
        }
        for (const value of ["brush", "Dela", "", 0, true, null, [],
            {}
        ]) {
            const result = Settings.parse(JSON.stringify({
                appearance: {
                    harmonySymbol: value
                }
            }));
            compare(result.error, "$.appearance.harmonySymbol: expected mochiy or dela");
            compare(result.snapshot, undefined);
        }
    }
    function test_heavy_boolean_overrides_legacy_and_rejects_invalid() {
        for (const heavy of [false, true]) {
            const result = Settings.parse(JSON.stringify({
                appearance: {
                    heavy: heavy,
                    harmonySymbol: "dela"
                }
            }));
            compare(result.snapshot.appearance.heavy, heavy);
            verify(Object.isFrozen(result.snapshot.appearance));
        }
        for (const heavy of ["false", "true", 0, 1, null, [],
            {}
        ]) {
            const result = Settings.parse(JSON.stringify({
                appearance: {
                    heavy: heavy
                }
            }));
            compare(result.error, "$.appearance.heavy: expected boolean");
            compare(result.snapshot, undefined);
        }
    }
}
