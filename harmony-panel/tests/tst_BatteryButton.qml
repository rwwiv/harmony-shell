import QtQuick
import QtTest
import ".."
import "../BatteryKernel.js" as Kernel

Rectangle {
    id: fixture
    color: "black"
    width: 320
    height: 240
    property int escapes: 0
    Keys.onEscapePressed: escapes++

    Component {
        id: buttonComponent
        BatteryButton {}
    }
    Component {
        id: spyComponent
        SignalSpy {}
    }

    Component {
        id: rowComponent
        Row {
            spacing: 0
            NetworkButton {
                objectName: "network"
            }
            AudioButtonView {
                objectName: "microphone"
                microphone: true
            }
            AudioButtonView {
                objectName: "volume"
            }
            BatteryButton {
                objectName: "battery"
            }
        }
    }

    FontMetrics {
        id: percentageMetrics
        font.family: "Dank Mono"
        font.pixelSize: 13
    }

    TestCase {
        name: "BatteryButton"
        when: windowShown

        function test_kernel_mapping_retains_bar_and_header_levels_data() {
            const rows = [];
            for (const profile of ["ripple", "waybar"])
                for (const percentage of [0, 0.5, 1, null])
                    for (const state of ["PendingCharge", "FullyCharged", "Charging", "Unknown"])
                        for (const kernelStatus of ["Not charging", "Full"])
                            rows.push({
                                tag: [profile, percentage, state, kernelStatus].join("-"),
                                profile: profile,
                                percentage: percentage,
                                state: state,
                                kernelStatus: kernelStatus
                            });
            return rows;
        }

        function test_kernel_mapping_retains_bar_and_header_levels(data) {
            const button = createTemporaryObject(buttonComponent, fixture, {
                iconProfile: data.profile
            });
            const menu = createTemporaryObject(button.menuComponent, fixture);
            const icon = findChild(button, "batteryIcon");
            const header = findChild(menu, "popupHeader");
            const geometry = [button.width, button.height, icon.width, icon.height, header.width, header.height];
            button.snapshot = {
                ready: true,
                present: true,
                percentage: data.percentage,
                state: data.state,
                onBattery: false,
                holdSnapshot: Kernel.snapshot([Kernel.supply("POWER_SUPPLY_TYPE=Battery\nPOWER_SUPPLY_STATUS=" + data.kernelStatus), Kernel.supply("POWER_SUPPLY_TYPE=Mains\nPOWER_SUPPLY_ONLINE=1")])
            };
            const available = data.percentage !== null;
            const hold = available && data.kernelStatus === "Not charging" && ["PendingCharge", "FullyCharged"].includes(data.state);
            compare(button.view.holding, hold);
            for (const artwork of [icon, header.loadedIcon]) {
                compare(artwork.holding, hold);
                compare(findChild(artwork, "batteryPlug").visible, data.profile === "ripple" && hold);
                compare(findChild(artwork, "batteryCharging").visible, data.profile === "ripple" && available && data.state === "Charging");
                compare(findChild(artwork, "batteryFill").width, 12 * (data.percentage || 0));
                compare(findChild(artwork, "batteryFill").visible, data.profile === "ripple" && available);
                compare(artwork.color, "#e0e0e0");
                if (hold)
                    compare(artwork.fillColor, "#e0e0e0");
            }
            compare([button.width, button.height, icon.width, icon.height, header.width, header.height], geometry);
            const label = findChild(button, "batteryPercentage");
            compare(label.text, available ? data.percentage * 100 + "%" : "?");
            compare(label.mapToItem(button, 0, 0).x - icon.mapToItem(button, icon.width, 0).x, 6);
            verify(waitForRendering(button));
        }

        function test_power_states_preserve_readings_and_header_geometry() {
            const button = createTemporaryObject(buttonComponent, fixture, {
                snapshot: {
                    ready: true,
                    present: true,
                    percentage: 0.37,
                    state: "Discharging",
                    onBattery: true,
                    rateWatts: 8.5
                }
            });
            const icon = findChild(button, "batteryIcon");
            const menu = createTemporaryObject(button.menuComponent, fixture);
            const header = findChild(menu, "popupHeader");
            const headerIcon = header.loadedIcon;
            for (const profile of ["ripple", "waybar"]) {
                button.iconProfile = profile;
                verify(waitForRendering(button));
                const geometry = [button.width, button.height, button.layoutBounds, header.width, header.height, headerIcon.width, headerIcon.height, headerIcon.scale];
                button.snapshot = {
                    ready: true,
                    present: true,
                    percentage: 0.37,
                    state: "Discharging",
                    onBattery: true,
                    rateWatts: 8.5
                };
                compare(icon.percentage, 37);
                compare(icon.charging, false);
                compare(icon.holding, false);
                compare(findChild(button, "batteryPercentage").text, "37%");
                compare(button.hint, "37% · Discharging");
                verify(icon.Accessible.ignored);
                verify(findChild(icon, "batteryPlug").Accessible.ignored);
                compare(menu.lines[1], "8.5 W · Discharging");
                compare(header.title, "37% · Discharging");
                compare(header.status, "");
                for (const state of [
                    {
                        ready: true,
                        present: true,
                        percentage: 0.37,
                        state: "Discharging",
                        onBattery: true
                    },
                    {
                        ready: true,
                        present: true,
                        percentage: 0.37,
                        state: "Discharging",
                        onBattery: false
                    },
                    {
                        ready: true,
                        present: true,
                        percentage: 0.8,
                        state: "PendingCharge",
                        onBattery: false,
                        holdSnapshot: {
                            known: true,
                            holding: true
                        }
                    },
                    {
                        ready: true,
                        present: true,
                        percentage: 1,
                        state: "FullyCharged",
                        onBattery: false,
                        holdSnapshot: {
                            known: true,
                            holding: true
                        }
                    },
                    {
                        ready: true,
                        present: true,
                        percentage: 0.8,
                        state: "PendingCharge",
                        onBattery: true
                    },
                    {
                        ready: true,
                        present: true,
                        percentage: 0.8,
                        state: "PendingCharge"
                    },
                    {
                        ready: true,
                        present: true,
                        percentage: null,
                        state: "PendingCharge",
                        onBattery: false
                    },
                    {
                        ready: true,
                        present: true,
                        percentage: 0.8,
                        state: "Unknown",
                        onBattery: false
                    },
                    {
                        ready: true,
                        present: true,
                        percentage: 0.5,
                        state: "Charging",
                        onBattery: false
                    },
                    {
                        ready: true,
                        present: true,
                        percentage: 1,
                        state: "FullyCharged",
                        onBattery: false
                    },
                    {
                        ready: true,
                        present: true,
                        percentage: null,
                        state: "FullyCharged",
                        onBattery: false
                    },
                    {
                        ready: false
                    }
                ]) {
                    button.snapshot = state;
                    wait(20); // Distinct native states can intentionally render identically.
                    const available = state.ready && state.percentage !== null;
                    const plug = available && state.onBattery === false && !!state.holdSnapshot && state.holdSnapshot.holding;
                    for (const artwork of [icon, headerIcon]) {
                        compare(findChild(artwork, "batteryPlug").visible, profile === "ripple" && plug);
                        compare(findChild(artwork, "batteryGlyph").visible, profile === "waybar");
                        compare(findChild(artwork, "batteryOutline").visible, profile === "ripple");
                        compare(findChild(artwork, "batteryCharging").visible, profile === "ripple" && available && state.state === "Charging");
                        compare(findChild(artwork, "batteryUnknown").visible, profile === "ripple" && !available);
                    }
                    compare(findChild(button, "batteryPercentage").text, available ? Math.round(state.percentage * 100) + "%" : "?");
                    compare([button.width, button.height, button.layoutBounds, header.width, header.height, headerIcon.width, headerIcon.height, headerIcon.scale], geometry);
                }
            }
        }

        function test_rendered_icon_clears_percentage_data() {
            return [
                {
                    tag: "waybar",
                    profile: "waybar"
                },
                {
                    tag: "custom",
                    profile: "ripple"
                }
            ];
        }

        function test_rendered_icon_clears_percentage(data) {
            const button = createTemporaryObject(buttonComponent, fixture, {
                x: 30,
                y: 30,
                iconProfile: data.profile
            });
            const icon = findChild(button, "batteryIcon");
            const label = findChild(button, "batteryPercentage");
            for (const state of ["Charging", "Discharging"])
                for (const percentage of [0, 0.05, 0.5, 1]) {
                    button.snapshot = {
                        ready: true,
                        present: true,
                        percentage: percentage,
                        state: state,
                        onBattery: state === "Discharging"
                    };
                    label.visible = false;
                    verify(waitForRendering(button));
                    const image = grabImage(fixture);
                    const labelLeft = label.mapToItem(fixture, 0, 0).x;
                    let right = -1;
                    for (let y = 0; y < image.height; y++)
                        for (let x = 0; x < image.width; x++)
                            if (image.red(x, y) > 32)
                                right = Math.max(right, x);
                    verify(right >= 0);
                    verify(labelLeft - right >= 3, "battery terminal leaves at least two clear pixels before percentage slot");
                    compare(icon.mapToItem(button, icon.width / 2, 0).x, button.layoutBounds.x + 11);
                    label.visible = true;
                }
        }

        function test_percentage_ink_is_centered_on_battery() {
            const button = createTemporaryObject(buttonComponent, fixture);
            for (const percentage of [0.05, 0.5, 1]) {
                button.snapshot = {
                    ready: true,
                    present: true,
                    percentage: percentage,
                    state: "Discharging",
                    onBattery: true
                };
                verify(waitForRendering(button));
                const label = findChild(button, "batteryPercentage");
                const icon = findChild(button, "batteryIcon");
                const image = grabImage(fixture);
                const left = Math.ceil(label.mapToItem(fixture, 0, 0).x);
                let top = image.height;
                let bottom = -1;
                for (let y = 0; y < image.height; y++)
                    for (let x = left; x < Math.min(image.width, left + label.width); x++)
                        if (image.red(x, y) > 64) {
                            top = Math.min(top, y);
                            bottom = Math.max(bottom, y);
                        }
                verify(bottom >= top);
                const inkCenter = (top + bottom + 1) / 2;
                const iconCenter = icon.mapToItem(fixture, 0, icon.height / 2).y;
                fuzzyCompare(inkCenter, iconCenter, 1);
            }
        }

        function test_menu_reset_accepts_escape_with_and_without_profiles() {
            const button = createTemporaryObject(buttonComponent, fixture);
            const menu = createTemporaryObject(button.menuComponent, fixture);
            for (const profiles of [[], ["balanced", "power-saver"]]) {
                button.profiles = profiles;
                menu.reset();
                verify(menu.activeFocus);
                const before = fixture.escapes;
                keyClick(Qt.Key_Escape);
                compare(fixture.escapes, before + 1);
            }
        }

        function test_snapshot_updates_content_and_visibility() {
            const button = createTemporaryObject(buttonComponent, fixture);
            verify(button.visible);
            compare(findChild(button, "batteryPercentage").text, "?");
            button.snapshot = {
                ready: true,
                present: true,
                percentage: 0.15,
                state: "Discharging",
                onBattery: true
            };
            compare(findChild(button, "batteryPercentage").text, "15%");
            compare(findChild(button, "batteryPercentage").color, "#e0e0e0");
            compare(findChild(button, "batteryIcon").fillColor, "#de6e7c");
            verify(waitForRendering(button));
            const image = grabImage(button);
            verify(image.width > 16);
            verify(image.height >= 16);
            button.snapshot = {
                ready: true,
                present: false
            };
            verify(!button.visible);
            button.snapshot = {
                ready: false
            };
            verify(button.visible);
            compare(findChild(button, "batteryPercentage").text, "?");
        }

        function test_semantic_fill_keeps_shell_and_percentage_neutral() {
            const button = createTemporaryObject(buttonComponent, fixture, {
                x: 30,
                y: 30
            });
            for (const row of [[0.5, "Discharging", "#e0e0e0"], [0.25, "Discharging", "#d68c67"], [0.15, "Discharging", "#de6e7c"], [0.1, "Charging", "#819b69"], [1, "Charging", "#819b69"]]) {
                button.snapshot = {
                    ready: true,
                    present: true,
                    percentage: row[0],
                    state: row[1]
                };
                const icon = findChild(button, "batteryIcon");
                const label = findChild(button, "batteryPercentage");
                compare(icon.fillColor, row[2]);
                compare(icon.color, "#e0e0e0");
                compare(label.color, "#e0e0e0");
                verify(waitForRendering(button));
                const image = grabImage(button);
                const fill = icon.mapToItem(button, 5, 8);
                const edge = icon.mapToItem(button, 8, 3);
                compare(image.pixel(Math.floor(fill.x), Math.floor(fill.y)), row[2]);
                compare(image.pixel(Math.floor(edge.x), Math.floor(edge.y)), "#e0e0e0");
                const origin = label.mapToItem(button, 0, 0);
                let ink = 0;
                for (let y = Math.max(0, Math.floor(origin.y)); y < Math.min(image.height, origin.y + label.height); y++)
                    for (let x = Math.floor(origin.x); x < Math.min(image.width, origin.x + label.width); x++) {
                        compare(image.red(x, y), image.green(x, y), "percentage has no semantic tint");
                        compare(image.green(x, y), image.blue(x, y));
                        if (image.red(x, y) > 64)
                            ink++;
                    }
                verify(ink > 0);
                const menu = createTemporaryObject(button.menuComponent, fixture);
                compare(findChild(menu, "batteryFill").color, row[2]);
                menu.destroy();
            }
        }

        function test_summary_and_menu_emit_requests_only() {
            const button = createTemporaryObject(buttonComponent, fixture, {
                snapshot: {
                    ready: true,
                    present: true,
                    percentage: 0.5,
                    state: "Charging",
                    rateWatts: 10,
                    secondsToFull: 1200,
                    onBattery: false
                }
            });
            const notification = createTemporaryObject(spyComponent, fixture, {
                target: button,
                signalName: "notifyRequested"
            });
            const action = createTemporaryObject(spyComponent, fixture, {
                target: button,
                signalName: "profileRequested"
            });
            const popup = createTemporaryObject(spyComponent, fixture, {
                target: button,
                signalName: "popupRequested"
            });
            mouseClick(button, button.width / 2, button.height / 2, Qt.RightButton);
            compare(notification.count, 1);
            compare(notification.signalArguments[0][0], "50% · Charging\n10.0 W · Charging\n20m until full");
            mouseClick(button, button.width / 2, button.height / 2, Qt.LeftButton);
            compare(popup.count, 1);
            const menu = createTemporaryObject(button.menuComponent, fixture);
            compare(menu.lines, button.view.lines);
            verify(button.hint.indexOf("\n") === -1);
            compare(button.hint, "50% · Charging");
            menu.profileRequested("balanced");
            compare(action.count, 1);
            compare(action.signalArguments[0][0], "balanced");
            menu.reset();
            compare(action.count, 1);
        }

        function test_percentage_stays_close_and_icon_center_matches_audio_buttons() {
            const button = createTemporaryObject(buttonComponent, fixture);
            const icon = findChild(button, "batteryIcon");
            const label = findChild(button, "batteryPercentage");
            const initialWidth = button.width;
            for (const percentage of [0.05, 0.5, 1]) {
                button.snapshot = {
                    ready: true,
                    present: true,
                    percentage: percentage,
                    state: "Discharging",
                    onBattery: true
                };
                verify(waitForRendering(button));
                compare(button.width, initialWidth);
                compare(icon.mapToItem(button, icon.width / 2, 0).x, button.layoutBounds.x + 11);
                fuzzyCompare(label.mapToItem(button, 0, 0).x - icon.mapToItem(button, icon.width, 0).x, 6, 0.01);
                compare(label.horizontalAlignment, Text.AlignLeft);
            }
        }

        function test_envelope_spacing_in_partial_row() {
            const row = createTemporaryObject(rowComponent, fixture);
            const network = findChild(row, "network");
            const microphone = findChild(row, "microphone");
            const volume = findChild(row, "volume");
            const battery = findChild(row, "battery");
            for (const profile of ["waybar", "ripple"]) {
                battery.iconProfile = profile;
                verify(waitForRendering(row));
                const buttons = [network, microphone, volume, battery];
                for (let i = 1; i < buttons.length; i++) {
                    const left = buttons[i - 1];
                    const right = buttons[i];
                    compare(right.x + right.opticalBounds.x - (left.x + left.opticalBounds.x + left.opticalBounds.width), 22);
                }
            }
        }
    }
}
