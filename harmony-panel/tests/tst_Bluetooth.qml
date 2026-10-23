import ".."
import "../Bluetooth.js" as BluetoothView
import QtQuick
import QtTest

Rectangle {
    id: fixture
    color: "black"

    width: 400
    height: 600

    Component {
        id: buttonComponent

        BluetoothButton {}
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    TestCase {
        function test_custom_power_states_keep_full_foreground_brightness() {
            const button = createTemporaryObject(buttonComponent, fixture, {
                iconProfile: "ripple"
            });
            let enabledImage = null;
            for (const state of ["on", "off", "blocked"]) {
                button.snapshot = snapshot(state);
                // Off and blocked deliberately share artwork, so changing state
                // need not schedule another render frame.
                wait(30);
                const image = grabImage(button);
                let peak = 0;
                for (let y = 0; y < image.height; y++)
                    for (let x = 0; x < image.width; x++)
                        peak = Math.max(peak, image.red(x, y));
                verify(peak >= 220, state + " must not dim the Bluetooth icon");
                const artwork = grabImage(button.loadedContent);
                if (state === "on")
                    enabledImage = artwork;
                else {
                    let added = 0;
                    for (let y = 0; y < artwork.height; y++)
                        for (let x = 0; x < artwork.width; x++)
                            if (artwork.red(x, y) > enabledImage.red(x, y) + 50)
                                added++;
                    verify(added > 4, state + " must draw the slash");
                }
            }
        }

        function snapshot(state, devices) {
            return {
                "adapters": [
                    {
                        "name": "Controller",
                        "state": state,
                        "devices": devices || []
                    }
                ]
            };
        }

        function test_power_states_data() {
            return [
                {
                    "tag": "no observation",
                    "input": null,
                    "power": "unavailable",
                    "status": "Bluetooth unavailable",
                    "glyph": "?"
                },
                {
                    "tag": "empty model ambiguous",
                    "input": {
                        "adapters": []
                    },
                    "power": "unavailable",
                    "status": "Bluetooth unavailable",
                    "glyph": "?"
                },
                {
                    "tag": "off",
                    "input": snapshot("off"),
                    "power": "off",
                    "status": "Bluetooth off",
                    "glyph": "󰂲"
                },
                {
                    "tag": "blocked",
                    "input": snapshot("blocked"),
                    "power": "blocked",
                    "status": "Bluetooth blocked",
                    "glyph": "󰂲"
                },
                {
                    "tag": "on idle",
                    "input": snapshot("on"),
                    "power": "on",
                    "status": "No devices connected",
                    "glyph": "󰂯"
                },
                {
                    "tag": "enabling",
                    "input": snapshot("enabling"),
                    "power": "enabling",
                    "status": "Bluetooth turning on…",
                    "glyph": "󰂯"
                },
                {
                    "tag": "disabling",
                    "input": snapshot("disabling"),
                    "power": "disabling",
                    "status": "Bluetooth turning off…",
                    "glyph": "󰂯"
                },
                {
                    "tag": "unknown",
                    "input": snapshot("future"),
                    "power": "unknown",
                    "status": "Bluetooth unavailable",
                    "glyph": "?"
                }
            ];
        }

        function test_power_states(data) {
            const view = BluetoothView.view(data.input);
            compare(view.power, data.power);
            compare(view.status, data.status);
            compare(BluetoothView.glyph(view), data.glyph);
        }

        function test_device_names_batteries_and_transitions() {
            const view = BluetoothView.view(snapshot("on", [
                {
                    "name": "Head\n phones",
                    "state": "connected",
                    "batteryAvailable": true,
                    "battery": 0
                },
                {
                    "name": "Mouse",
                    "state": "connected",
                    "batteryAvailable": true,
                    "battery": 0.756
                },
                {
                    "address": "AA:BB",
                    "state": "connecting",
                    "batteryAvailable": false,
                    "battery": 0.5
                },
                {
                    "name": "Keyboard",
                    "state": "disconnecting",
                    "batteryAvailable": true,
                    "battery": 2
                },
                {
                    "name": "Remembered",
                    "state": "disconnected"
                }
            ]));
            compare(view.devices.length, 4);
            compare(view.devices[0].status, "Connected · 0%");
            compare(view.devices[1].battery, 76);
            compare(view.devices[2].name, "AA:BB");
            compare(view.devices[2].status, "Connecting…");
            compare(view.devices[3].status, "Disconnecting…");
            compare(view.status, "2 devices connected");
            compare(BluetoothView.glyph(view), "󰂱");
            verify(!view.summary.includes("\n"));
            verify(!view.summary.includes("Remembered"));
            verify(view.summary.includes("Head phones 0%"));
            for (const value of [null, undefined, NaN, Infinity, -0.1, 1.1, "0.5"])
                compare(BluetoothView.batteryPercent({
                    "batteryAvailable": true,
                    "battery": value
                }), null);
        }

        function test_all_adapters_and_power_loss() {
            const input = snapshot("off", [
                {
                    "name": "Stale",
                    "state": "connected"
                }
            ]);
            input.adapters.push({
                "name": "USB",
                "state": "on",
                "devices": [
                    {
                        "name": "Mouse",
                        "state": "connected"
                    }
                ]
            });
            const view = BluetoothView.view(input);
            compare(view.devices.length, 1);
            compare(view.devices[0].name, "Mouse");
            compare(view.adapterLines.length, 2);
            compare(view.power, "on");
            input.adapters[1].state = "off";
            compare(BluetoothView.view(input).devices.length, 0);
            compare(BluetoothView.view(input).connected, false);
        }

        function test_popup_requires_explicit_action_and_resets_focus() {
            const button = createTemporaryObject(buttonComponent, fixture, {
                "snapshot": snapshot("on", [
                    {
                        "name": "<b>" + "Long name ".repeat(25),
                        "state": "connected"
                    }
                ])
            });
            const spy = createTemporaryObject(spyComponent, fixture, {
                "target": button,
                "signalName": "actionRequested"
            });
            compare(button.view.devices.length, 1, JSON.stringify(button.snapshot));
            const menu = createTemporaryObject(button.menuComponent, fixture);
            compare(button.implicitWidth, button.opticalBounds.width + 22);
            compare(menu.implicitWidth, 328);
            compare(spy.count, 0);
            menu.reset();
            tryCompare(menu, "activeFocus", true);
            const list = findChild(menu, "bluetoothReadings");
            compare(list.x, 0);
            compare(list.width, 328);
            const row = findChild(menu, "bluetoothReading-" + button.view.devices[0].name);
            verify(row !== null);
            compare(row.text, button.view.devices[0].name);
            compare(row.statusText, button.view.devices[0].status);
            compare(row.lane, "none");
            verify(button.hint.length < button.view.summary.length);
            button.secondaryRequested();
            compare(spy.count, 0);
            keyClick(Qt.Key_Space);
            compare(spy.count, 0, "reset must not arm a potentially offscreen action");
            menu.overflow.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Space);
            tryVerify(() => findChild(menu.overflow.menuContent, "detailsAction") !== null);
            const action = findChild(menu.overflow.menuContent, "detailsAction");
            verify(action.height >= 40);
            compare(action.height, action.background.height + 2 * action.paintInsetY);
            compare(action.text, "Bluetooth settings");
            tryCompare(action, "activeFocus", true);
            keyClick(Qt.Key_Space);
            compare(spy.count, 1);
            compare(spy.signalArguments[0][0], ["launch-bluetooth"]);
            verify(!menu.dropdownSurface);
            button.errorText = "Launcher failed";
            button.failure = "exit";
            compare(findChild(menu, "bluetoothHandoffError").text, "Bluetooth settings exited with an error.");
            button.snapshot = null;
            compare(menu.bluetoothState.status, "Bluetooth unavailable");
            compare(menu.bluetoothState.devices.length, 0);
        }

        function test_profiles_keep_fixed_geometry() {
            const button = createTemporaryObject(buttonComponent, fixture, {
                "snapshot": snapshot("on")
            });
            for (const profile of ["waybar", "ripple"]) {
                button.iconProfile = profile;
                compare(button.loadedContent.implicitWidth, 20);
                compare(button.loadedContent.implicitHeight, 18);
                compare(button.loadedContent.custom, profile === "ripple");
                compare(button.implicitWidth, button.opticalBounds.width + 22);
            }
        }

        name: "Bluetooth"
        when: windowShown
    }
}
