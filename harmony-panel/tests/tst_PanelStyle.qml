import ".." as Panel
import "../Settings.js" as Settings
import "../components" as Shared
import "../components/PanelStyle.js" as Style
import "../components/PopupPalette.js" as PopupPalette
import QtQuick
import QtTest

Rectangle {
    id: fixture

    width: 420
    height: 768

    Component {
        id: sessionComponent

        Panel.SessionActionRow {
            animationsEnabled: false // Palette assertions are independent of motion.
            text: "Control"
            width: 200
        }
    }

    Component {
        id: tileComponent

        Panel.ControlsTile {
            animationsEnabled: false
            text: "Control"
            width: 200
            modeEnabled: false
        }
    }

    Component {
        id: buttonComponent

        Shared.PopupActionRow {
            animationsEnabled: false
            text: "Control"
            width: 200
        }
    }

    Component {
        id: sliderComponent

        Shared.VolumeSlider {
            width: 200
            height: 40
        }
    }

    Component {
        id: audioComponent

        Panel.AudioMenu {}
    }

    Component {
        id: batteryComponent

        Panel.BatteryMenu {}
    }

    Component {
        id: networkComponent

        Panel.NetworkMenu {}
    }

    Component {
        id: bluetoothComponent

        Panel.BluetoothMenu {}
    }

    Component {
        id: vpnComponent

        Panel.VpnMenu {}
    }

    TestCase {
        function init() {
            Shared.PopupStyle.palette = PopupPalette.defaults();
        }

        function cleanup() {
            Shared.PopupStyle.palette = PopupPalette.defaults();
        }

        function test_live_palette_updates_existing_button_states() {
            const action = createTemporaryObject(buttonComponent, fixture);
            const session = createTemporaryObject(sessionComponent, fixture, {
                "y": 100
            });
            const tile = createTemporaryObject(tileComponent, fixture, {
                "y": 200
            });
            const palette = Settings.parse(JSON.stringify({
                "appearance": {
                    "popup": {
                        "accent": {
                            "enabled": false
                        },
                        "button": {
                            "normal": "#123456",
                            "hover": "#234567",
                            "focus": "#345678",
                            "pressed": "#456789",
                            "disabled": "#56789a",
                            "opacity": 0.4
                        }
                    }
                }
            }));
            verify(!palette.error);
            Shared.PopupStyle.palette = palette.snapshot.appearance.popup;
            for (const button of [action, session, tile]) {
                for (const state of ["normal", "hover", "focus", "pressed", "disabled"]) {
                    mouseMove(fixture, 410, 750);
                    fixture.forceActiveFocus();
                    button.enabled = state !== "disabled";
                    button.down = state === "pressed";
                    if (state === "hover") {
                        mouseMove(button, 20, 20);
                        tryCompare(button, "hovered", true);
                    }
                    if (state === "focus")
                        button.forceActiveFocus(Qt.TabFocusReason);

                    const base = Qt.color(palette.snapshot.appearance.popup.button[state]);
                    // Shared actions use an opaque-enough keyboard fill. The
                    // Controls tile still has its separate inverse treatment.
                    const alpha = button === session ? 1 : state === "focus" && button !== tile ? 0.8 : 0.4;
                    compare(button.background.color, Qt.rgba(base.r, base.g, base.b, alpha));
                    compare(button.opacity, 1);
                }
            }
            session.enabled = true;
            session.down = false;
            compare(Shared.PopupStyle.buttonFillOpacity, 0.4);
            compare(session.background.color, "#123456");
            Shared.PopupStyle.palette = PopupPalette.defaults();
            compare(session.background.color, Shared.PopupStyle.buttonFill);
            compare(Shared.PopupStyle.palette.button.normal, "#34312E");
            verify(!Qt.colorEqual(Shared.PopupStyle.buttonFocus, Shared.PopupStyle.buttonFill));
            verify(!Qt.colorEqual(Shared.PopupStyle.buttonFocus, Shared.PopupStyle.buttonHover));
        }

        function test_exact_session_palette_data() {
            const rows = [];
            for (const backdrop of ["#080808", "#eeeeee"]) {
                for (const state of ["normal", "hover", "pressed", "focus", "disabled"])
                    rows.push({
                        "tag": backdrop + state,
                        "backdrop": backdrop,
                        "state": state
                    });
            }
            return rows;
        }

        function test_exact_session_palette(data) {
            const neutralPalette = JSON.parse(JSON.stringify(PopupPalette.defaults()));
            neutralPalette.accent.enabled = false;
            Shared.PopupStyle.palette = neutralPalette;
            fixture.color = data.backdrop;
            const colors = {
                "normal": "#34312E",
                "hover": "#3E3B37",
                "pressed": "#48443F",
                "focus": "#413D39",
                "disabled": "#2A2725"
            };
            compare(Shared.PopupStyle.palette.button[data.state], colors[data.state]);
            compare(Shared.PopupStyle.foreground, Qt.color("#D1D4D1"));
            compare(Shared.PopupStyle.disabledText, Qt.color("#888F94"));
            const base = Qt.color(colors[data.state]);
            const expected = base;
            const buttons = [createTemporaryObject(sessionComponent, fixture), createTemporaryObject(buttonComponent, fixture, {
                    "x": 210
                }), createTemporaryObject(tileComponent, fixture, {
                    "y": 100,
                    "accentEnabled": true
                })];
            let reference = null;
            for (const button of buttons) {
                mouseMove(fixture, 350, 750);
                fixture.forceActiveFocus();
                button.enabled = data.state !== "disabled";
                if (data.state === "hover") {
                    mouseMove(button, 20, 20);
                    tryCompare(button, "hovered", true);
                }
                if (data.state === "focus")
                    button.forceActiveFocus(Qt.TabFocusReason);

                button.down = data.state === "pressed";
                compare(button.background.color, expected);
                compare(button.background.border.width, button === buttons[0] ? 0 : 1);
                compare(button.background.border.color.a, 1);
                compare(button.background.border.color, data.state === "focus" && button === buttons[1] ? Shared.PopupStyle.foreground : Qt.tint(expected, Style.buttonEdge));
                compare(button.opacity, 1);
                const label = button === buttons[2] ? findChild(button, "toggleLabel") : button.label;
                compare(label.opacity, 1);
                compare(label.color.a, 1);
                compare(label.color, data.state === "disabled" && button !== buttons[2] ? Shared.PopupStyle.disabledText : Shared.PopupStyle.foreground);
                if (data.state !== "disabled")
                    verify(contrast(label.color, expected) >= 4.5, "enabled text contrast remains at least 4.5:1 in " + data.state);

                // An unchanged resting button need not schedule another frame.
                wait(20);
                const image = grabImage(button);
                // Sample clear trailing paint beyond every rounded corner and label.
                const pixel = [image.red(button.width - 12, 12), image.green(button.width - 12, 12), image.blue(button.width - 12, 12)];
                if (reference !== null)
                    compare(pixel, reference, "session/shared/tile rendered fill matches on " + data.backdrop);

                reference = pixel;
                fuzzyCompare(pixel[0], 255 * base.r, 2);
                fuzzyCompare(pixel[1], 255 * base.g, 2);
                fuzzyCompare(pixel[2], 255 * base.b, 2);
                const edge = data.state === "focus" && button === buttons[1] ? Shared.PopupStyle.foreground : Qt.color("#ffffff");
                const alpha = button === buttons[0] ? 0 : data.state === "focus" && button === buttons[1] ? 1 : 0.08;
                fuzzyCompare(image.red(0, 12), 255 * (edge.r * alpha + base.r * (1 - alpha)), 2);
                fuzzyCompare(image.green(0, 12), 255 * (edge.g * alpha + base.g * (1 - alpha)), 2);
                fuzzyCompare(image.blue(0, 12), 255 * (edge.b * alpha + base.b * (1 - alpha)), 2);
            }
        }

        function test_inverse_tile_and_quiet_disclosures() {
            const neutralPalette = JSON.parse(JSON.stringify(PopupPalette.defaults()));
            neutralPalette.accent.enabled = false;
            Shared.PopupStyle.palette = neutralPalette;
            const tile = createTemporaryObject(tileComponent, fixture, {
                "modeEnabled": true,
                "accentEnabled": true
            });
            compare(Shared.PopupStyle.accentEnabled, false);
            compare(tile.background.color, Shared.PopupStyle.foreground);
            compare(tile.foregroundColor, Qt.color(Shared.PopupStyle.palette.surface.color));
            verify(!Qt.colorEqual(tile.background.color, Shared.PopupStyle.buttonFill));
            verify(contrast(tile.foregroundColor, tile.background.color) >= 4.5);
            tile.forceActiveFocus(Qt.TabFocusReason);
            compare(tile.background.border.width, 1);
            compare(tile.background.color.a, 1);
            mouseMove(tile, 20, 20);
            tryCompare(tile, "hovered", true);
            compare(tile.background.color, Shared.PopupStyle.foreground);
            compare(tile.background.children[0].children[0].opacity, 0.12);
            tile.down = true;
            compare(tile.background.color, Shared.PopupStyle.foreground);
            compare(tile.background.children[0].children[0].opacity, 0.18);
            tile.down = false;
            mouseMove(fixture, 410, 750);
            fixture.forceActiveFocus();
            const customized = Settings.parse(JSON.stringify({
                "appearance": {
                    "popup": {
                        "text": {
                            "foreground": "#C4CACF"
                        },
                        "accent": {
                            "enabled": true,
                            "color": "#B77E64",
                            "foreground": "#1C1917"
                        }
                    }
                }
            }));
            verify(!customized.error);
            Shared.PopupStyle.palette = customized.snapshot.appearance.popup;
            compare(tile.background.color, Qt.color("#B77E64"));
            compare(tile.foregroundColor, Qt.color("#1C1917"));
            Shared.PopupStyle.palette = neutralPalette;
            compare(tile.background.color, Shared.PopupStyle.foreground);
            const audio = createTemporaryObject(audioComponent, fixture, {
                "available": true,
                "y": 200
            });
            const mute = findChild(audio, "muteButton");
            mouseMove(fixture, 410, 750);
            fixture.forceActiveFocus();
            compare(mute.background.color.a, 0);
            compare(mute.background.border.width, 0);
            audio.available = false;
            compare(mute.background.color.a, 0);
            compare(mute.background.border.width, 0);
            for (const props of [
                {
                    "compact": true
                },
                {
                    "grouped": true
                }
            ]) {
                const button = createTemporaryObject(buttonComponent, fixture, props);
                mouseMove(fixture, 350, 750);
                fixture.forceActiveFocus();
                compare(button.background.color.a, 0);
                compare(button.background.border.width, 0);
                button.enabled = false;
                compare(button.background.color.a, 0);
                compare(button.background.border.width, 0);
                button.enabled = true;
                button.forceActiveFocus(Qt.TabFocusReason);
                compare(button.background.color, Shared.PopupStyle.quietFocus);
                compare(button.background.border.width, 1);
            }
        }

        function contrast(first, second) {
            function luminance(color) {
                function linear(channel) {
                    return channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4);
                }

                return 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b);
            }

            const a = luminance(first);
            const b = luminance(second);
            return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
        }

        function test_button_states_and_keyboard_data() {
            return [
                {
                    "tag": "action",
                    "disclosure": false
                },
                {
                    "tag": "disclosure",
                    "disclosure": true
                }
            ];
        }

        function test_button_states_and_keyboard(data) {
            const button = createTemporaryObject(buttonComponent, fixture, {
                "disclosure": data.disclosure
            });
            mouseMove(fixture, 350, 750);
            fixture.forceActiveFocus();
            compare(button.height, 36);
            compare(button.font.pixelSize, 15);
            compare(button.label.font.pixelSize, 15);
            compare(button.background.color, Shared.PopupStyle.buttonFill);
            compare(button.background.border.width, 1);
            compare(button.background.radius, Style.popupInnerRadius * Shared.PopupStyle.cornerScale);
            mouseMove(button, 20, 20);
            tryCompare(button, "hovered", true);
            compare(button.background.color, Shared.PopupStyle.buttonHover);
            mousePress(button, 20, 20);
            verify(button.down);
            compare(button.background.color, Shared.PopupStyle.buttonPressed);
            mouseRelease(button, 20, 20);
            mouseMove(fixture, 350, 750);
            tryCompare(button, "hovered", false);
            verify(!button.visualFocus, "mouse focus must not leave keyboard chrome");
            compare(button.background.color, Shared.PopupStyle.buttonFill);
            fixture.forceActiveFocus();
            button.forceActiveFocus(Qt.TabFocusReason);
            verify(button.activeFocus);
            compare(button.background.color, Shared.PopupStyle.buttonFocus);
            keyPress(Qt.Key_Space);
            verify(button.down);
            compare(button.background.color, Shared.PopupStyle.buttonPressed);
            compare(button.background.border.width, 1);
            keyRelease(Qt.Key_Space);
            button.enabled = false;
            compare(button.background.color, Shared.PopupStyle.disabledFill);
            compare(button.label.color, Shared.PopupStyle.disabledText);
            verify(!Qt.colorEqual(Shared.PopupStyle.buttonFill, Shared.PopupStyle.buttonHover));
            verify(!Qt.colorEqual(Shared.PopupStyle.buttonHover, Shared.PopupStyle.buttonPressed));
            verify(!Qt.colorEqual(Shared.PopupStyle.buttonFocus, Shared.PopupStyle.buttonFill));
            verify(!Qt.colorEqual(Shared.PopupStyle.buttonFocus, Shared.PopupStyle.buttonHover));
        }

        function test_default_is_quiet() {
            const button = createTemporaryObject(buttonComponent, fixture);
            verify(button.flat);
        }

        function test_slider_focus_is_borderless_data() {
            return [
                {
                    "tag": "square",
                    "appearance": "square"
                },
                {
                    "tag": "filled",
                    "appearance": "filled"
                }
            ];
        }

        function test_slider_focus_is_borderless(data) {
            const slider = createTemporaryObject(sliderComponent, fixture, {
                "appearance": data.appearance
            });
            compare(slider.leftPadding, 0);
            compare(slider.rightPadding, 0);
            slider.forceActiveFocus(Qt.TabFocusReason);
            verify(slider.visualFocus);
            compare(slider.fillColor, Shared.PopupStyle.foreground);
            verify(findChild(slider, "popupFocusRing").visible);
            compare(slider.background.border.width, 0);
            compare(slider.handle.border.width, 0);
            compare(slider.background.radius, 0);
            compare(slider.handle.radius, 0);
            // Focus remains visible even at zero volume with no fill or thumb.
            slider.value = 0;
            compare(slider.background.color, Shared.PopupStyle.buttonFocus);
            slider.value = 1;
            fuzzyCompare(slider.handle.x + slider.handle.width, slider.width, 0.5);
        }

        function test_tab_focus_and_activation() {
            const first = createTemporaryObject(buttonComponent, fixture);
            const second = createTemporaryObject(buttonComponent, fixture, {
                "y": 52
            });
            first.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Tab);
            verify(second.activeFocus);
            compare(second.background.color, Shared.PopupStyle.buttonFocus);
            keyClick(Qt.Key_Backtab);
            verify(first.activeFocus);
            compare(first.background.color, Shared.PopupStyle.buttonFocus);
            compare(first.background.border.width, 1);
        }

        function test_popup_buttons_keep_shared_chrome() {
            const cases = [[audioComponent,
                    {
                        "available": true,
                        "devices": [
                            {
                                "id": 1,
                                "name": "Output",
                                "selected": true
                            }
                        ],
                        "advancedExpanded": true
                    },
                    ["deviceButton", "device-1", "muteButton", "advancedButton", "mixerButton"]], [batteryComponent,
                    {
                        "profiles": ["balanced"],
                        "activeProfile": "balanced"
                    },
                    ["profile-balanced"]], [networkComponent,
                    {},
                    ["advancedAction"]], [bluetoothComponent,
                    {},
                    ["detailsAction"]], [vpnComponent,
                    {},
                    ["exitNodeChooser"]]];
            mouseMove(fixture, 350, 750);
            for (const entry of cases) {
                const menu = createTemporaryObject(entry[0], fixture, entry[1]);
                verify(waitForRendering(menu));
                for (const name of entry[2]) {
                    let button;
                    if (name === "device-1" || name === "profile-balanced") {
                        const selector = findChild(menu, name === "device-1" ? "deviceSelector" : "powerModeSelector");
                        selector.field.click();
                        tryVerify(() => selector.choiceList.itemAtIndex(0) !== null);
                        button = selector.choiceList.itemAtIndex(0);
                    } else if (["mixerButton", "advancedAction", "detailsAction"].includes(name)) {
                        const overflow = findChild(menu, entry[0] === audioComponent ? "audioOverflow" : entry[0] === networkComponent ? "networkOverflow" : "bluetoothOverflow");
                        overflow.click();
                        tryCompare(overflow, "opened", true);
                        button = findChild(overflow.menuContent, name);
                    } else {
                        button = findChild(menu, name);
                    }
                    verify(button !== null, name);
                    if (name === "exitNodeChooser") {
                        compare(button.field.height, Style.popupCommandHeight);
                        compare(button.field.font.pixelSize, Style.contentSize);
                        compare(button.field.leftPadding, Style.popupCommandInset);
                        compare(button.field.rightPadding, Style.popupDetailInset);
                        compare(button.field.background.border.width, 1);
                        compare(button.field.background.radius, Style.popupPrimaryRadius * button.cornerScale);
                        verify(!button.enabled, "no exit inventory cannot admit a selection");
                        continue;
                    }
                    if (name === "device-1" || name === "profile-balanced") {
                        compare(button.height, Style.popupChoiceRowHeight);
                        verify(button.selectionMarked);
                        compare(button.background.color, Shared.PopupStyle.selectedFill);
                        compare(button.leftPadding, 12);
                        compare(button.rightPadding, 12);
                        const selector = findChild(menu, name === "device-1" ? "deviceSelector" : "powerModeSelector");
                        selector.dropdown.close();
                        menu.forceActiveFocus();
                        continue;
                    }
                    if (name === "deviceButton") {
                        compare(button.height, Style.popupCommandHeight);
                        compare(button.font.pixelSize, Style.contentSize);
                        compare(button.background.color, Shared.PopupStyle.buttonFill);
                        compare(button.background.radius, Style.popupPrimaryRadius * Shared.PopupStyle.cornerScale);
                        continue;
                    }
                    if (button instanceof Shared.PopupCommand) {
                        verify(button.height >= 40, name);
                        compare(button.font.pixelSize, 15);
                        compare(button.leftPadding, button.flat ? 0 : 12);
                        compare(button.rightPadding, button.flat ? 0 : 12);
                        const separatorSpace = button instanceof Shared.PopupNavigation ? button.separatorSpace : 0;
                        compare(button.topPadding, 6 + separatorSpace);
                        compare(button.bottomPadding, 6);
                        compare(button.background.y, separatorSpace + (button.flat ? 4 : 0));
                        verify(button.height - separatorSpace >= 40, name + " navigation hit target");
                        compare(button.background.color, button.flat ? "#00000000" : button.enabled ? Shared.PopupStyle.buttonFill : Shared.PopupStyle.disabledFill, name);
                        compare(button.background.radius, 4);
                        continue;
                    }
                    compare(button.height, name === "muteButton" ? Style.popupTrailingActionWidth : button.compact ? 24 : 36, name);
                    compare(button.font.pixelSize, button.compact ? 13 : 15, name);
                    compare(button.flat, true, name);
                    compare(button.leftPadding, button.rightPadding, name + " balanced horizontal padding");
                    compare(button.leftPadding, name === "advancedButton" ? 0 : name === "muteButton" ? Style.smallSpacing : 12, name + " role inset");
                    compare(button.topPadding, button.bottomPadding, name + " balanced vertical padding");
                    compare(button.background.color, button.tonal ? Shared.PopupStyle.buttonFill : "#00000000", name);
                    compare(button.background.border.width, button.tonal ? 1 : 0, name);
                    compare(button.background.radius, name === "muteButton" || name === "advancedButton" || entry[0] === bluetoothComponent ? 4 : 0, name);
                }
                menu.destroy();
            }
        }

        name: "PanelStyle"
        when: windowShown
    }
}
