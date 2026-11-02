import ".."
import "../components" as Shared
import "../Network.js" as Network
import QtQuick
import QtTest

Item {
    id: fixture

    width: 420
    height: 768

    Component {
        id: buttonComponent

        NetworkButton {}
    }

    Component {
        id: menuComponent

        NetworkPanelFixture {}
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    TestCase {
        function test_connected_inventory_is_visible_without_disclosure() {
            const sample = createTemporaryObject(menuComponent, fixture);
            const menu = sample.panel;
            menu.networkState = Network.view(null);
            menu.reset();
            menu.controller = null;
            compare(menu.connections.length, 0);
            for (const kind of ["wifi", "ethernet"]) {
                const ssid = "<b>Office Wi-Fi</b>";
                const record = {
                    "available": true,
                    "connected": true,
                    "kind": kind,
                    "name": ssid,
                    "address": "192.0.2.1",
                    "interface": "wlan0",
                    "addresses": [
                        {
                            "family": "inet",
                            "address": "192.0.2.1",
                            "prefixlen": 24
                        }
                    ],
                    "mac": "02:12:34:56:78:90",
                    "mtu": 1500,
                    "warning": "Some network metadata unavailable"
                };
                menu.networkState = Network.view(Object.assign({}, record, {
                    interfaces: [record]
                }));
                verify(waitForRendering(menu));
                compare(menu.connections.length, 1);
                const cardName = kind === "wifi" ? "wifiConnection" : "connectionCard";
                tryVerify(() => findChild(menu, cardName) !== null);
                const card = findChild(menu, cardName);
                verify(card.visible);
                compare(card.connection.ipv4, ["192.0.2.1/24"]);
                compare(card.addresses, "192.0.2.1/24");
                const summary = findChild(card, "connectionSummaryText");
                compare(summary.visible, kind === "wifi");
                compare(summary.textFormat, TextEdit.PlainText);
                if (kind === "wifi")
                    compare(summary.text, ssid);
                menu.reset();
                verify(findChild(menu, cardName).visible);
                compare(sample.backend.calls.length, 0, "overview and reset must not scan");
            }
            menu.networkState = Network.view({
                "available": true,
                "connected": false,
                "kind": "wifi",
                "name": "stale"
            });
            compare(menu.connections.length, 0);
            menu.networkState = Network.view(null);
            compare(menu.connections.length, 0);
            verify(menu.overflowMenu.visible);
            menu.overflowMenu.clicked();
            tryVerify(() => findChild(menu.overflowMenu.menuContent, "advancedAction") !== null);
            verify(findChild(menu.overflowMenu.menuContent, "advancedAction").visible);
            menu.closed();
        }

        function test_unavailable_and_disconnected_do_not_show_stale_details() {
            compare(Network.view(null).summary, "Network status unavailable");
            const view = Network.view({
                "available": true,
                "connected": false,
                "kind": "wifi",
                "name": "Old network",
                "address": "192.0.2.1",
                "signal": 70
            });
            compare(view.summary, "Disconnected");
            compare(Network.glyph(view), "󰢿");
        }
        function test_default_empty_handoff_failure_forwards_without_bar_changes() {
            const button = createTemporaryObject(buttonComponent, fixture);
            const menu = createTemporaryObject(button.menuComponent, fixture);
            compare(button.failure, "");
            compare(menu.failure, "");
            const width = button.width;
            const height = button.height;
            const hint = button.hint;
            const name = button.accessibleName;
            const description = button.Accessible.description;
            for (const failure of ["start", "exit", ""]) {
                button.failure = failure;
                compare(menu.failure, failure);
                compare(button.width, width);
                compare(button.height, height);
                compare(button.hint, hint);
                compare(button.accessibleName, name);
                compare(button.Accessible.description, description);
            }
        }

        function test_wifi_details_and_unknown_signal() {
            const view = Network.view({
                "available": true,
                "connected": true,
                "kind": "wifi",
                "name": "Test network",
                "interface": "wlan-test",
                "address": "192.0.2.1",
                "signal": null,
                "frequencyMHz": 5200,
                "downBytesPerSecond": 1024,
                "upBytesPerSecond": 0
            });
            compare(view.title, "Wi-Fi");
            compare(view.signal, null);
            compare(view.summary, "192.0.2.1 · Test network");
            compare(view.name, "192.0.2.1");
            compare(view.status, "Test network");
            compare(view.signalText, "");
            compare(view.lines, ["Interface: wlan-test", "Frequency: 5.2 GHz", "Down: 1.0 KiB/s · Up: 0 B/s"]);
            compare(Network.rate(-1), "—");
            compare(Network.rate(null), "—");
        }

        function test_button_updates_without_actions_and_menu_requests_explicit_action() {
            const button = createTemporaryObject(buttonComponent, fixture);
            compare(button.width, button.opticalBounds.width + 22);
            compare(button.opticalBounds.x + button.opticalBounds.width / 2, button.width / 2);
            const action = createTemporaryObject(spyComponent, fixture, {
                "target": button,
                "signalName": "actionRequested"
            });
            const popup = createTemporaryObject(spyComponent, fixture, {
                "target": button,
                "signalName": "popupRequested"
            });
            button.snapshot = {
                "available": true,
                "connected": true,
                "kind": "ethernet",
                "interface": "eth-test",
                "address": "192.0.2.2",
                "name": "eth-test",
                "downBytesPerSecond": 1024,
                "upBytesPerSecond": 0
            };
            button.snapshot = Object.assign({}, button.snapshot, {
                interfaces: [button.snapshot]
            });
            compare(button.iconProfile, "ripple");
            compare(action.count, 0);
            verify(waitForRendering(button));
            verify(grabImage(button).width > 0);
            mouseClick(button, button.width / 2, button.height / 2, Qt.MiddleButton);
            compare(button.iconProfile, "ripple");
            compare(popup.count, 0);
            compare(action.count, 0);
            mouseClick(button, button.width / 2, button.height / 2, Qt.LeftButton);
            compare(popup.count, 1);
            const menu = createTemporaryObject(button.menuComponent, fixture);
            compare(menu.networkState.title, "Ethernet");
            compare(menu.networkState.name, "192.0.2.2");
            compare(button.view.summary, "192.0.2.2");
            verify(button.view.lines.includes("Interface: eth-test"));
            tryVerify(() => findChild(menu, "connectionCard") !== null);
            verify(findChild(menu, "connectionCard").visible);
            compare(menu.connections[0].interface, "eth-test");
            compare(action.count, 0);
            menu.reset();
            verify(findChild(menu, "connectionCard").visible);
            button.errorText = "Launch failed";
            compare(menu.errorText, "Launch failed");
            menu.overflowMenu.clicked();
            tryVerify(() => findChild(menu.overflowMenu.menuContent, "advancedAction") !== null);
            const control = findChild(menu.overflowMenu.menuContent, "advancedAction");
            verify(waitForRendering(menu));
            mouseMove(fixture, 410, 750);
            tryCompare(control, "hovered", false);
            verify(!control.visualFocus);
            compare(control.background.color, "#00000000");
            const center = control.background.mapToItem(control, control.background.width / 2, control.background.height / 2);
            mouseClick(control, center.x, center.y);
            compare(action.count, 1);
            compare(action.signalArguments[0][0], ["launch-wifi"]);
            verify(!menu.overflowMenu.dropdownSurface);
            menu.overflowMenu.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Space);
            tryVerify(() => findChild(menu.overflowMenu.menuContent, "advancedAction") !== null);
            const reopened = findChild(menu.overflowMenu.menuContent, "advancedAction");
            tryCompare(reopened, "activeFocus", true);
            compare(reopened.focusReason, Qt.PopupFocusReason);
            menu.forceActiveFocus(Qt.OtherFocusReason);
            reopened.forceActiveFocus(Qt.TabFocusReason);
            verify(reopened.visualFocus);
            compare(reopened.background.color, Shared.PopupStyle.quietFocus);
            verify(menu.handleEscape());
            verify(menu.overflowMenu.activeFocus);
            compare(action.count, 1);
            button.snapshot = null;
            compare(menu.networkState.status, "Network status unavailable");
            compare(menu.networkState.lines, []);
        }

        function test_tooltip_is_only_single_line_name_or_status() {
            const view = Network.view({
                "available": true,
                "connected": true,
                "kind": "wifi",
                "name": "Office\nWi-Fi",
                "signal": 82,
                "interface": "wlan0",
                "address": "192.0.2.5"
            });
            compare(view.summary, "192.0.2.5 · Office Wi-Fi");
            compare(view.signalText, "82% signal");
            verify(view.lines.includes("Interface: wlan0"));
            verify(!view.summary.includes("wlan0"));
            compare(Network.view({
                "available": true,
                "connected": false,
                "name": "Stale",
                "signal": 82
            }).signalText, "");
            const button = createTemporaryObject(buttonComponent, fixture, {
                "snapshot": {
                    "available": true,
                    "connected": true,
                    "kind": "wifi",
                    "name": "Long network name ".repeat(10)
                }
            });
            verify(button.hint.length < button.view.summary.length);
            verify(!button.hint.includes("\n"));
        }

        name: "Network"
        when: windowShown
    }
}
