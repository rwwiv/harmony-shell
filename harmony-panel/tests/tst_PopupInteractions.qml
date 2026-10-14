import ".." as Panel
import "../components" as Shared
import "../components/PanelStyle.js" as Style
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest

Item {
    id: fixture

    property int escapes: 0

    width: 400
    height: 600
    Keys.onEscapePressed: escapes++

    Component {
        id: frameComponent

        Shared.PanelPopupFrame {
            width: 360
            height: implicitHeight

            contentComponent: Panel.AudioMenu {
                available: true
                volume: 0.5
                devices: [
                    {
                        "id": 1,
                        "name": "Speakers",
                        "selected": true
                    },
                    {
                        "id": 2,
                        "name": "Headphones",
                        "selected": false
                    },
                    {
                        "id": 3,
                        "name": "HDMI",
                        "selected": false
                    }
                ]
            }
        }
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    Component {
        id: audio

        Panel.AudioMenu {}
    }

    Component {
        id: battery

        Panel.BatteryMenu {}
    }

    Component {
        id: network

        Panel.NetworkMenu {}
    }

    Component {
        id: bluetooth

        Panel.BluetoothMenu {}
    }

    Component {
        id: vpn

        Panel.VpnMenu {}
    }

    TestCase {
        function audioSelector(menu) {
            const selector = findChild(menu, "deviceSelector");
            verify(selector !== null, "Audio's device field uses PopupSelector");
            return selector;
        }

        function subjectError(menu, name) {
            const error = findChild(menu, name + "Message");
            verify(error !== null, name + " is the subject error object's name");
            return error;
        }

        function test_terminal_navigation_dispatches_once_data() {
            const cases = [];
            for (const input of ["pointer", "space", "return"]) {
                for (const panel of [
                    {
                        tag: "audio",
                        component: audio,
                        overflow: "audioOverflow",
                        action: "mixerButton",
                        signal: "mixerRequested"
                    },
                    {
                        tag: "bluetooth",
                        component: bluetooth,
                        overflow: "bluetoothOverflow",
                        action: "detailsAction",
                        signal: "actionRequested"
                    },
                    {
                        tag: "network",
                        component: network,
                        overflow: "networkOverflow",
                        action: "advancedAction",
                        signal: "actionRequested"
                    }
                ])
                    cases.push(Object.assign({}, panel, {
                        tag: panel.tag + "-" + input,
                        input: input
                    }));
            }
            return cases;
        }

        function test_terminal_navigation_dispatches_once(data) {
            const menu = createTemporaryObject(data.component, fixture, {
                animationsEnabled: false
            });
            const overflow = findChild(menu, data.overflow);
            verify(overflow !== null);
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: menu,
                signalName: data.signal
            });
            verify(waitForRendering(menu));
            for (let activation = 1; activation <= 2; activation++) {
                menu.reset();
                // Network's host owns focus restoration after viewChanged.
                if (data.component === network)
                    menu.forceActiveFocus();
                verify(menu.activeFocus);
                keyClick(Qt.Key_Space);
                compare(spy.count, activation - 1);
                overflow.forceActiveFocus(Qt.TabFocusReason);
                keyClick(Qt.Key_Return);
                tryCompare(overflow, "opened", true);
                const action = findChild(overflow.menuContent, data.action);
                verify(action !== null);
                verify(action.height >= Style.popupCommandHeight);
                if (data.input === "pointer") {
                    const center = action.background.mapToItem(action, action.background.width / 2, action.background.height / 2);
                    mouseClick(action, center.x, center.y);
                    verify(!action.visualFocus);
                } else {
                    action.forceActiveFocus(Qt.TabFocusReason);
                    keyClick(data.input === "space" ? Qt.Key_Space : Qt.Key_Return);
                }
                compare(spy.count, activation);
                verify(!overflow.opened, "handoff leaves the menu closed");
            }
        }

        function test_dropdown_keyboard_outside_selection_and_errors() {
            const frame = createTemporaryObject(frameComponent, fixture);
            const menu = frame.menu;
            const selector = audioSelector(menu);
            const dropdown = menu.deviceDropdown;
            const button = selector.field;
            const list = selector.choiceList;
            const spy = createTemporaryObject(spyComponent, fixture, {
                "target": menu,
                "signalName": "deviceRequested"
            });
            verify(waitForRendering(frame));
            const height = frame.height;
            const baseHeight = menu.implicitHeight;
            button.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Space);
            tryCompare(dropdown, "opened", true);
            compare(dropdown.popupType, Controls.Popup.Item);
            compare(frame.height, height);
            compare(menu.implicitHeight, baseHeight);
            compare(frame.dropdownSurface, dropdown.surface);
            const surfaceTop = dropdown.background.mapToItem(frame, 0, 0).y;
            fuzzyCompare(surfaceTop, button.mapToItem(frame, 0, button.height).y + Style.smallSpacing, 0.5);
            // Item-only dropdown can cross the frame edge without being clipped.
            frame.height = surfaceTop + dropdown.height / 2;
            verify(waitForRendering(frame));
            verify(dropdown.background.mapToItem(frame, 0, dropdown.height).y > frame.height);
            compare(dropdown.height, 124);
            frame.height = height;
            const escapes = fixture.escapes;
            keyClick(Qt.Key_Escape);
            verify(!dropdown.visible);
            verify(button.activeFocus);
            compare(fixture.escapes, escapes);
            keyClick(Qt.Key_Escape);
            compare(fixture.escapes, escapes + 1);
            mouseClick(button);
            tryCompare(dropdown, "opened", true);
            // Trigger toggles without the outside-press handler reopening it.
            mouseClick(button);
            verify(!dropdown.visible);
            mouseClick(button);
            tryCompare(dropdown, "opened", true);
            mouseClick(frame, 3, 3);
            verify(!dropdown.visible);
            compare(spy.count, 0);
            mouseClick(button);
            tryCompare(dropdown, "opened", true);
            keyClick(Qt.Key_Down);
            compare(list.currentIndex, 1);
            keyClick(Qt.Key_Tab);
            compare(list.currentIndex, 2);
            keyClick(Qt.Key_Backtab);
            compare(list.currentIndex, 1);
            keyClick(Qt.Key_Return);
            compare(spy.count, 1);
            compare(spy.signalArguments[0][0], 2);
            verify(!dropdown.visible);
            compare(frame.height, height);
            verify(button.activeFocus);
            verify(menu.devices[0].selected, "request must not optimistically update observed selection");
            menu.pendingDevice = 2;
            compare(selector.pending, true);
            wait(Style.pendingDelay / 2);
            verify(!selector.waitingMark.visible);
            tryCompare(selector.waitingMark, "visible", true, Style.pendingDelay * 2);
            compare(button.Accessible.description, "Pending");
            menu.pendingDevice = -1;
            verify(button.activeFocus);
            menu.deviceError = "Device switch was not confirmed";
            const error = subjectError(menu, "deviceError");
            verify(error.visible && error.readOnly && error.selectByMouse);
            compare(error.text, menu.deviceError);
            menu.reset();
            compare(error.text, menu.deviceError);
        }

        function test_headers_and_mute_states_data() {
            return [
                {
                    "tag": "output",
                    "component": audio,
                    "props": {
                        "available": true,
                        "devices": [
                            {
                                "id": 1,
                                "name": "Speakers",
                                "selected": true
                            }
                        ]
                    },
                    "title": "Volume"
                },
                {
                    "tag": "input",
                    "component": audio,
                    "props": {
                        "microphone": true,
                        "available": true,
                        "devices": [
                            {
                                "id": 1,
                                "name": "Microphone",
                                "selected": true
                            }
                        ]
                    },
                    "title": "Microphone"
                },
                {
                    "tag": "battery",
                    "component": battery,
                    "props": {
                        "lines": ["50% · Charging"]
                    },
                    "title": "50% · Charging"
                },
                {
                    "tag": "network",
                    "component": network,
                    "props": {},
                    "title": "Network"
                },
                {
                    "tag": "bluetooth",
                    "component": bluetooth,
                    "props": {},
                    "title": "Bluetooth"
                },
                {
                    "tag": "vpn",
                    "component": vpn,
                    "props": {},
                    "title": "Tailscale"
                }
            ];
        }

        function test_headers_and_mute_states(data) {
            const menu = createTemporaryObject(data.component, fixture, data.props);
            if (data.tag === "network") {
                verify(waitForRendering(menu));
                compare(menu.connections.length, 0);
                const power = findChild(menu, "wifiPower");
                verify(!power.enabled);
                compare(power.Accessible.description, "Unknown");
                compare(findChild(menu, "adapterChoice"), null);
                verify(findChild(menu, "networkOverflow").visible);
                compare(menu.iconProfile, "ripple");
                return;
            }
            const header = findChild(menu, "popupHeader");
            verify(waitForRendering(menu));
            verify(header.loadedIcon !== null);
            compare(header.title, data.title);
            if (data.tag === "battery")
                compare(header.subtitle, "");
            compare(header.iconSlotSize, 26);
            const reviewed = data.component === audio || data.component === battery || data.component === bluetooth || data.component === vpn;
            compare(header.iconSize, 26);
            compare(header.leftPadding, 0);
            compare(header.rightPadding, reviewed ? 0 : 12);
            const slot = findChild(header, "headerIconSlot");
            compare(slot.mapToItem(menu, 0, 0).x, 0);
            const ink = header.iconOpticalBounds;
            const inkLeft = header.loadedIcon.mapToItem(menu, ink.x, ink.y).x;
            const inkRight = header.loadedIcon.mapToItem(menu, ink.x + ink.width, ink.y).x;
            fuzzyCompare(inkLeft, 0, 0.01);
            fuzzyCompare(header.titleLabel.mapToItem(menu, 0, 0).x - inkRight, header.iconOpticalGap, 0.01);
            verify(header.height >= 32);
            compare(menu.iconProfile, "ripple");
            {
                const icon = header.loadedIcon;
                const bounds = icon.mapToItem(header, 0, 0, icon.width, icon.height);
                fuzzyCompare(Math.max(bounds.width, bounds.height), header.iconSize, 0.01);
                fuzzyCompare(bounds.width / bounds.height, icon.implicitWidth / icon.implicitHeight, 0.01);
            }
            if (data.component !== audio)
                return;

            const mute = findChild(menu, "muteButton");
            mouseMove(fixture, 395, 595);
            for (const muted of [false, true]) {
                menu.muted = muted;
                menu.forceActiveFocus();
                tryCompare(mute.background, "color", "#00000000");
                compare(mute.Accessible.name, "Mute");
                compare(mute.Accessible.pressed, muted);
                compare(mute.Accessible.checkable, false);
                compare(mute.Accessible.checked, false);
                compare(header.subtitle, "");
                compare(header.loadedIcon.muted, muted);
                mouseMove(mute, mute.width / 2, mute.height / 2);
                tryCompare(mute, "hovered", true);
                tryCompare(mute.background, "color", "#00000000");
                // Compare rendered 8-bit ink, not QColor's extended RGB representation.
                tryVerify(() => String(mute.label.color) === String(Shared.PopupStyle.quietHoverText));
                mouseMove(fixture, 395, 595);
                mute.forceActiveFocus(Qt.TabFocusReason);
                tryCompare(mute.background, "color", Shared.PopupStyle.quietFocus);
            }
        }

        name: "PopupInteractions"
        when: windowShown
    }
}
