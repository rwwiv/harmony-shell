import ".." as Panel
import "../Network.js" as Network
import "../Battery.js" as Battery
import "../Bluetooth.js" as Bluetooth
import "../Vpn.js" as Vpn
import "../components" as Shared
import QtQuick
import "../components/PanelStyle.js" as Style
import QtTest
import "TailscaleFixture.js" as Tailscale

Item {
    id: fixture

    property int escapes: 0

    width: 360
    height: 768
    Keys.onEscapePressed: escapes++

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

    Component {
        id: frameComponent

        Shared.PanelPopupFrame {}
    }

    TestCase {
        function init() {
            failOnWarning(/TypeError|Binding loop detected/);
        }

        function actionRows(item) {
            let rows = [];
            if ((item instanceof Shared.PopupActionRow || item instanceof Shared.PopupCommand) && item.visible && item.text.length > 0)
                rows.push(item);
            for (const child of item.children)
                rows = rows.concat(actionRows(child));
            return rows;
        }

        function overflowAction(menu, overflowName, actionName) {
            const overflow = findChild(menu, overflowName);
            verify(overflow !== null, overflowName + " exists");
            if (!overflow.opened)
                overflow.clicked();
            tryVerify(() => overflow.opened);
            const action = findChild(menu.popupHost, actionName);
            verify(action !== null, actionName + " opens from overflow");
            return action;
        }

        function tailscaleController(snapshot = Tailscale.snapshot()) {
            return {
                snapshot: snapshot,
                available: true,
                actionBusy: false,
                actionError: "",
                pending: function () {
                    return false;
                },
                shownValue: function (action) {
                    return Vpn.confirmedValue(snapshot, action);
                },
                toggle: function () {},
                request: function () {}
            };
        }

        function test_hover_text_geometry_data() {
            const audioProps = {
                available: true,
                deviceName: "Speakers",
                devicesExpanded: false,
                advancedExpanded: true,
                devices: [
                    {
                        id: 1,
                        name: "Speakers",
                        selected: true
                    },
                    {
                        id: 2,
                        name: "Headphones",
                        selected: false
                    }
                ]
            };
            return [
                {
                    tag: "output",
                    component: audio,
                    props: audioProps,
                    count: 2
                },
                {
                    tag: "input",
                    component: audio,
                    props: Object.assign({}, audioProps, {
                        microphone: true
                    }),
                    count: 2
                },
                {
                    tag: "battery",
                    component: battery,
                    props: {
                        profiles: ["balanced", "performance"],
                        lines: ["50% · Charging", "Full in 1 hour"]
                    },
                    count: 2
                },
                {
                    tag: "network",
                    component: network,
                    props: {
                        networkState: {
                            primaryInterface: "",
                            connections: [
                                {
                                    kind: "wifi",
                                    interface: "wlan0",
                                    ssid: "Studio",
                                    ipv4: []
                                }
                            ]
                        }
                    },
                    count: 2
                },
                {
                    tag: "bluetooth",
                    component: bluetooth,
                    props: {},
                    count: 2
                },
                {
                    tag: "vpn",
                    component: vpn,
                    props: {
                        controller: tailscaleController()
                    },
                    count: 2
                }
            ];
        }

        function test_hover_text_geometry(data) {
            // Disclosure animation can move the footer away from the synthetic pointer.
            const menu = createTemporaryObject(data.component, fixture, Object.assign({}, data.props, {
                animationsEnabled: false
            }));
            verify(waitForRendering(menu));
            if (data.tag === "battery") {
                verifyBatteryActionGeometry(menu);
                return;
            }
            if (data.tag === "network") {
                const overflow = findChild(menu, "networkOverflow");
                mouseMove(overflow, overflow.width / 2, overflow.height / 2);
                tryCompare(overflow, "hovered", true);
                tryCompare(overflow.background, "color", Shared.PopupStyle.hoverFill);
                compare(overflow.background.width, overflow.background.height);
                compare(overflow.background.radius, overflow.background.width / 2);
                const action = overflowAction(menu, "networkOverflow", "advancedAction");
                compare(action.text, "Network settings");
                compare(action.label.horizontalAlignment, Text.AlignLeft);
                compare(action.height, Style.popupCommandHeight);
                menu.closeDropdown();
                return;
            }
            if (data.tag === "output" || data.tag === "input") {
                const selector = findChild(menu, "deviceSelector");
                verify(selector instanceof Shared.PopupSelector);
                const field = selector.field;
                compare(selector.valueLabel.mapToItem(field, 0, 0).x, Style.popupCommandInset);
                compare(field.height, Style.popupCommandHeight);
                compare(field.background.radius, Style.popupPrimaryRadius * menu.cornerScale);
                mouseMove(field, field.width / 2, field.height / 2);
                tryCompare(field, "hovered", true);
                tryCompare(field.background, "color", Shared.PopupStyle.buttonHover);
                compare(selector.valueLabel.text, menu.deviceName);
                verify(!selector.dropdown.visible);
                mouseMove(fixture, 350, 750);
            }
            tryVerify(() => actionRows(menu).filter(row => row.objectName !== "exitNodeChooser").length === data.count);
            const rows = actionRows(menu).filter(row => row.objectName !== "exitNodeChooser");
            menu.reset();
            // Restore expanded fixtures after testing the production focus reset.
            for (const key in data.props)
                menu[key] = data.props[key];
            wait(0);
            for (const row of rows) {
                const command = row instanceof Shared.PopupCommand;
                wait(0);
                const contentLeft = row.label.mapToItem(menu, 0, 0).x;
                if (row.text === "Connection details" || row.text === "Preferences") {
                    verify(row instanceof Shared.PopupDisclosure);
                    if (row.text === "Preferences") {
                        const details = findChild(menu, "tailscaleDetails");
                        compare(row.label.mapToItem(menu, 0, 0).x, details.label.mapToItem(menu, 0, 0).x);
                    }
                    compare(row.width, Math.min(row.implicitWidth, row.parent.width));
                    compare(row.label.horizontalAlignment, Text.AlignLeft);
                    compare(row.label.mapToItem(row, 0, 0).x, 0);
                }
                mouseMove(row, row.width / 2, row.height / 2);
                tryCompare(row, "hovered", true);
                const quiet = command ? row.quiet : !row.tonal;
                const hoverColor = command || quiet ? Shared.PopupStyle.hoverFill : Style.buttonHover;
                if (command || quiet)
                    tryVerify(() => row.background.color.a > 0, 5000);
                else
                    tryCompare(row.background, "color", hoverColor, 5000, row.objectName + " hover");
                if (quiet)
                    tryCompare(row, "textColor", Shared.PopupStyle.quietHoverText);
                compare(row.background.radius, row.circularHover ? row.background.width / 2 : row instanceof Shared.PopupDetailCommand ? Style.popupDetailRadius : command ? Style.popupPrimaryRadius : ["output", "input", "battery", "bluetooth", "vpn"].includes(data.tag) ? Style.popupInnerRadius : 0);
                compare(row.background.border.width, command || row.grouped || row.compact || row instanceof Shared.PopupDisclosure ? 0 : 1);
                const trailing = row.contentItem.children[1];
                if (quiet && trailing.active && trailing.item.color !== undefined)
                    compare(trailing.item.color, row.textColor, row.objectName + " trailing icon follows foreground");
                const centeredGroup = command && row.horizontalAlignment === Text.AlignHCenter && trailing.active;
                if (centeredGroup) {
                    const left = row.label.mapToItem(row, 0, 0).x;
                    const right = trailing.mapToItem(row, trailing.width, 0).x;
                    fuzzyCompare((left + right) / 2, row.width / 2, 0.5);
                } else if (command && row.horizontalAlignment === Text.AlignHCenter) {
                    fuzzyCompare(row.label.mapToItem(row, row.label.width / 2, 0).x, row.width / 2, 0.5);
                } else {
                    compare(row.label.mapToItem(row, 0, 0).x, row instanceof Shared.PopupDisclosure || row instanceof Shared.PopupDetailCommand && row.quiet ? 0 : 12);
                }
                const last = trailing.active ? trailing : row.label;
                const rightInset = row.width - last.mapToItem(row, last.width, 0).x;
                if (centeredGroup && !(row instanceof Shared.PopupDetailCommand))
                    verify(rightInset >= 12);
                else if (centeredGroup)
                    verify(rightInset >= 0);
                else if (command)
                    verify(rightInset >= 0);
                else if (row.circularHover)
                    compare(rightInset, 0);
                else if (row instanceof Shared.PopupDisclosure)
                    compare(rightInset, row.rightPadding);
                else
                    compare(rightInset, 12);
                if (trailing.active)
                    verify(row.label.mapToItem(row.contentItem, row.label.width, 0).x + 8 <= trailing.x);
                if (command && !row.circularHover) {
                    verify(row.height >= row.minimumTargetHeight);
                    verify(row.label.mapToItem(row, 0, 0).y >= row.paintVerticalInset);
                } else if (!command) {
                    compare(row.implicitWidth, row.contentItem.implicitWidth + (row instanceof Shared.PopupDisclosure ? row.leftPadding + row.rightPadding : 24));
                }
                mouseClick(row, row.width / 2, row.height / 2);
                if (row.circularHover)
                    menu.closeDropdown();
                if (data.tag === "vpn")
                    menu.closeDropdown();
                if (row.text === "Connection details" || row.text === "Preferences")
                    compare(row.label.mapToItem(menu, 0, 0).x, contentLeft);
                mouseMove(fixture, 350, 750);
                tryCompare(row, "hovered", false);
                verify(!row.visualFocus);
                const restingTransparent = row.grouped || row.compact || (command && row.quiet) || row instanceof Shared.PopupDisclosure;
                if (restingTransparent)
                    tryCompare(row.background, "color", "#00000000");
                else
                    tryVerify(() => row.background.color.a > 0);
                // Clicks may collapse lists; restore visibility for remaining rows.
                for (const key in data.props)
                    menu[key] = data.props[key];
                wait(0);
                if (data.tag === "battery" && menu.profilesExpanded) {
                    menu.profileDropdown.contentItem.forceActiveFocus();
                    keyClick(Qt.Key_Escape);
                    verify(!menu.profilesExpanded);
                }
                escapeFrom(row);
            }
        }

        function verifyBatteryActionGeometry(menu) {
            const selector = findChild(menu, "powerModeSelector");
            verify(selector instanceof Shared.PopupSelector);
            const row = selector.field;
            const label = selector.valueLabel;
            const trailing = selector.caretSlot;
            compare(row.width, menu.width);
            compare(row.height, Style.popupCommandHeight);
            compare(row.background.radius, Style.popupPrimaryRadius);
            compare(label.horizontalAlignment, Text.AlignLeft);
            compare(label.mapToItem(row, 0, 0).x, Style.popupCommandInset);
            verify(label.mapToItem(row.background, 0, 0).y >= 0);
            verify(label.mapToItem(row.background, 0, label.height).y <= row.background.height);
            verify(label.contentWidth <= label.width + 1);
            verify(label.mapToItem(row, label.width, 0).x + Style.compactSpacing <= trailing.mapToItem(row, 0, 0).x);
            mouseMove(row, row.width / 2, row.height / 2);
            tryCompare(row, "hovered", true);
            tryCompare(row.background, "color", Shared.PopupStyle.buttonHover);
            compare(row.background.border.width, 1);
            mouseClick(row, row.width / 2, row.height / 2);
            menu.closeDropdown();
            mouseMove(fixture, 350, 750);
            tryCompare(row, "hovered", false);
            verify(!row.visualFocus);
            tryCompare(row.background, "color", Shared.PopupStyle.buttonFill);
            escapeFrom(row);
        }

        function insideClip(item) {
            for (let ancestor = item.parent; ancestor; ancestor = ancestor.parent) {
                if (!ancestor.clip)
                    continue;

                const point = item.mapToItem(ancestor, 0, 0);
                if (point.y >= ancestor.height || point.y + item.height <= 0)
                    return false;
            }
            return true;
        }

        function texts(item) {
            let result = [];
            if ((item instanceof Text || item instanceof Shared.SelectableLabel) && item.visible && insideClip(item))
                result.push(item);

            for (const child of item.children)
                result = result.concat(texts(child));
            return result;
        }

        function readable(menu, reference = false) {
            compare(menu.implicitWidth, 328);
            const contentGutter = menu.frameFeedbackGutter || 0;
            compare(menu.width - 2 * contentGutter, 328);
            // ListView may still be incubating cached delegates after the first frame.
            tryVerify(() => texts(menu).every(text => text.width > 0));
            for (const text of texts(menu)) {
                // Decorative icon fonts retain their existing size.
                if (text.font.pixelSize !== 13 && text.font.pixelSize !== 15 && text.font.pixelSize !== 16 && text.parent.fontFamily !== undefined)
                    continue;

                verify([13, 14, 15, 16, 18].includes(text.font.pixelSize), text.text);
                verify(text.width > 0, text.text);
                verify(text.contentHeight <= text.height + 1, "vertical clipping: " + text.text);
                let iconButton = text.parent;
                while (iconButton && !(iconButton instanceof Shared.PopupIconButton))
                    iconButton = iconButton.parent;
                const startInset = iconButton && iconButton.glyphItem === text ? iconButton.inkInsetStart : 0;
                const endInset = iconButton && iconButton.glyphItem === text ? iconButton.inkInsetEnd : 0;
                const left = text.mapToItem(menu, 0, 0).x - contentGutter;
                verify(left >= -1 - startInset, "left inset: " + text.text);
                verify(left + text.width <= 329 + endInset, "right inset: " + text.text);
                if (text.elide === Text.ElideNone)
                    verify(text.contentWidth <= text.width + 1, "horizontal overflow: " + text.text);
            }
        }

        function escapeFrom(item) {
            item.forceActiveFocus();
            const before = fixture.escapes;
            keyClick(Qt.Key_Escape);
            compare(fixture.escapes, before + 1);
        }

        function navigationBounds(action) {
            compare(action.label.horizontalAlignment, Text.AlignLeft);
            const label = action.label.mapToItem(action, 0, 0);
            const chevron = findChild(action, "navigationChevron");
            verify(chevron !== null);
            const trailing = chevron.mapToItem(action, 0, 0);
            compare(label.x, Style.popupCommandInset);
            fuzzyCompare(action.width - trailing.x - chevron.width, Style.popupCommandInset, 0.5);
            verify(label.x + action.label.width + Style.smallSpacing <= trailing.x);
            verify(label.y >= Style.popupCommandVerticalInset);
            verify(action.height - label.y - action.label.height >= Style.popupCommandVerticalInset);
            verify(action.height - action.separatorSpace >= Style.popupCommandHeight);
            verify(action.label.mapToItem(action.background, 0, 0).y >= 2);
            verify(action.label.mapToItem(action.background, 0, action.label.height).y <= action.background.height - 2);
        }

        function test_frame_padding_and_scroll_endpoints_data() {
            return [
                {
                    "tag": "audio",
                    "component": audio,
                    "props": {
                        "available": true,
                        "advancedExpanded": true,
                        "devicesExpanded": true,
                        "devices": Array.from({
                            "length": 12
                        }, (_, id) => {
                            return ({
                                    "id": id,
                                    "name": "Device " + id,
                                    "selected": id === 0
                                });
                        }),
                        "streamRows": Array.from({
                            "length": 12
                        }, (_, id) => {
                            return ({
                                    "id": id,
                                    "label": "Stream " + id,
                                    "node": {
                                        "ready": true,
                                        "audio": {
                                            "volume": 1,
                                            "muted": false
                                        }
                                    }
                                });
                        })
                    }
                },
                {
                    "tag": "battery",
                    "component": battery,
                    "props": {
                        "lines": Array(20).fill("Battery detail"),
                        "profiles": ["balanced", "performance"]
                    }
                },
                {
                    "tag": "network",
                    "component": network,
                    "props": {
                        "networkState": {
                            "primaryInterface": "",
                            "connections": Array.from({
                                length: 8
                            }, (_, index) => ({
                                        kind: "ethernet",
                                        interface: "eth-test-" + index,
                                        ipv4: ["192.0.2." + (index + 1) + "/24"],
                                        linkSpeedMbps: 1000
                                    }))
                        }
                    }
                },
                {
                    "tag": "bluetooth",
                    "component": bluetooth,
                    "props": {
                        "bluetoothState": {
                            "available": true,
                            "power": "on",
                            "status": "Connected",
                            "devices": Array.from({
                                length: 20
                            }, (_, index) => ({
                                        name: "Headphones " + index,
                                        state: "connected",
                                        status: "Connected"
                                    }))
                        }
                    }
                },
                {
                    "tag": "vpn",
                    "component": vpn,
                    "props": {
                        "controller": tailscaleController()
                    }
                }
            ];
        }

        function test_frame_padding_and_scroll_endpoints(data) {
            const frame = createTemporaryObject(frameComponent, fixture, {
                "contentComponent": data.component
            });
            verify(frame !== null);
            const menu = frame.loadedContent;
            for (const key in data.props)
                menu[key] = data.props[key];
            verify(waitForRendering(frame));
            compare(frame.width, 360);
            compare(frame.height, menu.implicitHeight + 32);
            compare(frame.radius, Style.popupOuterRadius);
            compare(frame.border.width, 1);
            const viewport = findChild(frame, "popupViewport");
            const scrollBar = findChild(frame, "popupScrollBar");
            compare(viewport.x, 2);
            compare(viewport.y, 16);
            compare(viewport.width, 356);
            const gutter = menu.frameFeedbackGutter || 0;
            compare(menu.width - 2 * gutter, 328);
            compare(menu.mapToItem(frame, gutter, 0).x, 16);
            compare(frame.height - viewport.y - viewport.height, 16);
            compare(menu.mapToItem(frame, 0, 0).y, 16);
            readable(menu, ["network", "audio"].includes(data.tag));
            frame.height = data.tag === "battery" ? 80 : 180;
            verify(waitForRendering(frame));
            verify(viewport.clip);
            verify(viewport.contentHeight > viewport.height);
            const fade = findChild(frame, "popupEdgeFadeEffect");
            verify(fade !== null);
            compare(viewport.layer.enabled, true);
            compare(fade.fadeTop, false);
            compare(fade.fadeBottom, true);
            compare(viewport.y, 16);
            compare(frame.height - viewport.y - viewport.height, 16);
            verify(scrollBar.x >= menu.mapToItem(frame, menu.width - gutter, 0).x);
            verify(scrollBar.x + scrollBar.width <= frame.width - 2);
            compare(scrollBar.contentItem.radius, 0);
            viewport.contentY = viewport.contentHeight - viewport.height;
            compare(fade.fadeBottom, false);
            fuzzyCompare(menu.mapToItem(frame, 0, menu.implicitHeight).y, frame.height - 16, 0.5);
            for (const name of ["chooseNetworkAction", "tailscaleDetails", "tailscaleAdvanced", "exitNodeChooser"]) {
                const action = findChild(menu, name);
                if (!action || !action.visible)
                    continue;

                const label = action.contentItem;
                verify(label.mapToItem(frame, 0, 0).x >= 16);
                verify(label.mapToItem(frame, label.width, 0).x <= frame.width - 16);
                verify(label.width >= label.implicitWidth || label instanceof Text && label.elide !== Text.ElideNone);
                verify(label.mapToItem(frame, label.width, 0).x <= scrollBar.x);
            }
            frame.resetScroll();
            compare(viewport.contentY, 0);
            compare(menu.mapToItem(frame, 0, 0).y, 16);
        }

        function test_connection_addresses_and_long_ssid_remain_readable() {
            const ip = "192.0.2.10";
            const ssid = "W".repeat(32);
            const menu = createTemporaryObject(network, fixture, {
                "controller": {
                    snapshot: {
                        adapters: [
                            {
                                path: "/adapter",
                                name: "wlp0s20f3",
                                powered: true,
                                connected: true,
                                state: "connected",
                                network: "/network/long"
                            }
                        ],
                        entries: [{ path: "/network/long", adapter: "/adapter", name: ssid, connected: true }]
                    },
                    ready: true,
                    busy: false,
                    pending: false,
                    lease: "",
                    acquire: function () {
                        return "";
                    },
                    release: function () {},
                    cancel: function () {}
                },
                "networkState": Network.view({
                    "available": true,
                    "connected": true,
                    "kind": "wifi",
                    "address": ip,
                    "addresses": [
                        {
                            family: "inet",
                            address: ip,
                            prefixlen: 24
                        }
                    ],
                    "interfaces": [
                        {
                            available: true,
                            connected: true,
                            kind: "wifi",
                            interface: "wlp0s20f3",
                            name: ssid,
                            addresses: [
                                {
                                    family: "inet",
                                    address: ip,
                                    prefixlen: 24
                                }
                            ]
                        }
                    ],
                    "name": ssid,
                    "interface": "wlp0s20f3",
                    "signal": 90,
                    "frequencyMHz": 5200,
                    "downBytesPerSecond": 1.23457e+07,
                    "upBytesPerSecond": 1.23457e+06
                })
            });
            verify(waitForRendering(menu));
            readable(menu, true);
            const card = findChild(menu, "wifiConnection");
            verify(card.visible);
            compare(card.connection.ipv4, [ip + "/24"]);
            const title = findChild(card, "connectionSummaryText");
            verify(title.text.indexOf(ssid) >= 0);
            verify(title.lineCount > 1);
            compare(title.textFormat, Text.PlainText);
            verify(title.readOnly && title.selectByMouse && title.selectByKeyboard);
            verify(!findChild(card, "connectionDetails"));
            menu.reset();
            verify(card.visible);
            escapeFrom(findChild(menu, "networkOverflow"));
        }

        function test_profiles_fit_with_selection_and_error() {
            const menu = createTemporaryObject(battery, fixture, {
                "profiles": ["power-saver", "balanced", "performance"],
                "activeProfile": "performance",
                "lines": ["50% · Charging", "Full in 1 hour"]
            });
            verify(waitForRendering(menu));
            readable(menu);
            for (let index = 0; index < menu.profiles.length; index++) {
                menu.profilesExpanded = true;
                tryCompare(menu.profileDropdown, "opened", true);
                tryCompare(menu.profileDropdown, "reveal", 1);
                const selector = findChild(menu, "powerModeSelector");
                const choice = selector.choiceList.itemAtIndex(index);
                compare(choice.height, 36);
                const label = texts(choice)[0];
                compare(label.font.pixelSize, 15);
                verify(!label.truncated, label.text);
                const check = findChild(choice, "selectionMark");
                verify(check.visible);
                compare(check.opacity, choice.selectionMarked ? 1 : 0);
                fuzzyCompare(label.mapToItem(choice, 0, 0).x, 12, 0.5);
                fuzzyCompare(label.mapToItem(choice, label.width, 0).x, choice.width - 12 - check.width, 0.5);
                choice.forceActiveFocus();
                keyClick(Qt.Key_Escape);
                verify(!menu.profilesExpanded);
                escapeFrom(selector.field);
            }
            verify(menu.implicitHeight + 100 <= 768);
            menu.reset();
            escapeFrom(menu);
        }

        function test_audio_expanded_lists_fit_and_scroll_with_compact_controls_data() {
            return [
                {
                    "tag": "waybar-output",
                    "profile": "waybar",
                    "microphone": false
                },
                {
                    "tag": "custom-output",
                    "profile": "ripple",
                    "microphone": false
                },
                {
                    "tag": "waybar-input",
                    "profile": "waybar",
                    "microphone": true
                },
                {
                    "tag": "custom-input",
                    "profile": "ripple",
                    "microphone": true
                }
            ];
        }

        function test_audio_expanded_lists_fit_and_scroll_with_compact_controls(data) {
            const devices = [], rows = [];
            for (let id = 1; id <= 20; id++) {
                devices.push({
                    "id": id,
                    "name": "Very long USB audio device description " + id,
                    "selected": id === 1
                });
                rows.push({
                    "id": id,
                    "label": "Application with a long stream description " + id,
                    "node": {
                        "ready": true,
                        "audio": {
                            "volume": 1.25,
                            "muted": false
                        }
                    }
                });
            }
            const menu = createTemporaryObject(audio, fixture, {
                "iconProfile": data.profile,
                "microphone": data.microphone,
                "available": true,
                "volume": 1,
                "deviceName": devices[0].name,
                "devices": devices,
                "streamRows": rows,
                "devicesExpanded": true,
                "advancedExpanded": true
            });
            verify(waitForRendering(menu));
            readable(menu, true);
            compare(menu.contentInset, 12);
            compare(menu.labelFont.pixelSize, 15);
            const deviceList = findChild(menu, "deviceList");
            const appList = findChild(menu, "applicationList");
            compare(deviceList.height, Style.popupChoiceVisibleRows * Style.popupChoiceRowHeight);
            compare(appList.height, 144);
            verify(deviceList.contentHeight > deviceList.height);
            verify(appList.contentHeight > appList.height);
            verify(deviceList.clip && appList.clip);
            verify(menu.implicitHeight + 100 <= 768);
            const name = findChild(menu, "deviceNameLabel");
            const chevron = findChild(menu, "deviceChevron");
            verify(name.mapToItem(menu, name.width, 0).x + 8 <= chevron.mapToItem(menu, 0, 0).x);
            const section = findChild(menu, "audioDeviceControls");
            const selector = findChild(menu, "deviceSelector");
            fuzzyCompare(name.mapToItem(section, 0, 0).x, selector.field.leftPadding, 0.5);
            const mute = findChild(menu, "muteButton");
            const icon = mute.contentItem.children[0];
            compare(mute.width, 32);
            fuzzyCompare(icon.mapToItem(mute, icon.width / 2, icon.height / 2).x, mute.width / 2, 0.5);
            fuzzyCompare(icon.mapToItem(mute, icon.width / 2, icon.height / 2).y, mute.height / 2, 0.5);
            fuzzyCompare(icon.mapToItem(menu, mute.artworkInkInset, 0).x, 0, 0.5);
            menu.deviceDropdown.open();
            tryCompare(menu.deviceDropdown, "opened", true);
            const deviceChoice = menu.deviceList.itemAtIndex(1);
            verify(deviceChoice !== null);
            const deviceCheck = findChild(deviceChoice, "selectionMark");
            const checkRight = deviceCheck.mapToItem(menu.deviceDropdown.contentItem, deviceCheck.width, 0).x;
            verify(checkRight <= menu.deviceDropdown.width);
            verify(checkRight >= menu.deviceDropdown.width - Style.innerInset);
            fuzzyCompare(chevron.mapToItem(selector.field.contentItem, chevron.width / 2, 0).x, selector.field.contentItem.width - chevron.width / 2, 0.5);
            const volumeLabel = findChild(menu, "volumeLabel");
            fuzzyCompare(volumeLabel.mapToItem(section, volumeLabel.width, 0).x, section.width, 0.5);
            const mixer = overflowAction(menu, "audioOverflow", "mixerButton");
            compare(mixer.text, "Mixer");
            compare(mixer.label.horizontalAlignment, Text.AlignLeft);
            compare(mixer.height, Style.popupCommandHeight);
            menu.closeDropdown();
            deviceList.positionViewAtEnd();
            tryVerify(() => deviceList.contentY > 0);
            menu.closeDropdown();
            for (const control of ["deviceButton", "muteButton", "volumeSlider", "advancedButton", "audioOverflow"]) {
                const item = findChild(menu, control);
                verify(item.height >= (item instanceof Shared.PopupCommand ? item.minimumTargetHeight : Style.popupTrailingActionWidth));
                escapeFrom(item);
            }
            const slider = findChild(menu, "stream-volume-1");
            compare(slider.height, 40);
            verify(slider.width >= 200);
            escapeFrom(slider);
            const percentage = slider.parent.children[1];
            verify(percentage.width >= percentage.contentWidth);
            verify(slider.x + slider.width <= percentage.x);
            const scrollBar = findChild(menu, "applicationScrollBar");
            fuzzyCompare(percentage.mapToItem(menu, percentage.width, 0).x, scrollBar.mapToItem(menu, 0, 0).x, 0.5);
            compare(scrollBar.x + scrollBar.width, appList.width);
            compare(scrollBar.contentItem.radius, 0);
            appList.positionViewAtEnd();
            tryVerify(() => {
                return appList.contentY > 0;
            });
            menu.reset();
            verify(!menu.advancedExpanded && !menu.devicesExpanded);
        }

        function test_battery_paragraph_and_action_metrics() {
            const menu = createTemporaryObject(battery, fixture, {
                "lines": ["Readable body text"]
            });
            verify(waitForRendering(menu));
            readable(menu);
            compare(menu.presentation.paragraphs, ["Readable body text"]);
            compare(findChild(menu, "batteryDetailsToggle"), null);
            compare(findChild(menu, "batteryProperties"), null);
            menu.reset();
            verify(menu.activeFocus);
        }

        function test_bluetooth_and_vpn_long_plain_text() {
            const bt = createTemporaryObject(bluetooth, fixture, {
                "bluetoothState": {
                    "status": "Bluetooth off",
                    "devices": [
                        {
                            "name": "<b>" + "LongDeviceName".repeat(6) + "</b>",
                            "status": "Connected · Battery 100%"
                        }
                    ],
                    "adapterRows": [
                        {
                            label: "Adapter: " + "0123456789".repeat(8),
                            value: "Off"
                        }
                    ]
                }
            });
            verify(waitForRendering(bt));
            readable(bt);
            compare(findChild(bt, "bluetoothTitle").font.pixelSize, Style.popupTitleSize);
            compare(findChild(bt, "bluetoothStatus").font.pixelSize, 13);
            compare(findChild(bt, "bluetoothStatus").color, Shared.PopupStyle.secondary);
            for (const label of texts(bt)) {
                // The fixed navigation glyph cannot interpret device-provided markup.
                if (label.objectName !== "navigationChevron")
                    compare(label.textFormat, Text.PlainText, label.text);
            }
            const menu = createTemporaryObject(vpn, fixture, {
                "controller": tailscaleController(),
                "errorText": "Could not open controls; previous status retained."
            });
            verify(waitForRendering(menu));
            readable(menu);
            compare(findChild(menu, "exitNodeChooser").valueLabel.font.pixelSize, 15);
        }

        function test_battery_details_preserve_observations_and_reset() {
            const state = Battery.view({
                ready: true,
                present: true,
                percentage: 0.5,
                state: "Charging",
                rateWatts: 12,
                secondsToFull: 3660,
                capacityWh: 60
            });
            const menu = createTemporaryObject(battery, fixture, {
                lines: state.lines,
                profiles: ["balanced"],
                activeProfile: "balanced"
            });
            compare(menu.presentation.title, "50%");
            compare(menu.presentation.subtitle, "Charging");
            compare(menu.presentation.estimate, "1h 1m until full");
            compare(findChild(menu, "popupHeader").title, "50% · Charging");
            compare(findChild(menu, "popupHeader").subtitle, "1h 1m until full");
            compare(menu.presentation.details, [
                {
                    label: "Power",
                    value: "12.0 W"
                },
                {
                    label: "Capacity",
                    value: "60.0 Wh"
                }
            ]);
            compare(findChild(menu, "batteryDetailsToggle"), null);
            verify(waitForRendering(menu));
            readable(menu);
            menu.reset();
            verify(menu.activeFocus);
            menu.lines = ["Battery unavailable"];
            compare(menu.presentation.details.length, 0);
            compare(menu.presentation.subtitle, "Battery unavailable");
            compare(findChild(menu, "batteryProperties"), null);
            const paragraph = "Vendor data: path:with:colons " + "x".repeat(100);
            menu.lines = [paragraph];
            compare(menu.presentation.paragraphs, [paragraph]);
            verify(waitForRendering(menu));
            readable(menu);
        }

        function test_all_popup_errors_wrap_and_reset_does_not_arm_actions_data() {
            return [
                {
                    tag: "audio",
                    component: audio,
                    error: "mixerErrorMessage",
                    props: {
                        available: true
                    }
                },
                {
                    tag: "bluetooth",
                    component: bluetooth,
                    error: "bluetoothHandoffError",
                    props: {}
                },
                {
                    tag: "vpn",
                    component: vpn,
                    error: "vpnError",
                    props: {
                        vpnState: Vpn.view(Tailscale.snapshot())
                    }
                }
            ];
        }

        function test_all_popup_errors_wrap_and_reset_does_not_arm_actions(data) {
            const menu = createTemporaryObject(data.component, fixture, data.props);
            const message = data.tag === "bluetooth" ? "Bluetooth settings exited with an error." : "<b>Error</b>: " + "unbroken".repeat(60);
            if (data.tag === "audio")
                menu.mixerError = message;
            else
                menu.errorText = message;
            if (data.tag === "bluetooth")
                menu.failure = "exit";
            menu.width = 220;
            menu.font.family = "DejaVu Sans";
            menu.reset();
            verify(menu.activeFocus);
            if (data.tag === "audio") {
                const overflow = findChild(menu, "audioOverflow");
                verify(!overflow.activeFocus);
                const mixer = overflowAction(menu, "audioOverflow", "mixerButton");
                verify(mixer.activeFocus);
                compare(mixer.label.horizontalAlignment, Text.AlignLeft);
                compare(mixer.height, Style.popupCommandHeight);
                menu.closeDropdown();
            } else if (data.tag === "bluetooth") {
                const overflow = findChild(menu, "bluetoothOverflow");
                verify(!overflow.activeFocus);
                const settings = overflowAction(menu, "bluetoothOverflow", "detailsAction");
                verify(settings.activeFocus);
                compare(settings.label.horizontalAlignment, Text.AlignLeft);
                compare(settings.height, Style.popupCommandHeight);
                menu.closeDropdown();
            } else {
                const action = findChild(menu, "tailscaleAdvanced");
                verify(!action.activeFocus);
                compare(action.font.family, "DejaVu Sans");
                verify(action instanceof Shared.PopupDisclosure);
                compare(action.label.horizontalAlignment, Text.AlignLeft);
                compare(action.label.mapToItem(action, 0, 0).x, 0);
                compare(action.width, Math.min(action.implicitWidth, menu.width));
            }
            const error = findChild(menu, data.error);
            verify(waitForRendering(menu));
            compare(error.text, message);
            compare(error.textFormat, Text.PlainText);
            compare(error.font.family, "DejaVu Sans");
            compare(error.font.pixelSize, 13);
            verify(error.lineCount > 1);
            verify(error.contentWidth <= error.width + 1);
            verify(error.contentHeight <= error.height + 1);
            if (data.tag === "audio") {
                const spy = createTemporaryObject(requestSpy, fixture, {
                    target: menu,
                    signalName: "mixerRequested"
                });
                keyClick(Qt.Key_Space);
                compare(spy.count, 0);
                const mixer = overflowAction(menu, "audioOverflow", "mixerButton");
                mouseClick(mixer, 10, mixer.height / 2);
                compare(spy.count, 1);
            } else if (data.tag === "bluetooth") {
                const spy = createTemporaryObject(requestSpy, fixture, {
                    target: menu,
                    signalName: "actionRequested"
                });
                keyClick(Qt.Key_Space);
                compare(spy.count, 0);
                const settings = overflowAction(menu, "bluetoothOverflow", "detailsAction");
                mouseClick(settings, 10, settings.height / 2);
                compare(spy.count, 1);
            } else {
                const action = findChild(menu, "tailscaleAdvanced");
                keyClick(Qt.Key_Space);
                verify(!menu.advanced);
                mouseClick(action, 10, action.height / 2);
                verify(menu.advanced);
            }
        }

        function test_bluetooth_off_hides_details_and_on_restores_snapshot() {
            const native = {
                adapters: [
                    {
                        name: "<b>" + "LongAdapterName".repeat(8),
                        state: "on",
                        devices: [
                            {
                                name: "Headphones",
                                state: "connected",
                                batteryAvailable: true,
                                battery: 0.8
                            }
                        ]
                    }
                ]
            };
            const menu = createTemporaryObject(bluetooth, fixture, {
                bluetoothState: Bluetooth.view(native)
            });
            const devices = findChild(menu, "bluetoothReadings");
            verify(devices.visible);
            verify(waitForRendering(menu));
            verify(!findChild(menu, "bluetoothAdapters"), "Flag 0 has no adapter details");
            const reading = findChild(menu, "bluetoothReading-Headphones");
            verify(reading instanceof Shared.PopupListRow);
            compare(reading.text, "Headphones");
            compare(reading.statusText, "Connected");
            compare(reading.Accessible.description, "Connected, battery 80%");
            const battery = findChild(menu, "bluetoothReadingBattery-Headphones");
            verify(battery.visible);
            compare(battery.percentage, 80);
            compare(battery.width, 19.5);
            compare(battery.height, 13.5);
            compare(reading.lane, "none");
            compare(reading.nameLabel.textFormat, Text.PlainText);
            compare(reading.nameLabel.mapToItem(devices, reading.nameLabel.width, 0).x, devices.width);
            native.adapters[0].state = "off";
            menu.bluetoothState = Bluetooth.view(native);
            verify(waitForRendering(menu));
            verify(!devices.visible);
            verify(!findChild(menu, "bluetoothReading-Headphones"));
            verify(findChild(menu, "bluetoothFallbackAction").visible, "Flag 0 keeps settings available when Off");
            const header = findChild(menu, "popupHeader");
            const overflow = findChild(menu, "bluetoothOverflow");
            verify(overflow.visible);
            verify(overflow.mapToItem(menu, 0, 0).y >= header.y);
            const settings = overflowAction(menu, "bluetoothOverflow", "detailsAction");
            compare(settings.text, "Bluetooth settings");
            compare(settings.height, Style.popupCommandHeight);
            menu.closeDropdown();
            native.adapters[0].state = "on";
            menu.bluetoothState = Bluetooth.view(native);
            verify(waitForRendering(menu));
            verify(devices.visible);
            compare(findChild(menu, "bluetoothReading-Headphones").text, "Headphones");
            menu.bluetoothState = Bluetooth.view(null);
            tryCompare(devices, "visible", false);
            verify(!findChild(menu, "bluetoothReading-Headphones"));
        }

        Component {
            id: requestSpy
            SignalSpy {}
        }

        name: "MenuLayout"
        when: windowShown
    }
}
