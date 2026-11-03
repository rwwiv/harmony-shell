pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"
import "../components/PanelStyle.js" as Style
import "GeometryAssertions.js" as Geometry

TestCase {
    id: test
    name: "NetworkPanel"
    width: 400
    height: 1800
    visible: true
    when: windowShown
    property var fixture
    property var panel
    property var backend
    property var handoffState
    Connections {
        target: test.panel
        function onActionRequested() {
            test.handoffState = {
                surface: test.panel.dropdownSurface,
                opened: test.panel.overflowMenu.opened,
                secret: test.item("passwordField").text,
                lease: test.backend.lease,
                context: test.panel.actions.connectionContext,
                active: test.panel.actions.opened,
                pendingChoice: test.panel.actions.connectionPending
            };
        }
    }
    SignalSpy {
        id: externalSpy
        target: test.panel
        signalName: "actionRequested"
    }
    Component {
        id: sample
        NetworkPanelFixture {}
    }
    Component {
        id: standaloneActions
        NetworkActions {
            controller: test.backend
        }
    }
    Component {
        id: boundedHost
        PanelPopupFrame {
            width: 360
            height: 240
            contentComponent: Component {
                NetworkMenu {
                    controller: test.backend
                    networkState: test.panel ? test.panel.networkState : ({
                            connections: []
                        })
                }
            }
        }
    }
    Component {
        id: ordinaryAction
        PopupActionRow {
            width: 248
            text: "Ordinary action with a long wrapping label"
            animationsEnabled: false
        }
    }
    function test_ordinary_action_content_geometry() {
        const command = createTemporaryObject(ordinaryAction, test);
        verify(waitForRendering(command));
        Geometry.inset(test, command.label, command.background, Style.innerInset, Style.smallSpacing);
        Geometry.inset(test, command.background, command, 0, 0);
        verify(command.height >= 36);
        verify(command.label.height >= command.label.implicitHeight);
    }
    function test_picker_activation_modalities_data() {
        const cases = [];
        for (const saved of [false, true])
            for (const key of [0, Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space])
                cases.push({tag: (saved ? "saved-" : "nearby-") + key, saved: saved, key: key});
        return cases;
    }
    function test_picker_activation_modalities(data) {
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[1].saved = data.saved;
        snapshot.entries[1].known = data.saved ? "/known/guest" : "";
        backend.snapshot = snapshot;
        picker();
        const command = row("/network/guest").command;
        command.forceActiveFocus(Qt.TabFocusReason);
        compare(backend.calls.length, 0);
        if (data.key)
            keyClick(data.key);
        else
            mouseClick(command);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "connect");
        compare(backend.calls[0].target, "/network/guest");
        verify(command.pending);
        keyClick(Qt.Key_Return);
        mouseClick(command);
        compare(backend.calls.length, 1);
        verify(!command.current);
    }
    function test_choice_revalidates_every_stale_target_condition() {
        picker();
        const original = JSON.parse(JSON.stringify(backend.snapshot));
        for (const change of [{available: false}, {blocked: true}, {security: "8021x"}, {security: "unknown"}, {connected: true}, null]) {
            const snapshot = JSON.parse(JSON.stringify(original));
            if (change)
                Object.assign(snapshot.entries[1], change);
            else
                snapshot.entries = snapshot.entries.filter(entry => entry.path !== "/network/guest");
            backend.snapshot = snapshot;
            panel.actions.connectEntry("/network/guest");
            compare(backend.calls.length, 0, JSON.stringify(change));
        }
    }
    function test_foreign_prompt_lease_clears_draft_and_cannot_respond() {
        connectPrompt("owned");
        const field = item("passwordField");
        compare(field.echoMode, TextInput.Password);
        field.text = "synthetic-only";
        backend.prompt = Object.assign({}, backend.prompt, {lease: "foreign"});
        tryCompare(field, "text", "");
        verify(!panel.actions.prompt);
        verify(!item("credentials").showing);
        panel.actions.respond("owned", "synthetic-only");
        compare(backend.responses, 0);
        compare(backend.calls.length, 1);
    }
    function test_picker_mapped_geometry_data() {
        const cases = [];
        for (const state of ["current", "available", "saved"])
            for (const scale of [1, 1.25])
                cases.push({tag: state + "-" + scale, state: state, scale: scale});
        return cases;
    }
    function test_picker_mapped_geometry(data) {
        fixture.width = data.scale > 1 ? 280 : 360;
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        const path = data.state === "current" ? "/network/studio" : "/network/guest";
        const entry = snapshot.entries.find(entry => entry.path === path);
        entry.name = "Example Wi-Fi with a very long network name that exceeds every row";
        entry.saved = data.state !== "available";
        entry.known = entry.saved ? "/known/geometry" : "";
        entry.security = data.state === "available" && data.scale > 1 ? "8021x" : "psk";
        backend.snapshot = snapshot;
        picker();
        const command = row(path).command;
        const label = command.nameLabel;
        const metadata = command.statusLabel;
        label.font.pixelSize *= data.scale;
        metadata.font.pixelSize *= data.scale;
        verify(waitForRendering(command));
        const paint = Geometry.bounds(command.background, command);
        compare(paint.left, -Style.popupQuietPaintInsetX);
        compare(paint.right, command.width + Style.popupQuietPaintInsetX);
        compare(paint.top, 0);
        compare(paint.bottom, command.height);
        Geometry.inset(test, label, command, 0, Style.spaceRelated);
        Geometry.inset(test, metadata, command, 0, Style.spaceRelated);
        Geometry.inset(test, label, command.background, Style.popupQuietPaintInsetX, Style.spaceRelated);
        Geometry.inset(test, metadata, command.background, Style.popupQuietPaintInsetX, Style.spaceRelated);
        Geometry.gap(test, label, metadata, command, Style.spaceAttached, true);
        compare(label.mapToItem(fixture, 0, 0).x, Style.outerInset);
        compare(label.elide, Text.ElideRight);
        verify(label.truncated);
        verify(metadata.height >= metadata.implicitHeight);
        verify(command.height >= command.baseHeight);
        if (data.scale === 1)
            verify(command.height >= 52 && command.height <= 56);
        compare(command.menu.visible, entry.saved);
        compare(backend.calls.length, 0);
        if (data.state === "current") {
            command.animationsEnabled = false;
            command.forceActiveFocus(Qt.TabFocusReason);
            const ring = findChild(command.background, "popupFocusRing");
            verify(command.visualFocus && ring.visible);
            Qt.callLater(() => fixture.Window.window.update());
            verify(waitForRendering(command));
            const focused = grabImage(fixture);
            panel.forceActiveFocus(Qt.OtherFocusReason);
            mouseClick(command);
            mouseMove(test, 399, 1799);
            verify(!command.visualFocus && !ring.visible);
            Qt.callLater(() => fixture.Window.window.update());
            verify(waitForRendering(command));
            verify(!focused.equals(grabImage(fixture)));
            keyClick(Qt.Key_Space);
            compare(backend.calls.length, 0);
            verify(command.current);
        }
    }
    function test_short_host_endpoints_reset_and_inventory_shrink_clamp() {
        panel.closed();
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries = [];
        for (let i = 0; i < 8; ++i)
            snapshot.entries.push({path: "/saved/" + i, adapter: "/adapter/one", name: "Saved " + i, saved: true, known: "/known/" + i, available: true, connected: false, security: "psk", signal: 60});
        backend.snapshot = snapshot;
        const host = createTemporaryObject(boundedHost, test, {height: 200, animationsEnabled: false});
        host.menu.animationsEnabled = false;
        host.menu.reset();
        host.menu.chooseNetwork();
        backend.ack();
        wait(20);
        const viewport = findChild(host, "popupViewport");
        const inventory = findChild(host.menu, "networkInventory");
        const commands = namedItems(host.menu, "nearbyEntry");
        const bounds = Geometry.bounds(viewport, host);
        compare(bounds.left, Style.popupFeedbackClearance);
        compare(bounds.right, host.width - Style.popupFeedbackClearance);
        compare(bounds.top, Style.outerInset);
        compare(bounds.bottom, host.height - Style.outerInset);
        compare(host.menu.mapToItem(host, 0, 0).x, Style.outerInset);
        compare(host.menu.width, host.width - 2 * Style.outerInset);
        verify(viewport.contentHeight > viewport.height);
        host.menu.revealItem(commands[0]);
        wait(20);
        Geometry.inset(test, commands[0], viewport, 0, 0);
        inventory.contentY = Math.max(0, inventory.contentHeight - inventory.height);
        for (let i = 0; i < 20; ++i)
            mouseWheel(viewport, viewport.width / 2, viewport.height / 2, 0, -120);
        verify(waitForRendering(host));
        Geometry.inset(test, commands[7], viewport, 0, 0);
        const previousHeight = viewport.contentHeight;
        mouseMove(test, 399, 1799);
        backend.snapshot = Object.assign({}, snapshot, {entries: snapshot.entries.slice(0, 1)});
        tryVerify(() => viewport.contentHeight < previousHeight);
        verify(viewport.contentY <= Math.max(0, viewport.contentHeight - viewport.height));
        verify(inventory.contentY <= Math.max(0, inventory.contentHeight - inventory.height));
        host.menu.back();
        host.resetScroll();
        compare(viewport.contentY, 0);
        compare(backend.calls.length, 1);
        host.menu.closed();
    }
    function test_overview_complete_ipv4_requires_exact_raw_ssid_and_interface() {
        const ssid = " Studio  network ";
        const ipv6 = "2001:db8:1234:5678:90ab:cdef:1234:5678/128";
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[0].name = ssid;
        backend.snapshot = snapshot;
        const state = JSON.parse(JSON.stringify(panel.networkState));
        Object.assign(state.connections[1], {ssid: ssid, ipv4: ["198.51.100.8/24", "198.51.100.9/24"], ipv6: [ipv6]});
        panel.networkState = state;
        const wifi = item("wifiConnection");
        verify(wifi.visible);
        const values = namedItems(wifi, "propertyValue");
        verify(values.some(value => value.visible && value.text === "198.51.100.8/24, 198.51.100.9/24"));
        verify(!values.some(value => value.visible && value.text === ipv6));
        compare(findChild(wifi, "connectionSummaryText").text, ssid);
        for (const mismatch of [{ssid: "Studio network"}, {interface: "wlan1"}]) {
            const changed = JSON.parse(JSON.stringify(state));
            Object.assign(changed.connections[1], mismatch);
            panel.networkState = changed;
            verify(!panel.wifiConnection);
            verify(!namedItems(wifi, "propertyValue").some(value => value.visible && value.text.includes("198.51.100.8")));
        }
        compare(backend.calls.length, 0);
    }
    function test_corner_rollback_keeps_switch_contour_and_selectable_summary() {
        panel.closed();
        const host = createTemporaryObject(boundedHost, test, {animationsEnabled: false});
        host.menu.animationsEnabled = false;
        host.menu.reset();
        host.menu.overflowMenu.clicked();
        tryVerify(() => !!findChild(host.menu.overflowMenu.menuContent, "advancedAction"));
        const advanced = findChild(host.menu.overflowMenu.menuContent, "advancedAction");
        const power = findChild(host.menu, "wifiPower");
        const summary = findChild(findChild(host.menu, "wifiConnection"), "connectionSummaryText");
        compare(host.radius, 8);
        compare(advanced.background.radius, 4);
        compare(power.background.width, 40);
        compare(power.background.height, 22.5);
        compare(power.background.radius, 11.25);
        compare(summary.text, "Studio");
        verify(summary.readOnly);
        compare(summary.font.family, host.menu.font.family);
        host.menu.cornerScale = 0;
        compare(host.radius, 0);
        compare(advanced.background.radius, 0);
        compare(power.background.radius, 11.25);
        host.menu.closed();
    }
    function init() {
        failOnWarning(/TypeError|Binding loop detected/);
        fixture = createTemporaryObject(sample, test);
        verify(fixture);
        panel = fixture.panel;
        backend = fixture.backend;
        panel.reset();
        externalSpy.clear();
        handoffState = null;
        wait(20);
    }
    function cleanup() {
        panel.closed();
    }
    Component {
        id: portalFixture
        QtObject {
            property string state: "portal"
            property string networkInterface: "wlan0"
            property var associations: ({
                    wlan0: {
                        name: "Studio"
                    }
                })
            property bool started: true
            property int launches: 0
            property int openings: 0
            function openSignIn() {
                launches++;
                return started;
            }
            function opened() {
                openings++;
            }
        }
    }
    SignalSpy {
        id: portalClose
        target: test.panel
        signalName: "closePopupRequested"
    }
    function test_portal_command_arrives_after_choose_without_moving_targets() {
        const choose = item("chooseNetworkAction");
        const heading = item("wifiHeading");
        const original = [choose.mapToItem(panel, 0, 0).y, heading.mapToItem(panel, 0, 0).y];
        const probe = createTemporaryObject(portalFixture, test);
        panel.portalProbe = probe;
        tryCompare(item("wifiPrimaryBadge"), "text", "Sign-in required");
        compare(panel.announcement, "Wi-Fi needs sign-in");
        const command = item("openSignInPage");
        tryVerify(() => command.visible);
        wait(20);
        compare([choose.mapToItem(panel, 0, 0).y, heading.mapToItem(panel, 0, 0).y], original);
        compare(command.mapToItem(panel, 0, 0).y - choose.mapToItem(panel, 0, choose.height).y, Style.spaceRelated);
        compare(command.label.mapToItem(panel, 0, 0).x, choose.label.mapToItem(panel, 0, 0).x);
        compare(command.Accessible.description, "In your browser");
        choose.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        verify(command.activeFocus);
        panel.announcement = "unchanged";
        probe.state = "portal";
        compare(panel.announcement, "unchanged");
        panel.reset();
        compare(probe.openings, 1);
        panel.chooseNetwork();
        verify(!command.visible);
        verify(!item("portalExitNodePointer").visible);
    }
    function test_portal_handoff_failure_retry_close_and_reset() {
        const probe = createTemporaryObject(portalFixture, test);
        panel.portalProbe = probe;
        probe.started = false;
        portalClose.clear();
        mouseClick(item("openSignInPage"));
        compare(probe.launches, 1);
        compare(portalClose.count, 0);
        verify(item("portalLaunchError").visible);
        compare(item("portalLaunchError").text, "Could not open the sign-in page.");
        compare(item("portalLaunchError").color, PopupStyle.error);
        panel.reset();
        verify(!item("portalLaunchError").visible);
        mouseClick(item("openSignInPage"));
        verify(item("portalLaunchError").visible);
        probe.started = true;
        mouseClick(item("openSignInPage"));
        compare(probe.launches, 3);
        compare(portalClose.count, 1);
        verify(!item("portalLaunchError").visible);
    }
    function test_portal_discovered_in_picker_announces_when_overview_returns() {
        panel.chooseNetwork();
        panel.portalProbe = createTemporaryObject(portalFixture, test);
        compare(panel.announcement, "");
        panel.back();
        compare(panel.announcement, "Wi-Fi needs sign-in");
        compare(item("wifiHeading").parent.parent.Accessible.name, "Wi-Fi, Sign-in required");
    }
    function test_portal_result_cannot_label_another_association_on_the_same_interface() {
        const probe = createTemporaryObject(portalFixture, test);
        panel.portalProbe = probe;
        const value = JSON.parse(JSON.stringify(backend.snapshot));
        value.entries[0].name = "New association";
        backend.snapshot = value;
        compare(panel.wifiSsid, "New association");
        verify(!item("openSignInPage").visible);
        verify(panel.wifiPhase !== "Sign-in required");
        probe.associations = {
            wlan0: {
                name: "New association"
            }
        };
        compare(panel.wifiPhase, "Sign-in required");
    }
    function test_portal_exit_node_pointer_requires_current_connected_or_connecting_state() {
        panel.portalProbe = createTemporaryObject(portalFixture, test);
        for (const phase of ["connected", "connecting", "disconnected"]) {
            panel.vpnState = {
                available: true,
                snapshot: {
                    exitNode: "exit",
                    tailscale: phase
                }
            };
            compare(item("portalExitNodePointer").visible, phase !== "disconnected");
            compare(item("openSignInPage").visible, phase === "disconnected");
        }
        compare(item("portalExitNodePointer").text, "Turn off Tailscale's exit node to sign in.");
        compare(item("portalExitNodePointer").color, PopupStyle.secondary);
        panel.vpnState = {
            available: false,
            snapshot: {
                exitNode: "exit",
                tailscale: "connected"
            }
        };
        verify(item("openSignInPage").visible);
        panel.vpnState = {
            available: true,
            snapshot: {
                exitNode: "",
                tailscale: "connected"
            }
        };
        verify(item("openSignInPage").visible);
    }
    function test_portal_state_and_interface_scope_and_heading_precedence() {
        const probe = createTemporaryObject(portalFixture, test);
        panel.portalProbe = probe;
        for (const state of ["off", "idle", "probing", "online", "unknown"]) {
            probe.state = state;
            verify(!item("openSignInPage").visible);
            verify(item("wifiPrimaryBadge").text !== "Sign-in required");
        }
        probe.state = "portal";
        probe.networkInterface = "wlan1";
        verify(!item("openSignInPage").visible);
        probe.networkInterface = "wlan0";
        compare(panel.wifiPhase, "Sign-in required");
        const original = JSON.parse(JSON.stringify(backend.snapshot));
        for (const entry of [
            {
                state: "disconnected",
                connected: false,
                blocked: null,
                expected: "Disconnected"
            },
            {
                state: "connected",
                connected: true,
                blocked: "hard",
                expected: "Blocked"
            },
            {
                state: "connecting",
                connected: false,
                blocked: null,
                expected: "Joining…"
            }
        ]) {
            const value = JSON.parse(JSON.stringify(original));
            Object.assign(value.adapters[0], entry);
            backend.snapshot = value;
            compare(panel.wifiPhase, entry.expected);
        }
        backend.snapshot = original;
        mouseClick(item("wifiPower"));
        compare(panel.wifiPhase, "Turning off…");
    }
    function namedItems(parent, name) {
        let result = [];
        for (const child of parent.children) {
            if (child.objectName === name)
                result.push(child);
            result = result.concat(namedItems(child, name));
        }
        return result;
    }
    function item(name) {
        if (name === "backAction")
            name = "headerPrevious";
        const result = findChild(panel, name);
        verify(result, name);
        return result;
    }
    function row(path) {
        const result = namedItems(panel, "nearbyRow").find(row => row.entry && row.entry.path === path);
        verify(result, path);
        return result;
    }
    function settingsCommand() {
        verify(panel.overflowMenu);
        if (!panel.overflowMenu.opened)
            mouseClick(item("networkOverflow"));
        tryVerify(() => !!panel.dropdownSurface);
        const command = findChild(panel, "advancedAction") || findChild(panel.dropdownSurface.parent, "advancedAction");
        verify(command, "Network settings dropdown command");
        verify(command.visible && command.enabled);
        return command;
    }
    function addSecondAdapter() {
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.adapters.push({
            path: "/adapter/two",
            name: "wlan1",
            powered: false
        });
        snapshot.entries.push({
            path: "/network/second",
            known: "",
            adapter: "/adapter/two",
            name: "Second network",
            security: "open",
            available: true
        });
        backend.snapshot = snapshot;
        wait(20);
    }
    function activateAdapter(path) {
        panel.actions.selectAdapter(path);
        wait(20);
    }
    function picker() {
        panel.navigationFocusReason = Qt.TabFocusReason;
        panel.chooseNetwork();
        backend.ack();
        wait(20);
        backend.calls = [];
    }
    function connectPrompt(id) {
        if (!panel.picking)
            picker();
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries.find(entry => entry.path === "/network/guest").security = "psk";
        backend.snapshot = snapshot;
        panel.actions.connectEntry("/network/guest");
        backend.prompt = backend.promptFor(id || "password", "Guest");
        tryVerify(() => item("credentials").showing && item("passwordField").activeFocus);
        wait(20);
    }
    function adapterState(changes) {
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        Object.assign(snapshot.adapters[0], changes);
        backend.snapshot = snapshot;
    }
    function test_overview_docking_and_other_links_never_move_wifi_or_choose() {
        const headingY = item("wifiHeading").mapToItem(panel, 0, 0).y;
        const chooseY = item("chooseNetworkAction").mapToItem(panel, 0, 0).y;
        const state = JSON.parse(JSON.stringify(panel.networkState));
        state.connections = state.connections.filter(c => c.kind === "wifi");
        panel.networkState = state;
        wait(20);
        compare(item("wifiHeading").mapToItem(panel, 0, 0).y, headingY);
        compare(item("chooseNetworkAction").mapToItem(panel, 0, 0).y, chooseY);
        compare(item("wifiPrimaryBadge").text, "");
        state.connections.push({kind: "other", interface: "wwan0", ipv4: ["192.0.2.2/24"], primaryFamilies: [4]});
        panel.networkState = JSON.parse(JSON.stringify(state));
        wait(20);
        const card = item("connectionCard");
        compare(findChild(card, "connectionHeading").text, "wwan0");
        compare(namedItems(card, "propertyLabel").filter(label => label.visible).map(label => label.text), ["IPv4"]);
        compare(item("chooseNetworkAction").mapToItem(panel, 0, 0).y, chooseY);
        compare(item("networkStatus").text, "");
        verify(card.mapToItem(panel, 0, 0).y > chooseY);
    }
    function test_source_disagreement_prefers_controller_and_reserves_disconnect_lane() {
        const pill = item("disconnectAction");
        const ssid = findChild(item("wifiConnection"), "connectionSummaryText");
        const width = ssid.width;
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[0].name = "Maple Street 5G";
        backend.snapshot = snapshot;
        compare(ssid.text, "Maple Street 5G");
        compare(item("wifiState").text, "Details unknown");
        verify(namedItems(item("wifiConnection"), "propertyValue").every(value => !value.visible));
        verify(pill.visible);
        adapterState({state: "connecting", connected: false});
        compare(item("wifiPrimaryBadge").text, "Joining…");
        verify(!pill.visible);
        compare(ssid.width, width);
        backend.ready = false;
        compare(ssid.text, "Studio");
        compare(ssid.width, width);
        verify(!pill.visible);
        backend.unavailable = true;
        compare(ssid.width, width);
        panel.controller = null;
        wait(20);
        verify(ssid.width > width);
        compare(item("chooseNetworkAction").text, "Open Network settings");
        verify(!item("wifiState").visible);
    }
    function test_degraded_overview_is_steady_through_failed_starts_and_recovers() {
        backend.ready = false;
        compare(item("wifiPower").powered, null);
        compare(item("networkStatus").text, "");
        backend.unavailable = true;
        for (let attempt = 0; attempt < 3; attempt++) {
            backend.errorText = "Wireless controller unavailable; use external controls.";
            wait(20);
            verify(!item("wifiPower").visible);
            compare(item("wifiState").text, "Wi-Fi controls unavailable");
            compare(item("chooseNetworkAction").text, "Open Network settings");
            verify(item("wifiConnection").visible);
        }
        backend.unavailable = false;
        backend.ready = true;
        verify(item("wifiPower").visible && item("wifiPower").enabled);
        compare(item("chooseNetworkAction").text, "Choose network");
        verify(!item("wifiState").visible);
    }
    function test_blocked_overview_data() {
        return [{tag: "soft", block: "soft", command: "Unblock in Network settings", line: ""},
                {tag: "hard", block: "hard", command: "", line: "Use the Wi-Fi hardware switch or key."},
                {tag: "both", block: "both", command: "", line: "Use the Wi-Fi hardware switch or key."}];
    }
    function test_blocked_overview(data) {
        adapterState({blocked: data.block, powered: false, connected: false, network: null});
        compare(item("wifiPrimaryBadge").text, "Blocked");
        const power = item("wifiPower");
        verify(power.visible && !power.enabled && power.powered === false);
        verify(!item("switchUnknown").visible);
        compare(item("wifiState").text, data.line);
        compare(item("chooseNetworkAction").text, data.command);
        compare(item("chooseNetworkAction").visible, data.command.length > 0);
        if (data.block !== "soft")
            compare(power.Accessible.description, "Blocked. Use the Wi-Fi hardware switch or key.");
        panel.focusSafe();
        verify(data.block === "soft" ? item("chooseNetworkAction").activeFocus : item("networkOverflow").activeFocus);
        compare(backend.calls.length, 0);
    }
    function test_current_monitor_without_route_has_disconnected_art_not_unknown() {
        panel.networkState = {available: true, primaryInterface: "", connections: []};
        const icon = item("networkHeaderIcon");
        compare(icon.networkState.available, true);
        compare(icon.networkState.kind, "wifi");
        compare(icon.waves, 0);
        compare(item("networkStatus").text, "");
        panel.networkState = {available: false, connections: []};
        compare(icon.networkState.available, false);
        compare(item("networkStatus").text, "Unknown");
    }
    function test_radio_unavailable_power_on_failure_has_settings_recovery() {
        adapterState({powered: false, connected: false, state: "disconnected", network: null});
        mouseClick(item("wifiPower"));
        compare(item("wifiPrimaryBadge").text, "Turning on…");
        backend.errorCode = "NotAvailable";
        backend.errorText = "Radio unavailable";
        backend.ack();
        tryCompare(item("overviewFeedback"), "text", "Could not turn Wi-Fi on: radio unavailable.");
        verify(!item("wifiPower").checked);
        verify(item("chooseNetworkAction").visible);
        compare(item("chooseNetworkAction").text, "Open Network settings");
        mouseClick(item("chooseNetworkAction"));
        compare(externalSpy.count, 1);
        compare(backend.calls.length, 1);
    }
    function test_long_ssid_wraps_beside_pill_without_moving_its_first_line() {
        const pill = item("disconnectAction");
        const ssid = findChild(item("wifiConnection"), "connectionSummaryText");
        const pillY = pill.mapToItem(panel, 0, 0).y;
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[0].name = "W".repeat(32);
        const state = JSON.parse(JSON.stringify(panel.networkState));
        state.connections[1].ssid = snapshot.entries[0].name;
        backend.snapshot = snapshot;
        panel.networkState = state;
        wait(20);
        verify(ssid.lineCount > 1);
        compare(ssid.text, snapshot.entries[0].name);
        compare(pill.mapToItem(panel, 0, 0).y, pillY);
        verify(ssid.mapToItem(panel, ssid.width, 0).x < pill.mapToItem(panel, 0, 0).x);
        verify(ssid.height >= ssid.contentHeight);
        verify(ssid.mapToItem(panel, 0, ssid.height).y <= item("wifiConnection").mapToItem(panel, 0, item("wifiConnection").height).y);
    }
    function test_handoff_failure_is_mapped_before_reset_and_clears_with_runner_data() {
        return [{tag: "start", failure: "start", text: "Could not open Network settings."},
                {tag: "exit", failure: "exit", text: "Network settings exited with an error."}];
    }
    function test_handoff_failure_is_mapped_before_reset_and_clears_with_runner(data) {
        panel.failure = data.failure;
        const error = item("networkHandoffError");
        compare(error.text, data.text);
        verify(error.visible);
        compare(error.color, PopupStyle.error);
        panel.reset();
        compare(error.text, data.text);
        panel.failure = "";
        verify(!error.visible);
    }
    function test_keyboard_reset_safe_targets_have_first_focus_ring_and_pointer_reset_clears_it_data() {
        return [{tag: "choose", state: "on", target: "chooseNetworkAction"},
                {tag: "power", state: "off", target: "wifiPower"},
                {tag: "overflow", state: "absent", target: "networkOverflow"},
                {tag: "settings", state: "controller-absent", target: "chooseNetworkAction"}];
    }
    function test_keyboard_reset_safe_targets_have_first_focus_ring_and_pointer_reset_clears_it(data) {
        if (data.state === "off")
            adapterState({powered: false, connected: false, state: "disconnected", network: null});
        else if (data.state === "absent")
            backend.snapshot = {adapters: [], entries: []};
        else if (data.state === "controller-absent")
            panel.controller = null;
        panel.reset(true);
        const target = item(data.target);
        tryVerify(() => target.activeFocus);
        compare(target.focusReason, Qt.TabFocusReason);
        verify(target.visualFocus);
        const ring = findChild(target, "popupFocusRing");
        verify(ring && ring.visible);
        compare(panel.actions.page, "overview");
        compare(backend.calls, []);
        panel.reset(false);
        tryVerify(() => target.activeFocus);
        compare(target.focusReason, Qt.OtherFocusReason);
        verify(!target.visualFocus);
        verify(!ring.visible);
        compare(backend.calls, []);
    }
    function test_overview_focus_order_and_track_and_pill_ink_edges() {
        panel.reset(true);
        tryVerify(() => item("chooseNetworkAction").activeFocus);
        verify(item("chooseNetworkAction").visualFocus);
        item("networkOverflow").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        verify(item("wifiPower").activeFocus);
        keyClick(Qt.Key_Tab);
        verify(item("disconnectAction").activeFocus);
        keyClick(Qt.Key_Tab);
        verify(item("chooseNetworkAction").activeFocus);
        const track = item("switchTrack");
        fuzzyCompare(track.mapToItem(panel, track.width, 0).x, panel.width, 0.1);
        const pill = item("disconnectAction");
        fuzzyCompare(pill.background.mapToItem(panel, pill.background.width, 0).x, panel.width, 0.1);
        compare(pill.height, Style.popupTrailingActionWidth);
        compare(pill.background.height, pill.height - 4);
        panel.reset(false);
        tryVerify(() => item("chooseNetworkAction").activeFocus);
        verify(!item("chooseNetworkAction").visualFocus);
        adapterState({powered: false, connected: false, state: "disconnected", network: null});
        panel.focusSafe();
        verify(item("wifiPower").activeFocus);
        backend.snapshot = {adapters: [], entries: []};
        panel.focusSafe();
        verify(item("networkOverflow").activeFocus);
        compare(item("wifiState").text, "No Wi-Fi adapter");
    }
    function test_disconnect_pending_verb_and_confirmation_guard() {
        const pill = item("disconnectAction");
        const choose = item("chooseNetworkAction");
        pill.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "disconnect");
        verify(pill.pending && choose.enabled && item("wifiPower").enabled);
        compare(pill.Accessible.description, "Pending");
        compare(pill.label.text, "Disconnect");
        const width = pill.width;
        wait(100);
        compare(pill.label.text, "Disconnect");
        tryCompare(pill.label, "text", "Disconnecting…");
        compare(pill.Accessible.description, "Disconnecting…");
        compare(pill.width, width);
        keyClick(Qt.Key_Return);
        compare(backend.calls.length, 1);
        adapterState({connected: false, state: "disconnected", network: null});
        verify(item("wifiConnection").visible, "Readback alone must not settle the request");
        backend.ack();
        tryVerify(() => !item("wifiConnection").visible);
        compare(item("wifiPrimaryBadge").text, "Disconnected");
        tryVerify(() => choose.activeFocus);
        compare(panel.announcement, "Disconnected from Studio");
    }
    function test_disconnect_fast_confirmation_guards_second_pointer_click() {
        const pill = item("disconnectAction");
        const choose = item("chooseNetworkAction");
        mouseClick(pill);
        adapterState({connected: false, state: "disconnected", network: null});
        backend.ack();
        tryVerify(() => !item("wifiConnection").visible);
        mouseClick(choose);
        verify(!panel.picking);
        compare(backend.calls.length, 1);
    }
    function test_disconnect_pending_never_retains_facts_after_their_source_is_lost() {
        mouseClick(item("disconnectAction"));
        panel.networkState = {available: false, connections: []};
        const wifi = item("wifiConnection");
        verify(wifi.visible, "The controller still owns the current subject");
        verify(namedItems(wifi, "propertyValue").every(value => !value.visible));
        compare(item("wifiState").text, "Details unknown");
        backend.ready = false;
        verify(!wifi.visible, "Neither source can now name the subject");
        backend.ack();
        compare(panel.announcement, "");
    }
    function test_disconnect_failure_keeps_pill_y_and_maps_code_data() {
        return [{tag: "failed", code: "Failed", text: "Could not disconnect."},
                {tag: "permission", code: "PermissionDenied", text: "Not allowed by the wireless service."},
                {tag: "deadline", code: "Deadline", text: "Not confirmed. It may still disconnect."},
                {tag: "readback", code: "Unconfirmed", text: "Not confirmed. It may still disconnect."},
                {tag: "restart", code: "ServiceRestarted", text: "Wi-Fi service restarted. Try again."}];
    }
    function test_disconnect_failure_keeps_pill_y_and_maps_code(data) {
        const pill = item("disconnectAction");
        const y = pill.mapToItem(panel, 0, 0).y;
        mouseClick(pill);
        backend.errorCode = data.code;
        backend.errorText = "Diagnostic only";
        backend.ack();
        tryCompare(panel, "disconnectError", data.text);
        const error = findChild(item("wifiConnection"), "disconnectFeedback");
        verify(error.visible);
        compare(error.text, data.text);
        compare(error.color, PopupStyle.error);
        compare(pill.mapToItem(panel, 0, 0).y, y);
        compare(error.mapToItem(panel, 0, 0).x, 0);
        mouseClick(pill);
        compare(panel.disconnectError, "");
        compare(backend.calls.length, 2);
    }
    function test_power_phrase_blocks_dependent_commands_and_queues_behind_disconnect() {
        mouseClick(item("disconnectAction"));
        mouseClick(item("wifiPower"));
        compare(item("wifiPrimaryBadge").text, "Turning off…");
        verify(!item("disconnectAction").enabled && !item("chooseNetworkAction").enabled);
        verify(item("wifiConnection").visible);
        compare(backend.calls.length, 1);
        adapterState({connected: false, state: "disconnected", network: null});
        backend.ack();
        compare(backend.calls.length, 2);
        compare(backend.calls[1].action, "power");
        compare(backend.calls[1].value, false);
        compare(panel.announcement, "Disconnected from Studio");
    }
    function test_overview_and_first_adapter_stable_without_scanning() {
        compare(panel.actions.page, "overview");
        compare(namedItems(panel, "nearbyEntry").length, 0);
        compare(backend.calls.length, 0);
        verify(!findChild(panel, "adapterChoice"));
        addSecondAdapter();
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.adapters.reverse();
        backend.snapshot = snapshot;
        compare(panel.actions.adapterPath, "/adapter/one");
        compare(item("wifiPower").interfaceName, "wlan0");
        verify(settingsCommand().enabled);
        compare(backend.calls.length, 0);
        panel.reset();
        compare(panel.actions.adapterPath, "/adapter/one");
        snapshot.adapters = snapshot.adapters.filter(a => a.path !== "/adapter/one");
        backend.snapshot = JSON.parse(JSON.stringify(snapshot));
        tryCompare(panel.actions, "adapterPath", "/adapter/two");
        verify(!item("wifiConnection").visible);
        compare(item("wifiState").text, "");
        verify(!item("chooseNetworkAction").visible);
        verify(!item("wifiPower").checked);
        compare(backend.calls.length, 0);
    }
    function test_task_and_prompt_motion_keeps_immediate_cancellation() {
        panel.closed();
        const frame = createTemporaryObject(boundedHost, test);
        const menu = frame.menu;
        menu.reset();
        const task = findChild(frame, "taskEntrance");
        menu.chooseNetwork();
        verify(menu.picking);
        compare(task.amount, 0);
        compare(backend.calls[backend.calls.length - 1].action, "scan");
        tryVerify(() => task.amount > 0 && task.amount < 1);
        tryCompare(task, "amount", 1);
        menu.closed();
        panel.reset();
        panel.animationsEnabled = true;
        connectPrompt("motion-password");
        const entrance = item("credentialEntrance");
        const password = item("passwordField");
        verify(entrance.running && entrance.amount < 1);
        password.text = "fixture-secret";
        tryVerify(() => entrance.amount > 0 && entrance.amount < 1);
        panel.actions.cancel();
        compare(password.text, "");
        verify(!item("credentials").visible);
        panel.animationsEnabled = false;
        compare(entrance.amount, 1);
    }
    function test_only_quick_connection_tasks_are_present() {
        for (const name of ["peerTabs", "peerChoice", "nearbyTab", "savedTab", "savedEntry", "forgetAction", "manualAction", "ssidField", "securityChoice", "adapterChoice", "confirmHidden", "connectionDetails", "connectionSummary"])
            verify(!findChild(panel, name), name);
        compare(namedItems(panel, "passwordField").length, 1);
        compare(namedItems(panel, "connectionCard").filter(card => card.visible).length, 1);
        verify(item("wifiConnection").visible);
        verify(!findChild(panel, "headerPrevious"));
        verify(item("networkOverflow").visible);
        compare(item("chooseNetworkAction").text, "Choose network");
        compare(settingsCommand().text, "Network settings");
    }
    function test_initial_adapter_is_inventory_first_not_preferred_or_sorted() {
        addSecondAdapter();
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.adapters[0].name = "wlan9";
        backend.snapshot = snapshot;
        panel.closed();
        const actions = createTemporaryObject(standaloneActions, test);
        actions.open();
        compare(actions.adapterPath, "/adapter/one");
        compare(actions.adapter.name, "wlan9");
        compare(backend.calls.length, 0);
        actions.close();
    }
    function test_details_format_unknown_off_disconnected_and_stale_readings() {
        const wifi = item("wifiConnection");
        function properties(group) {
            const values = namedItems(group, "propertyValue");
            return values.filter(value => value.visible).map(value => value.text);
        }
        compare(properties(item("connectionCard")), ["192.0.2.10/24", "1000 Mb/s"]);
        compare(properties(wifi), ["198.51.100.8/24", "82%", "5.18 GHz", "866.7 Mb/s", "780 Mb/s"]);
        compare(namedItems(item("connectionCard"), "propertyLabel").filter(label => label.visible).map(label => label.text), ["IPv4", "Link speed"]);
        compare(namedItems(wifi, "propertyLabel").filter(label => label.visible).map(label => label.text), ["IPv4", "Signal", "Frequency", "Tx link rate", "Rx link rate"]);
        verify(namedItems(panel, "propertyLabel").every(label => label.text !== "Interface"));
        const state = JSON.parse(JSON.stringify(panel.networkState));
        state.connections[1].signal = null;
        state.connections[1].frequencyMHz = null;
        state.connections[1].txBitrateMbps = null;
        state.connections[1].rxBitrateMbps = null;
        state.connections[1].ipv4 = [];
        panel.networkState = state;
        compare(properties(wifi), ["No IPv4", "Unknown", "Unknown", "Unknown", "Unknown"]);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.adapters[0].connected = false;
        backend.snapshot = snapshot;
        verify(!wifi.visible);
        compare(item("wifiPrimaryBadge").text, "Disconnected");
        snapshot.adapters[0].powered = false;
        backend.snapshot = JSON.parse(JSON.stringify(snapshot));
        verify(!wifi.visible);
        compare(item("wifiState").text, "");
        compare(item("networkStatus").text, "");
        verify(!item("chooseNetworkAction").visible);
        snapshot.adapters[0].powered = true;
        snapshot.adapters[0].connected = true;
        backend.snapshot = JSON.parse(JSON.stringify(snapshot));
        state.available = false;
        panel.networkState = JSON.parse(JSON.stringify(state));
        verify(wifi.visible);
        compare(item("wifiState").text, "Details unknown");
        state.connections = [];
        panel.networkState = JSON.parse(JSON.stringify(state));
        verify(wifi.visible);
        compare(item("wifiState").text, "Details unknown");
        backend.ready = false;
        verify(!wifi.visible);
        compare(item("wifiState").text, "");
        compare(backend.calls.length, 0);
    }
    function test_removed_adapter_cancels_prompt_without_fallback_scan() {
        addSecondAdapter();
        connectPrompt("removal");
        item("passwordField").text = "synthetic-only";
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.adapters = snapshot.adapters.slice(1);
        backend.snapshot = snapshot;
        tryCompare(panel.actions, "adapterPath", "/adapter/two");
        verify(!panel.actions.connectionContext);
        verify(!backend.prompt);
        compare(item("passwordField").text, "");
        backend.ack();
        wait(20);
        compare(backend.calls.length, 1);
        compare(panel.actions.page, "nearby");
        panel.back();
        verify(!item("wifiConnection").visible);
        compare(item("wifiPower").interfaceName, "wlan1");
    }
    function test_removed_adapter_cancels_dispatched_choice_without_fallback_scan() {
        addSecondAdapter();
        panel.chooseNetwork();
        panel.actions.connectEntry("/network/guest");
        verify(panel.actions.connectionPending);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.adapters = snapshot.adapters.slice(1);
        snapshot.adapters[0].powered = true;
        backend.snapshot = snapshot;
        tryCompare(panel.actions, "adapterPath", "/adapter/two");
        verify(!panel.actions.connectionContext);
        backend.ack();
        wait(20);
        compare(backend.calls.length, 2);
        compare(backend.calls[1].action, "connect");
    }
    function test_controller_removal_clears_prompt_and_never_uses_another_connection() {
        connectPrompt("controller-loss");
        item("passwordField").text = "synthetic-only";
        panel.controller = null;
        wait(20);
        compare(item("passwordField").text, "");
        verify(!panel.actions.prompt);
        compare(backend.lease, "");
        panel.back();
        verify(item("wifiConnection").visible);
        compare(findChild(item("wifiConnection"), "connectionSummaryText").text, "Studio");
        verify(!item("wifiPower").visible);
        verify(settingsCommand().enabled);
    }
    function test_back_clears_inline_secret_without_releasing_foreign_work() {
        connectPrompt("back");
        tryVerify(() => item("passwordField").activeFocus);
        item("passwordField").text = "synthetic-only";
        wait(20);
        mouseClick(item("backAction"));
        compare(panel.actions.page, "overview");
        compare(item("passwordField").text, "");
        verify(!backend.prompt);
        verify(!panel.actions.connectionContext);
        backend.ack();
        panel.chooseNetwork();
        backend.lease = "foreign-owner";
        const cancels = backend.cancels;
        panel.back();
        compare(backend.cancels, cancels);
        compare(backend.lease, "foreign-owner");
    }
    function test_plain_current_row_and_entry_focus_use_shared_palette() {
        picker();
        const current = row("/network/studio").command;
        const entry = row("/network/guest").command;
        current.animationsEnabled = false;
        entry.animationsEnabled = false;
        mouseMove(test, 399, 1799);
        verify(current.enabled);
        compare(current.background.color.a, 0);
        compare(entry.background.color.a, 0);
        entry.forceActiveFocus(Qt.TabFocusReason);
        compare(entry.background.color.a, 0);
        const ring = findChild(entry.background, "popupFocusRing");
        verify(ring.visible);
        verify(ring.inset);
        compare(ring.border.color, Style.focusRingColor);
        compare(entry.nameLabel.color, PopupStyle.foreground);
        const original = PopupStyle.palette;
        PopupStyle.palette = Object.assign({}, original, {
            button: Object.assign({}, original.button, {
                focus: "#334455"
            })
        });
        compare(entry.nameLabel.color, PopupStyle.foreground);
        PopupStyle.palette = original;
        compare(backend.calls.length, 0);
    }
    function test_all_physical_summaries_and_family_primary_are_truthful() {
        const state = JSON.parse(JSON.stringify(panel.networkState));
        state.connections[0].primaryFamilies = [4];
        state.connections[1].primaryFamilies = [6];
        state.connections[0].ipv4.push("192.0.2.11/24");
        panel.networkState = state;
        const cards = namedItems(panel, "connectionCard");
        compare(cards.length, 1);
        verify(cards.every(card => card.visible));
        compare(cards[0].primaryLabel, "Primary IPv4");
        compare(item("wifiPrimaryBadge").text, "Primary IPv6");
        compare(cards[0].addresses, "192.0.2.10/24, 192.0.2.11/24");
        compare(findChild(item("wifiConnection"), "connectionSummaryText").text, "Studio");
        state.connections[1].primaryFamilies = [];
        panel.networkState = JSON.parse(JSON.stringify(state));
        compare(cards[0].primaryLabel, "Primary");
        compare(item("wifiPrimaryBadge").text, "");
        compare(backend.calls.length, 0);
    }
    function test_summary_copy_focus_and_selection_survive_inventory_refresh() {
        const card = namedItems(panel, "connectionCard")[0];
        const text = namedItems(card, "propertyValue")[0];
        compare(text.textFormat, TextEdit.PlainText);
        verify(text.readOnly && text.selectByMouse && text.selectByKeyboard);
        text.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_A, Qt.ControlModifier);
        const selected = text.selectedText;
        compare(selected, card.addresses);
        const state = JSON.parse(JSON.stringify(panel.networkState));
        state.connections[1].signal = 66;
        state.connections.push({
            kind: "ethernet",
            interface: "enp2s0",
            ipv4: []
        });
        panel.networkState = state;
        wait(20);
        compare(namedItems(panel, "connectionCard")[0], card);
        compare(text.selectedText, selected);
        verify(text.activeFocus);
        keyClick(Qt.Key_Menu);
        verify(text.standaloneContextMenu);
        verify(findChild(text.standaloneContextMenu.contentItem, "copyTextAction").enabled);
        text.standaloneContextMenu.close();
    }
    function test_flat_left_edges_hit_targets_and_task_gaps() {
        const summary = namedItems(item("connectionCard"), "propertyLabel")[0];
        fuzzyCompare(summary.mapToItem(panel, 0, 0).x, 0, 0.1);
        verify(!findChild(panel, "networkFooter"));
        const choose = item("chooseNetworkAction");
        verify(summary.mapToItem(panel, 0, 0).y > choose.mapToItem(panel, 0, choose.height).y);
        compare(choose.height, Style.popupDetailTargetHeight);
        verify(choose.width < panel.width);
        verify(choose.flat);
        compare(item("wifiPower").width, 44);
        compare(item("wifiPower").height, 44);
        const overflow = item("networkOverflow");
        compare(overflow.width, 32);
        compare(overflow.height, 32);
        const position = overflow.mapToItem(panel, 0, 0);
        fuzzyCompare(position.x + overflow.width - overflow.inkInsetEnd, panel.width, 0.1);
        verify(position.y >= 0 && position.y + overflow.height <= 44);
        const settings = settingsCommand();
        compare(settings.height, 40, "Settings command width: " + settings.width);
        verify(settings.flat);
        verify(settings.mapToItem(panel, 0, 0).y < summary.mapToItem(panel, 0, 0).y);
        verify(!findChild(panel, "connectionSection"));
        verify(!findChild(panel, "wifiSection"));
    }
    function test_flat_commands_use_surface_inset_and_wrapped_labels_stay_inside() {
        fixture.width = 292;
        const command = settingsCommand();
        command.text = "Advanced network management";
        command.font.pixelSize = 22;
        wait(20);
        const label = command.label;
        const point = label.mapToItem(command, 0, 0);
        compare(point.x, 0);
        compare(label.mapToItem(panel.dropdownSurface, 0, 0).x, 16);
        verify(point.y >= 6);
        verify(point.x + label.width <= command.width + 0.1);
        verify(point.y + label.height <= command.height - 6 + 0.1);
        verify(label.mapToItem(command.background, 0, 0).y >= 2);
        verify(label.mapToItem(command.background, 0, label.height).y <= command.background.height - 2);
        compare(label.horizontalAlignment, Text.AlignLeft);
        panel.closeDropdown();
        picker();
        const entry = row("/network/guest").command;
        compare(entry.nameLabel.horizontalAlignment, Text.AlignLeft);
        compare(backend.calls.length, 0);
    }
    function test_ssid_text_aligns_with_heading_status_and_details() {
        const wifi = item("wifiConnection");
        const ssid = findChild(wifi, "connectionSummaryText");
        const heading = item("wifiHeading");
        wait(20);
        const leading = heading.mapToItem(panel, heading.leftPadding, 0).x;
        compare(leading, 0);
        compare(ssid.font.pixelSize, Style.contentSize);
        compare(heading.font.pixelSize, Style.groupHeadingSize);
        compare(ssid.font.weight, Font.Normal);
        compare(heading.font.weight, Font.DemiBold);
        verify(heading.font.weight > ssid.font.weight);
        const ethernetHeading = findChild(item("connectionCard"), "connectionHeading");
        verify(ethernetHeading.visible);
        compare(ethernetHeading.text, "Ethernet");
        compare(ethernetHeading.font.pixelSize, heading.font.pixelSize);
        compare(ethernetHeading.font.weight, heading.font.weight);
        compare(ethernetHeading.parent.height, Style.popupTrailingActionWidth);
        compare(ethernetHeading.mapToItem(panel, ethernetHeading.leftPadding, 0).x, leading);
        compare(ssid.textFormat, TextEdit.PlainText);
        compare(ssid.background, null);
        verify(ssid.readOnly && ssid.selectByMouse && ssid.selectByKeyboard);
        verify(!ssid.activeFocusOnTab);
        compare(ssid.mapToItem(panel, ssid.positionToRectangle(0).x, 0).x, leading);
        verify(!findChild(wifi, "connectionStatus").visible);
        for (const label of namedItems(wifi, "propertyLabel"))
            compare(label.mapToItem(panel, label.positionToRectangle(0).x, 0).x, leading);
        ssid.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_A, Qt.ControlModifier);
        compare(ssid.selectedText, panel.wifiConnection.ssid);
        keyClick(Qt.Key_X);
        compare(ssid.text, panel.wifiConnection.ssid);
        compare(backend.calls.length, 0);
    }
    function test_failed_wireless_observation_hides_details_and_keeps_settings_available() {
        backend.ready = false;
        verify(!item("wifiPower").enabled);
        compare(item("wifiPower").Accessible.description, "Unknown");
        verify(item("switchUnknown").visible);
        verify(!item("switchTrack").visible);
        compare(panel.connections.length, 2);
        verify(item("wifiConnection").visible);
        compare(findChild(item("wifiConnection"), "connectionSummaryText").text, "Studio");
        compare(item("wifiState").text, "");
        compare(item("networkStatus").text, "");
        compare(item("networkHeaderIcon").networkState.kind, "ethernet");
        verify(settingsCommand().enabled);
        addSecondAdapter();
        compare(panel.actions.adapterPath, "/adapter/one");
        compare(backend.calls.length, 0);
    }
    function test_no_adapter_and_no_networks_keep_advanced_available() {
        backend.snapshot = {
            adapters: [],
            entries: []
        };
        panel.networkState = {
            available: false,
            connections: []
        };
        wait(20);
        verify(!findChild(panel, "adapterChoice"));
        verify(!item("wifiPower").enabled);
        verify(!item("wifiPower").visible);
        compare(item("wifiPower").Accessible.description, "Unknown");
        verify(settingsCommand().enabled);
        compare(item("networkStatus").text, "Unknown");
        compare(backend.calls.length, 0);
    }
    function test_failed_observations_clear_details_and_recover_without_dispatch_data() {
        return [
            {
                tag: "network observer",
                observer: true,
                wireless: false
            },
            {
                tag: "wireless observer",
                observer: false,
                wireless: true
            },
            {
                tag: "both observers",
                observer: true,
                wireless: true
            }
        ];
    }
    function test_failed_observations_clear_details_and_recover_without_dispatch(data) {
        const state = JSON.parse(JSON.stringify(panel.networkState));
        state.connections[0].primaryFamilies = [];
        state.connections[1].primaryFamilies = [4, 6];
        state.primaryInterface = "wlan0";
        state.kind = "wifi";
        panel.networkState = state;
        const wifi = item("wifiConnection");
        const ssid = findChild(wifi, "connectionSummaryText");
        ssid.selectAll();
        compare(ssid.selectedText, "Studio");
        verify(item("wifiPrimaryBadge").visible);
        if (data.observer)
            panel.networkState = Object.assign({}, state, {
                available: false
            });
        if (data.wireless)
            backend.ready = false;
        wait(20);
        compare(item("networkStatus").text, data.observer ? "Unknown" : "");
        compare(item("wifiState").text, data.observer && !data.wireless ? "Details unknown" : "");
        compare(wifi.visible, !data.observer || !data.wireless);
        compare(item("wifiPrimaryBadge").visible, !data.observer);
        if (data.observer)
            verify(namedItems(wifi, "propertyValue").every(value => !value.visible));
        else {
            compare(ssid.selectedText, "Studio");
            compare(namedItems(wifi, "propertyValue").filter(value => value.visible).map(value => value.text), ["198.51.100.8/24", "82%", "5.18 GHz", "866.7 Mb/s", "780 Mb/s"]);
        }
        if (data.observer) {
            const ethernet = item("connectionCard");
            verify(!ethernet.visible);
            verify(namedItems(ethernet, "propertyValue").every(value => !value.visible && value.text === "Unknown"));
            verify(!findChild(ethernet, "primaryBadge").visible);
        }
        verify(item("chooseNetworkAction").enabled);
        verify(settingsCommand().enabled);
        compare(backend.calls.length, 0);
        panel.networkState = state;
        backend.ready = true;
        wait(20);
        verify(wifi.visible);
        compare(ssid.text, "Studio");
        verify(!findChild(wifi, "connectionStatus").visible);
        compare(item("networkStatus").text, "");
        compare(item("wifiPrimaryBadge").text, "Primary");
        compare(namedItems(wifi, "propertyValue").filter(value => value.visible).map(value => value.text), ["198.51.100.8/24", "82%", "5.18 GHz", "866.7 Mb/s", "780 Mb/s"]);
        compare(backend.calls.length, 0);
        compare(externalSpy.count, 0);
    }
    function test_failed_wireless_picker_hides_retained_entries_and_never_dispatches() {
        backend.ready = false;
        panel.chooseNetwork();
        wait(20);
        verify(!item("nearbyContent").visible);
        verify(!item("refreshAction").enabled);
        panel.actions.power("/adapter/one");
        panel.actions.connectEntry("/network/guest");
        panel.actions.scan();
        compare(backend.calls.length, 0);
        backend.ready = true;
        wait(20);
        verify(item("nearbyContent").visible);
        verify(item("refreshAction").enabled);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "scan");
        panel.back();
        compare(backend.calls.length, 1);
    }
    function test_power_is_targeted_and_thumb_moves_on_press() {
        addSecondAdapter();
        activateAdapter("/adapter/two");
        const power = item("wifiPower");
        compare(power.Accessible.description, "Off");
        power.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].target, "/adapter/two");
        compare(backend.calls[0].value, true);
        verify(power.checked);
        verify(power.pending && power.enabled);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.adapters[1].powered = true;
        backend.snapshot = snapshot;
        backend.ack();
        verify(power.checked);
        verify(!power.pending);
    }
    function test_power_revalidates_target_and_lease() {
        panel.actions.power("/adapter/removed");
        backend.lease = "other-owner";
        panel.actions.power("/adapter/one");
        compare(backend.calls.length, 0);
    }
    function test_two_power_presses_hold_latest_intent_and_replay_once() {
        const power = item("wifiPower");
        power.animationsEnabled = false;
        power.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        verify(!power.checked && power.pending && power.enabled);
        verify(item("wifiConnection").visible, "Requested Off keeps confirmed dependent content");
        keyClick(Qt.Key_Space);
        verify(power.checked);
        const thumb = findChild(power, "switchThumb");
        const latestX = thumb.x;
        compare(backend.calls.length, 1);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.adapters[0].powered = false;
        backend.snapshot = snapshot;
        verify(power.checked, "First readback must not move latest intent");
        compare(thumb.x, latestX);
        backend.ack();
        compare(backend.calls.length, 2);
        compare(backend.calls[1].value, true);
        verify(power.checked && power.pending);
        compare(thumb.x, latestX);
        snapshot.adapters[0].powered = true;
        backend.snapshot = JSON.parse(JSON.stringify(snapshot));
        backend.ack();
        verify(power.checked && !power.pending);
        compare(thumb.x, latestX);
        wait(20);
        compare(backend.calls.length, 2);
    }
    function test_power_failure_returns_to_observation_without_replay() {
        const power = item("wifiPower");
        panel.actions.power();
        verify(!power.checked && power.pending);
        backend.errorText = "Power denied";
        backend.errorCode = "PermissionDenied";
        backend.ack();
        verify(power.checked && !power.pending);
        tryCompare(item("overviewFeedback"), "text", "Could not turn Wi-Fi off. Try again.");
        compare(item("overviewFeedback").color, PopupStyle.error);
        compare(backend.calls.length, 1);
    }
    function test_join_failure_stays_in_picker_and_does_not_leak_into_overview() {
        connectPrompt("scoped-failure");
        const field = item("passwordField");
        tryVerify(() => field.visible && field.activeFocus);
        field.text = "synthetic-only";
        panel.actions.respond("scoped-failure", field.text);
        backend.errorText = "Wireless action failed or was not confirmed; retry or use external controls.";
        backend.errorCode = "Failed";
        backend.ack();
        tryVerify(() => panel.actions.connectionContext && !!panel.actions.connectionContext.outcome);
        compare(panel.actions.connectionContext.outcome, backend.errorText);
        compare(row("/network/guest").command.statusLabel.text, "Could not join. Check the password.");
        compare(row("/network/guest").command.statusLabel.color, PopupStyle.error);
        panel.back();
        wait(20);
        verify(!panel.picking);
        compare(item("overviewFeedback").text, "");
        verify(!item("overviewFeedback").visible);
        verify(backend.errorText.length > 0, "Presentation must not erase the backend outcome");
        panel.reset();
        wait(20);
        compare(item("overviewFeedback").text, "", "Reopening must not resurrect a join failure");
    }
    function test_late_abandoned_join_failure_does_not_appear_in_overview() {
        connectPrompt("late-failure");
        panel.back();
        backend.errorText = "Late join failure";
        backend.errorCode = "Failed";
        backend.ack();
        wait(20);
        compare(item("overviewFeedback").text, "");
        verify(!item("overviewFeedback").visible);
        backend.ready = false;
        backend.unavailable = true;
        backend.errorText = "Wireless controller unavailable; use external controls.";
        tryCompare(item("wifiState"), "text", "Wi-Fi controls unavailable");
        verify(item("wifiState").visible, "Controller lifecycle failure remains visible");
        verify(!item("overviewFeedback").visible);
    }
    function test_first_join_known_attribute_preserves_row_focus_and_feedback() {
        picker();
        const entry = row("/network/guest");
        entry.command.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(entry.command.pending);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[1].known = "/known/guest";
        snapshot.entries[1].saved = true;
        backend.snapshot = snapshot;
        wait(20);
        compare(row("/network/guest"), entry);
        verify(entry.command.activeFocus && entry.command.pending);
        compare(entry.command.statusLabel.text, "Saved · Open");
        tryCompare(entry.command.statusLabel, "text", "Joining…");
        backend.errorText = "Join failed";
        backend.errorCode = "Failed";
        backend.ack();
        wait(20);
        compare(row("/network/guest"), entry);
        verify(entry.command.activeFocus);
        compare(panel.actions.connectionContext.outcome, "Join failed");
        compare(backend.calls.length, 1);
    }
    function test_second_choice_dispatches_and_connected_mark_follows_reading() {
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries.push({path: "/network/third", adapter: "/adapter/one", name: "Third", security: "open", available: true, known: "", connected: false});
        backend.snapshot = snapshot;
        picker();
        mouseClick(row("/network/guest").command);
        verify(row("/network/guest").command.pending);
        compare(row("/network/studio").command.statusText, "Connected");
        verify(row("/network/third").command.enabled);
        mouseClick(row("/network/third").command);
        compare(backend.calls.length, 2);
        compare(backend.calls[1].target, "/network/third");
        verify(!row("/network/guest").command.pending);
        compare(row("/network/guest").command.statusText, "Open");
        verify(row("/network/third").command.pending);
        snapshot.adapters[0].state = "connecting";
        snapshot.adapters[0].network = "/network/third";
        snapshot.adapters[0].connected = false;
        snapshot.entries[0].connected = false;
        backend.snapshot = JSON.parse(JSON.stringify(snapshot));
        compare(row("/network/studio").command.statusText, "Saved");
        verify(row("/network/third").command.pending);
    }
    function test_second_choice_ignores_only_superseded_prompt_until_helper_rejects_it() {
        connectPrompt("old");
        tryVerify(() => item("passwordField").activeFocus);
        item("passwordField").text = "synthetic-only";
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[0].connected = false;
        snapshot.adapters[0].connected = false;
        snapshot.adapters[0].state = "disconnected";
        backend.snapshot = snapshot;
        const cancels = backend.cancels;
        const oldRequest = backend.requestId;
        mouseClick(row("/network/studio").command);
        compare(backend.requestId, oldRequest + 1);
        compare(backend.prompt.requestId, oldRequest, "Production retains the old prompt until the helper rejects it");
        wait(20);
        compare(backend.cancels, cancels, "An obsolete prompt must not cancel its successor");
        verify(panel.actions.connectionPending);
        compare(panel.actions.connectionContext.path, "/network/studio");
        compare(item("passwordField").text, "");
        panel.actions.respond("old", "synthetic-only");
        compare(backend.responses, 0);
        backend.prompt = null;
        backend.prompt = backend.promptFor("new", "Studio");
        tryVerify(() => item("passwordField").visible);
        compare(item("passwordField").text, "");
        compare(backend.responses, 0);
        compare(backend.cancels, cancels);
    }
    function test_forget_and_disconnect_are_targeted_and_refuse_while_busy() {
        panel.actions.forget("/known/travel");
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "forget");
        compare(backend.calls[0].target, "/known/travel");
        panel.actions.forget("/known/studio");
        panel.actions.disconnect();
        compare(backend.calls.length, 1);
        backend.ack();
        panel.actions.disconnect();
        compare(backend.calls.length, 2);
        compare(backend.calls[1].action, "disconnect");
        compare(backend.calls[1].target, "/adapter/one");
        compare(backend.calls[1].value, "/network/studio");
        panel.actions.disconnect();
        panel.actions.forget("/known/studio");
        compare(backend.calls.length, 2);
    }
    function test_retry_press_starts_connect_and_only_its_prompt_receives_kept_draft() {
        connectPrompt("first");
        const field = item("passwordField");
        tryVerify(() => field.visible && field.activeFocus);
        field.text = "synthetic-only";
        panel.actions.respond("first", field.text);
        compare(backend.responses, 1);
        compare(field.text, "synthetic-only");
        verify(field.readOnly && field.visible);
        backend.errorText = "Join failed";
        backend.errorCode = "Failed";
        backend.ack();
        tryVerify(() => !field.readOnly);
        tryCompare(field, "selectedText", "synthetic-only");
        mouseClick(item("submitPassword"));
        compare(backend.calls.length, 2);
        compare(backend.calls[1].action, "connect");
        compare(backend.calls[1].value, null, "The draft only travels in a prompt response");
        verify(field.readOnly);
        backend.prompt = backend.promptFor("retry", "Guest");
        tryCompare(backend, "responses", 2);
        compare(field.text, "synthetic-only");
        panel.actions.cancel();
        compare(field.text, "");
    }
    function test_submitted_password_and_retry_keep_the_same_visible_prompt_without_refading() {
        connectPrompt("stable-submit");
        const field = item("passwordField");
        const entrance = item("credentialEntrance");
        const credentials = item("credentials");
        tryVerify(() => field.visible && field.activeFocus);
        tryCompare(entrance, "amount", 1);
        const host = credentials.parent;
        const height = credentials.height;
        field.text = "synthetic-only";
        mouseClick(item("submitPassword"));
        compare(backend.responses, 1);
        compare(entrance.amount, 1, "Submitting must not restart the entrance fade");
        verify(!entrance.running);
        compare(credentials.parent, host);
        compare(credentials.height, height);
        verify(field.visible && field.readOnly);
        backend.errorText = "Join failed";
        backend.errorCode = "Failed";
        backend.ack();
        tryVerify(() => !field.readOnly);
        mouseClick(item("submitPassword"));
        compare(backend.calls.length, 2);
        compare(entrance.amount, 1, "Retrying must retain the submitted prompt");
        backend.prompt = backend.promptFor("stable-retry", "Guest");
        tryCompare(backend, "responses", 2);
        compare(entrance.amount, 1, "Answering the retry prompt must not refade the kept draft");
        verify(!entrance.running);
        compare(credentials.parent, host);
        compare(field.text, "synthetic-only");
    }
    function test_kept_password_has_one_cancel_and_no_selection_while_joining_data() {
        return [{tag: "enter", keyboard: true}, {tag: "button", keyboard: false}];
    }
    function test_failure_selects_once_and_refresh_preserves_cursor_selection_and_focus() {
        connectPrompt("select-once");
        const field = item("passwordField");
        tryVerify(() => field.visible && field.activeFocus);
        field.text = "synthetic-only";
        panel.actions.respond("select-once", field.text);
        backend.errorText = "Join failed";
        backend.errorCode = "Failed";
        backend.ack();
        tryCompare(field, "selectedText", "synthetic-only");
        field.deselect();
        field.cursorPosition = 4;
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[1].signal = 54;
        backend.snapshot = snapshot;
        wait(30);
        compare(field.selectedText, "", "A refresh must not repeat failure selection");
        compare(field.cursorPosition, 4);
        verify(field.activeFocus);
        const back = item("backAction");
        back.forceActiveFocus(Qt.TabFocusReason);
        backend.errorText = "Join failed with updated details";
        backend.snapshot = JSON.parse(JSON.stringify(snapshot));
        wait(30);
        verify(back.activeFocus, "An outcome refresh must not steal focus");
        compare(field.selectedText, "");
        mouseClick(item("submitPassword"));
        compare(backend.calls.length, 2);
        backend.errorText = "Join failed";
        backend.errorCode = "Failed";
        backend.ack();
        tryCompare(field, "selectedText", "synthetic-only");
    }
    function test_deferred_prompt_focus_restoration_keeps_failed_draft_selected() {
        connectPrompt("retain-selection");
        const field = item("passwordField");
        tryVerify(() => field.visible && field.activeFocus);
        field.text = "synthetic-only";
        panel.actions.respond("retain-selection", field.text);
        backend.errorText = "Join failed";
        backend.errorCode = "Failed";
        backend.ack();
        tryCompare(field, "selectedText", "synthetic-only");
        verify(field.activeFocus);
        Qt.callLater(panel.focusSafe);
        wait(30);
        compare(field.selectedText, "synthetic-only", "Late prompt cleanup must not clear failure selection");
        verify(field.activeFocus);
        const back = item("backAction");
        back.forceActiveFocus(Qt.TabFocusReason);
        Qt.callLater(panel.focusSafe);
        wait(30);
        verify(back.activeFocus, "Late cleanup must also respect subsequent user focus changes");
    }
    function test_kept_password_has_one_cancel_and_no_selection_while_joining(data) {
        connectPrompt("one-cancel");
        const field = item("passwordField");
        tryVerify(() => field.visible && field.activeFocus);
        field.text = "synthetic-only";
        field.selectAll();
        compare(field.selectedText, field.text);
        if (data.keyboard)
            keyClick(Qt.Key_Return);
        else
            mouseClick(item("submitPassword"));
        compare(backend.responses, 1);
        verify(field.readOnly && field.visible);
        compare(field.selectedText, "", "A submitted draft must not remain selected");
        verify(item("cancelPassword").visible);
        verify(!findChild(panel, "cancelConnection"), "The retained form already owns Cancel");
        compare(namedItems(panel, "cancelPassword").filter(control => control.visible).length + namedItems(panel, "cancelConnection").filter(control => control.visible).length, 1);
        backend.errorText = "Join failed";
        backend.errorCode = "Failed";
        backend.ack();
        tryCompare(field, "selectedText", "synthetic-only");
        verify(!field.readOnly);
        if (data.keyboard)
            keyClick(Qt.Key_Return);
        else
            mouseClick(item("submitPassword"));
        verify(field.readOnly);
        compare(field.selectedText, "", "Retry must clear the failure's selection");
        verify(item("cancelPassword").visible && !findChild(panel, "cancelConnection"));
        backend.prompt = backend.promptFor("one-cancel-retry", "Guest");
        tryCompare(backend, "responses", 2);
        compare(field.selectedText, "");
        compare(field.text, "synthetic-only");
        const cancelled = backend.cancels;
        mouseClick(item("cancelPassword"));
        compare(backend.cancels, cancelled);
        compare(field.text, "synthetic-only");
        verify(panel.handleEscape());
        verify(!panel.picking);
        compare(field.text, "");
    }
    function test_backend_validation_rejection_keeps_draft_editable_data() {
        return [{tag: "short", value: "short"}, {tag: "oversized-utf8", value: "é".repeat(32)}];
    }
    function test_backend_validation_rejection_keeps_draft_editable(data) {
        connectPrompt("validation");
        const field = item("passwordField");
        tryVerify(() => field.visible && field.activeFocus);
        field.text = data.value;
        mouseClick(item("submitPassword"));
        tryVerify(() => backend.prompt && !field.readOnly);
        compare(backend.responses, 0);
        compare(field.text, data.value);
        compare(item("credentials").validationText, "Use 8 to 63 characters.");
        compare(panel.actions.localError, "");
        verify(field.activeFocus);
        field.text = "corrected-password";
        keyClick(Qt.Key_Return);
        compare(backend.responses, 1);
        compare(panel.actions.localError, "");
        verify(field.readOnly);
        compare(backend.calls.length, 1);
    }
    function test_backend_rejection_of_direct_response_keeps_selection_and_same_prompt_data() {
        return [{tag: "short", value: "short"}, {tag: "oversized-utf8", value: "é".repeat(32)}];
    }
    function test_backend_rejection_of_direct_response_keeps_selection_and_same_prompt(data) {
        connectPrompt("backend-validation");
        const field = item("passwordField");
        field.text = data.value;
        panel.actions.respond("backend-validation", data.value);
        tryVerify(() => !!backend.prompt && !field.readOnly);
        compare(backend.responses, 0);
        compare(field.text, data.value);
        compare(field.selectedText, data.value);
        compare(panel.actions.localError, "Invalid credential length or format.");
        verify(field.activeFocus);
        field.text = "corrected-password";
        keyClick(Qt.Key_Return);
        compare(backend.responses, 1);
        compare(backend.calls.length, 1);
        compare(panel.actions.localError, "");
        verify(field.readOnly);
    }
    function test_same_attempt_reprompt_is_editable_and_never_resends_the_previous_draft() {
        connectPrompt("first-password");
        const field = item("passwordField");
        tryVerify(() => field.visible && field.activeFocus);
        field.text = "synthetic-only";
        panel.actions.respond("first-password", field.text);
        compare(backend.responses, 1);
        const request = backend.requestId;
        backend.prompt = backend.promptFor("second-password", "Guest");
        tryVerify(() => !field.readOnly && field.visible);
        compare(field.text, "", "A new prompt ID clears the old credential");
        compare(backend.responses, 1, "No automatic resubmission inside the same Connect");
        field.text = "corrected-password";
        mouseClick(item("submitPassword"));
        compare(backend.responses, 2);
        compare(backend.requestId, request);
        compare(backend.calls.length, 1);
        verify(field.readOnly);
    }
    function test_power_off_after_back_mid_join_uses_ordinary_write() {
        connectPrompt("back-power");
        panel.back();
        verify(!backend.prompt && !panel.actions.connectionContext);
        backend.ack();
        panel.actions.power();
        compare(backend.calls.length, 2);
        compare(backend.calls[1].action, "power");
        compare(backend.calls[1].value, false);
        verify(!item("wifiPower").checked);
    }
    function test_choice_during_scan_dispatches_immediately_once() {
        mouseClick(item("chooseNetworkAction"));
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "scan");
        panel.actions.connectEntry("/network/guest");
        verify(panel.actions.connectionPending);
        compare(backend.calls.length, 2);
        compare(backend.requestId, 2);
        compare(backend.calls[1].action, "connect");
        compare(panel.actions.connectionContext.requestId, backend.requestId);
        backend.ack();
        wait(20);
        compare(backend.calls.length, 2);
    }
    function test_immediate_dispatch_saved_in_range_and_empty_scan_label() {
        picker();
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[0].connected = false;
        snapshot.adapters[0].connected = false;
        snapshot.adapters[0].state = "disconnected";
        backend.snapshot = snapshot;
        wait(20);
        mouseClick(row("/network/studio").command);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "connect");
        compare(backend.calls[0].target, "/network/studio");
        backend.ack();
        backend.snapshot = {
            adapters: snapshot.adapters,
            entries: []
        };
        wait(20);
        compare(item("refreshAction").text, "Refresh");
        verify(item("refreshAction").enabled);
    }
    function test_scan_progress_uses_station_reading_without_cancel_or_timeout() {
        panel.chooseNetwork();
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.adapters[0].scanning = true;
        backend.snapshot = snapshot;
        compare(item("refreshAction").text, "Refresh");
        tryCompare(item("refreshAction"), "text", "Scanning…");
        verify(item("refreshAction").pending);
        compare(item("refreshAction").label.color, PopupStyle.foreground);
        verify(!findChild(panel, "cancelOperation"));
        const cancels = backend.cancels;
        mouseClick(item("refreshAction"));
        compare(backend.calls.length, 1);
        panel.actions.scan();
        compare(backend.calls.length, 1);
        panel.back();
        compare(backend.cancels, cancels + 1, "Back cancels the view, not a separate scan request");
        compare(panel.actions.localError, "");
    }
    function test_missing_target_holds_its_row_until_outcome_clears() {
        picker();
        panel.actions.connectEntry("/network/guest");
        const held = row("/network/guest");
        backend.snapshot = {
            adapters: backend.snapshot.adapters,
            entries: []
        };
        wait(20);
        compare(row("/network/guest"), held);
        verify(panel.actions.validContext());
        backend.errorText = "Could not join";
        backend.errorCode = "Failed";
        backend.ack();
        wait(20);
        compare(row("/network/guest"), held);
        compare(panel.actions.connectionContext.outcome, "Could not join");
        panel.actions.scan();
        wait(20);
        compare(panel.actions.connectionContext.outcome, "Could not join", "A scan must not clear a join outcome");
        compare(row("/network/guest"), held);
        panel.actions.cancel();
        wait(20);
        compare(namedItems(panel, "nearbyRow").length, 0);
        compare(backend.calls.length, 2);
    }
    function test_inline_prompt_tracks_identity_through_refresh_reorder_and_insertion() {
        connectPrompt("inline");
        const field = item("passwordField");
        tryVerify(() => field.activeFocus);
        wait(20);
        const entry = row("/network/guest");
        compare(panel.credentialHost, entry.credentialSlot);
        compare(entry.command.background.height, entry.command.height);
        verify(field.mapToItem(entry, 0, 0).y >= entry.command.height + 12);
        field.text = "synthetic-only";
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries.reverse();
        snapshot.entries.push({
            path: "/a/new",
            known: "",
            adapter: "/adapter/one",
            name: "Guest",
            security: "psk",
            available: true
        });
        backend.snapshot = snapshot;
        wait(20);
        compare(row("/network/guest"), entry);
        compare(item("passwordField"), field);
        compare(field.text, "synthetic-only");
        verify(field.activeFocus);
        verify(item("refreshAction").mapToItem(panel, 0, item("refreshAction").height).y < field.mapToItem(panel, 0, 0).y);
    }
    function test_known_attribute_and_missing_target_keep_prompt_but_wrong_request_never_responds() {
        connectPrompt("target");
        item("passwordField").text = "synthetic-only";
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[1].known = "/known/replacement";
        backend.snapshot = snapshot;
        wait(20);
        verify(panel.actions.prompt);
        compare(item("passwordField").text, "synthetic-only");
        compare(backend.responses, 0);
        panel.actions.cancel();
        backend.ack();
        connectPrompt("wrong-request");
        backend.prompt = Object.assign({}, backend.prompt, {
            requestId: backend.requestId - 1
        });
        panel.actions.respond("wrong-request", "synthetic-only");
        tryVerify(() => !backend.prompt);
        compare(backend.responses, 0);
        backend.ack();
        connectPrompt("removed");
        backend.snapshot = {
            adapters: backend.snapshot.adapters,
            entries: []
        };
        wait(20);
        verify(backend.prompt);
        compare(backend.responses, 0);
        backend.ready = false;
        tryVerify(() => !backend.prompt);
    }
    function test_prompt_expiry_clears_secret_and_submission_keeps_readonly_draft() {
        connectPrompt("first");
        const field = item("passwordField");
        tryVerify(() => field.activeFocus);
        field.text = "synthetic-only";
        backend.prompt = backend.promptFor("first", "Guest");
        compare(field.text, "synthetic-only");
        backend.prompt = backend.promptFor("second", "Guest");
        compare(field.text, "");
        panel.actions.respond("first", "synthetic-only");
        compare(backend.responses, 0);
        tryVerify(() => item("credentials").showing && item("credentials").promptId === "second");
        field.text = "synthetic-only";
        keyClick(Qt.Key_Return);
        compare(backend.responses, 1);
        compare(field.text, "synthetic-only");
        verify(field.readOnly);
        panel.actions.respond("second", "synthetic-only");
        compare(backend.responses, 1);
    }
    function test_adapter_change_and_removal_clear_auth_and_leave_safe_focus() {
        addSecondAdapter();
        connectPrompt("adapter");
        tryVerify(() => item("passwordField").activeFocus);
        item("passwordField").text = "synthetic-only";
        activateAdapter("/adapter/two");
        compare(item("passwordField").text, "");
        verify(!backend.prompt);
        verify(!panel.actions.connectionContext);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.adapters = snapshot.adapters.filter(a => a.path !== "/adapter/two");
        backend.snapshot = snapshot;
        tryCompare(panel.actions, "adapterPath", "/adapter/one");
        tryVerify(() => row("/network/studio").command.activeFocus);
        compare(backend.calls.length, 1);
    }
    function test_cancel_restores_pointer_or_keyboard_modality() {
        connectPrompt("pointer");
        tryVerify(() => item("passwordField").activeFocus);
        wait(20);
        mouseClick(item("cancelPassword"));
        tryVerify(() => row("/network/guest").command.activeFocus);
        verify(!row("/network/guest").command.visualFocus);
        backend.ack();
        connectPrompt("keyboard");
        tryVerify(() => item("passwordField").activeFocus);
        verify(panel.handleEscape());
        tryVerify(() => row("/network/guest").command.activeFocus);
        verify(row("/network/guest").command.visualFocus);
    }
    function test_choose_back_reopen_scans_only_on_explicit_entry() {
        mouseClick(item("chooseNetworkAction"));
        compare(panel.actions.page, "nearby");
        compare(backend.calls.length, 1);
        verify(!item("wifiConnection").visible);
        compare(namedItems(panel, "nearbyEntry").length, 2);
        wait(20);
        mouseClick(item("backAction"));
        compare(panel.actions.page, "overview");
        verify(!panel.actions.connectionContext);
        compare(namedItems(panel, "nearbyEntry").length, 0);
        verify(item("chooseNetworkAction").activeFocus);
        verify(!item("chooseNetworkAction").visualFocus);
        backend.ack();
        panel.chooseNetwork();
        compare(backend.calls.length, 2);
        backend.ack();
        wait(20);
        verify(panel.handleEscape());
        compare(panel.actions.page, "overview");
        verify(item("chooseNetworkAction").visualFocus);
    }
    function test_advanced_cancels_releases_and_signals_once_immediately() {
        connectPrompt("handoff");
        item("passwordField").text = "synthetic-only";
        const settings = settingsCommand();
        const cancels = backend.cancels;
        mouseClick(settings);
        compare(externalSpy.count, 1);
        compare(handoffState.surface, null);
        verify(!handoffState.opened);
        compare(handoffState.secret, "");
        compare(handoffState.lease, "");
        verify(!handoffState.context && !handoffState.active);
        compare(backend.lease, "");
        verify(backend.cancels > cancels);
        compare(item("passwordField").text, "");
        verify(!panel.actions.connectionContext);
        verify(!panel.actions.opened);
        panel.advanced();
        compare(externalSpy.count, 1);
        compare(backend.calls.length, 1);
    }
    function test_advanced_offline_off_empty_and_foreign_lease_never_mutates_wifi() {
        backend.ready = false;
        backend.snapshot = {
            adapters: [],
            entries: []
        };
        backend.lease = "somebody-else";
        const cancels = backend.cancels;
        mouseClick(settingsCommand());
        compare(externalSpy.count, 1);
        compare(handoffState.surface, null);
        verify(!handoffState.opened);
        compare(handoffState.lease, "somebody-else");
        compare(backend.lease, "somebody-else");
        compare(backend.cancels, cancels);
        compare(backend.calls.length, 0);
    }
    function test_settings_handoff_available_without_current_wifi_data() {
        return [
            {
                tag: "off"
            },
            {
                tag: "unknown"
            },
            {
                tag: "no adapter"
            }
        ];
    }
    function test_settings_handoff_available_without_current_wifi(data) {
        if (data.tag === "off") {
            const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
            snapshot.adapters[0].powered = false;
            backend.snapshot = snapshot;
        } else if (data.tag === "unknown") {
            backend.ready = false;
        } else {
            backend.snapshot = {
                adapters: [],
                entries: []
            };
        }
        const lease = backend.lease;
        const cancels = backend.cancels;
        const command = settingsCommand();
        compare(backend.lease, lease);
        compare(backend.cancels, cancels);
        compare(backend.calls.length, 0);
        compare(externalSpy.count, 0);
        mouseClick(command);
        compare(externalSpy.count, 1);
        compare(handoffState.surface, null);
        verify(!handoffState.opened && !handoffState.active && !handoffState.context);
        compare(handoffState.secret, "");
        compare(handoffState.lease, "");
        compare(backend.calls.length, 0);
    }
    function test_overflow_escape_closes_before_cancelling_owned_prompt() {
        connectPrompt("overflow-escape");
        item("passwordField").text = "synthetic-only";
        const lease = backend.lease;
        const cancels = backend.cancels;
        settingsCommand();
        verify(panel.handleEscape());
        compare(panel.dropdownSurface, null);
        verify(!panel.overflowMenu.opened);
        compare(backend.lease, lease);
        compare(backend.cancels, cancels);
        verify(backend.prompt);
        compare(item("passwordField").text, "synthetic-only");
        verify(item("networkOverflow").activeFocus);
        verify(panel.handleEscape());
        compare(item("passwordField").text, "");
        verify(!backend.prompt && !panel.actions.connectionContext);
        compare(externalSpy.count, 0);
    }
    function test_advanced_and_close_cancel_dispatched_choice_without_replay() {
        panel.chooseNetwork();
        panel.actions.connectEntry("/network/guest");
        mouseClick(settingsCommand());
        compare(externalSpy.count, 1);
        compare(handoffState.surface, null);
        verify(!handoffState.opened && !handoffState.pendingChoice);
        compare(handoffState.lease, "");
        backend.ack();
        wait(20);
        compare(backend.calls.length, 2);
        panel.reset();
        panel.chooseNetwork();
        panel.actions.connectEntry("/network/guest");
        panel.closed();
        backend.ack();
        wait(20);
        compare(backend.calls.length, 4);
        verify(!panel.actions.connectionContext);
    }
    function test_keyboard_focus_never_dispatches_until_activation() {
        picker();
        const entry = row("/network/guest").command;
        entry.forceActiveFocus(Qt.TabFocusReason);
        compare(backend.calls.length, 0);
        keyClick(Qt.Key_Return);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "connect");
    }
    function test_inline_password_scrolls_into_bounded_host_after_scan_ack() {
        panel.closed();
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[1].security = "psk";
        for (let i = 0; i < 12; i++)
            snapshot.entries.push({
                path: "/a/" + i,
                adapter: "/adapter/one",
                known: "",
                name: "Other " + i,
                security: "open",
                available: true
            });
        backend.snapshot = snapshot;
        const host = createTemporaryObject(boundedHost, test);
        host.menu.reset();
        host.menu.chooseNetwork();
        host.menu.actions.connectEntry("/network/guest");
        backend.ack();
        tryVerify(() => !!host.menu.actions.connectionContext);
        backend.prompt = backend.promptFor("bounded", "Guest");
        const field = findChild(host.menu, "passwordField");
        tryVerify(() => field.activeFocus);
        wait(20);
        const viewport = findChild(host, "popupViewport");
        const point = field.mapToItem(viewport, 0, 0);
        verify(viewport.contentY > 0);
        verify(point.y >= 0 && point.y + field.height <= viewport.height);
        compare(backend.calls.length, 2);
        host.menu.closed();
    }
    function test_destroy_with_prompt_has_no_lifetime_warnings() {
        const transient = sample.createObject(test) as NetworkPanelFixture;
        transient.panel.reset();
        transient.panel.chooseNetwork();
        transient.backend.ack();
        wait(20);
        transient.panel.actions.connectEntry("/network/guest");
        transient.backend.prompt = transient.backend.promptFor("teardown", "Guest");
        wait(20);
        const field = findChild(transient.panel, "passwordField");
        verify(field.activeFocus);
        field.text = "synthetic-only";
        transient.destroy();
        wait(20);
    }
    // Advanced service APIs remain covered even though the popover exposes no routes to them.
    function test_backend_ssid_bytes_and_exact_spaces() {
        verify(!panel.actions.validSsid(""));
        verify(!panel.actions.validSsid("bad\nname"));
        verify(!panel.actions.validSsid("é".repeat(17)));
        verify(panel.actions.validSsid("é".repeat(16)));
        panel.actions.manual("  Studio  ", "open");
        compare(backend.calls[0].action, "connect-hidden");
        compare(backend.calls[0].value.ssid, "  Studio  ");
        compare(Object.keys(backend.calls[0].value).length, 2);
    }
    function test_backend_hidden_requires_explicit_consent_and_is_one_shot() {
        panel.actions.prepareHidden("  Hidden  ");
        compare(backend.calls.length, 0);
        panel.actions.confirmHidden();
        compare(backend.calls.length, 1);
        compare(backend.calls[0].target, "/adapter/one");
        compare(backend.calls[0].value.ssid, "  Hidden  ");
        compare(backend.calls[0].value.security, "auto");
        compare(backend.calls[0].value.allowUnsecured, true);
        panel.actions.confirmHidden();
        compare(backend.calls.length, 1);
    }
    function test_backend_hidden_adapter_and_lease_binding() {
        addSecondAdapter();
        panel.actions.prepareHidden("Hidden");
        panel.actions.selectAdapter("/adapter/two");
        panel.actions.confirmHidden();
        compare(backend.calls.length, 0);
        panel.actions.selectAdapter("/adapter/one");
        panel.actions.prepareHidden("Hidden");
        backend.lease = "replacement";
        panel.actions.confirmHidden();
        compare(backend.calls.length, 0);
        verify(!panel.actions.hiddenProposal);
    }
    function test_backend_personal_manual_never_silently_becomes_auto() {
        panel.actions.manual("Hidden", "auto");
        compare(backend.calls.length, 0);
        panel.actions.manual("Hidden", "psk");
        compare(backend.calls[0].value.security, "psk");
        verify(!("allowUnsecured" in backend.calls[0].value));
    }
    function test_backend_saved_target_replacement_invalidates_forget() {
        const known = panel.actions.entries[2].known;
        compare(backend.calls.length, 0);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[2].known = "/known/replacement";
        backend.snapshot = snapshot;
        panel.actions.forget(known);
        compare(backend.calls.length, 0);
        panel.actions.forget(panel.actions.entries[2].known);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].target, "/known/replacement");
    }
    function fictionalNetworks() {
        const names = ["Maple Street 5G", "Alex’s Pixel 9", "Café Lumen", "Café Lumen", "Northwind Staff", "Campus Secure", "Garage-Legacy", "OKONKWO-HANSSEN HOUSEHOLD 5GHZ-A", "OKONKWO-HANSSEN HOUSEHOLD 5GHZ-B"];
        return names.map((name, i) => ({path: "/fiction/" + i, adapter: "/adapter/one", name: name, available: true, saved: [0, 1, 4].includes(i), known: [0, 1, 4].includes(i) ? "/known/" + i : "", connected: i === 0, security: i === 2 ? "open" : [4, 5].includes(i) ? "8021x" : i === 6 ? "wep" : "psk", signal: i === 8 ? 50 : 80}));
    }
    function installNetworks(entries) {
        backend.snapshot = {adapters: [Object.assign({}, backend.snapshot.adapters[0], {connected: true, state: "connected", network: entries[0].path})], entries: entries};
        wait(20);
    }
    function test_picker_order_vocabulary_collisions_and_shared_glyph() {
        installNetworks(fictionalNetworks());
        picker();
        compare(panel.nearbyRows().map(row => row.identity), ["/fiction/0", "/fiction/1", "/fiction/4", "/fiction/2", "/fiction/3", "/fiction/7", "/fiction/8", "/fiction/5"]);
        compare(row("/fiction/0").command.statusText, "Connected");
        compare(row("/fiction/1").command.statusText, "Saved");
        compare(row("/fiction/4").command.statusText, "Saved");
        compare(row("/fiction/2").command.statusText, "Open");
        compare(row("/fiction/3").command.statusText, "Password required");
        compare(row("/fiction/5").command.statusText, "Enterprise · Needs an iwd profile");
        verify(row("/fiction/5").command.inert);
        row("/fiction/5").command.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(backend.calls.length, 0);
        verify(row("/fiction/5").command.activeFocus);
        verify(!panel.nearbyRows().some(row => row.identity === "/fiction/6"));
        fixture.width = 300;
        wait(20);
        for (const path of ["/fiction/7", "/fiction/8"]) {
            const command = row(path).command;
            verify(command.nameLabel.truncated);
            verify(command.tooltip.text === command.text);
            verify(command.statusText.includes(path.endsWith("7") ? "strong signal" : "fair signal"));
            compare(command.Accessible.description.split(panel.bandText(row(path).entry)).length - 1, 1);
        }
        compare(row("/fiction/2").command.Accessible.name, "Café Lumen, open");
        compare(row("/fiction/3").command.Accessible.name, "Café Lumen, secured");
        const icon = row("/fiction/8").command.readingItem.children[0];
        fuzzyCompare(icon.scale, 0.943, 0.0001);
        fuzzyCompare(icon.outlineWidth * icon.scale, 0.75, 0.0001);
        compare(icon.color, PopupStyle.secondary);
        compare(icon.waves, 2);
        verify(row("/fiction/0").command.Accessible.checked);
    }
    function test_signal_band_hysteresis_and_current_monitor_reading() {
        installNetworks(fictionalNetworks());
        picker();
        mouseMove(test, 399, 1799);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        for (const sample of [{signal: 63, band: 3}, {signal: 61, band: 2}, {signal: 30, band: 2}, {signal: 28, band: 1}, {signal: 33, band: 1}, {signal: 34, band: 2}, {signal: 66, band: 2}, {signal: 67, band: 3}]) {
            snapshot.entries[1].signal = sample.signal;
            backend.snapshot = JSON.parse(JSON.stringify(snapshot));
            tryVerify(() => panel.signalBands["/fiction/1"] === sample.band);
        }
        const state = JSON.parse(JSON.stringify(panel.networkState));
        state.connections[1].signal = 20;
        panel.networkState = state;
        tryVerify(() => panel.signalBands["/fiction/0"] === 1);
        compare(row("/fiction/0").command.readingItem.children[0].waves, 1);
    }
    function test_confirmed_join_returns_only_after_reply_and_readback_and_guards_pointer() {
        picker();
        mouseClick(row("/network/guest").command);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.adapters[0].connected = true;
        snapshot.adapters[0].network = "/network/guest";
        snapshot.entries[1].connected = true;
        snapshot.entries[0].connected = false;
        backend.snapshot = snapshot;
        verify(panel.picking);
        backend.ack();
        tryVerify(() => !panel.picking);
        compare(panel.contentTransitionDirection, "back");
        verify(item("chooseNetworkAction").activeFocus);
        verify(!item("chooseNetworkAction").visualFocus);
        compare(panel.announcement, "Connected to Guest");
        mouseClick(item("disconnectAction"));
        compare(backend.calls.length, 1);
        compare(item("passwordField").text, "");
    }
    function test_superseded_prompt_clears_on_final_publish_before_join_context_is_retired() {
        connectPrompt("obsolete-completion");
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[0].connected = false;
        snapshot.adapters[0].connected = false;
        snapshot.adapters[0].state = "connecting";
        backend.snapshot = snapshot;
        panel.actions.connectEntry("/network/studio");
        verify(backend.prompt.requestId !== backend.requestId);
        snapshot.entries[0].connected = true;
        snapshot.adapters[0].connected = true;
        snapshot.adapters[0].state = "connected";
        snapshot.adapters[0].network = "/network/studio";
        backend.snapshot = JSON.parse(JSON.stringify(snapshot));
        backend.ack();
        verify(panel.picking, "The obsolete prompt has not yet been cleared by this publish");
        backend.prompt = null;
        verify(!panel.picking, "Settle before queued context retirement, as the real controller publishes prompt last");
        compare(panel.announcement, "Connected to Studio");
        verify(!panel.actions.connectionContext);
        verify(item("chooseNetworkAction").activeFocus);
    }
    function test_pointer_entry_double_click_and_pending_delay_leave_peers_live() {
        mouseClick(item("chooseNetworkAction"));
        wait(20);
        mouseClick(row("/network/guest").command);
        compare(backend.calls.length, 1);
        verify(!panel.actions.connectionContext);
        wait(panel.platformHints.mouseDoubleClickInterval);
        mouseClick(row("/network/guest").command);
        compare(backend.calls.length, 2);
        const command = row("/network/guest").command;
        compare(command.statusLabel.text, "Open");
        wait(100);
        compare(command.statusLabel.text, "Open");
        tryCompare(command.statusLabel, "text", "Joining…");
        verify(!row("/network/studio").command.blocked);
        verify(item("refreshAction").pending);
        compare(item("refreshAction").label.color, PopupStyle.disabledText);
    }
    function test_forget_copy_by_security_and_currency_data() {
        return [{tag: "psk", security: "psk", current: false, tail: "Enter its password to join again."},
                {tag: "psk-current", security: "psk", current: true, tail: "This disconnects it. Enter its password to join again."},
                {tag: "open", security: "open", current: false, tail: "Wi-Fi stops joining it by itself."},
                {tag: "open-current", security: "open", current: true, tail: "This disconnects it, and Wi-Fi stops joining it by itself."},
                {tag: "enterprise", security: "8021x", current: false, tail: "Its iwd profile is deleted, and only root can set it up again."},
                {tag: "enterprise-current", security: "8021x", current: true, tail: "This disconnects it. Its iwd profile is deleted, and only root can set it up again."}];
    }
    function test_forget_copy_by_security_and_currency(data) {
        const entry = {path: data.current ? "/network/studio" : "/fiction/absent", name: "Northwind Staff", security: data.security};
        compare(panel.forgetCopy(entry), "Forget Northwind Staff? " + data.tail);
    }
    function test_forget_menu_keys_escape_clearance_and_confirmation() {
        picker();
        const entry = row("/network/studio");
        for (const gesture of [Qt.Key_Menu, Qt.Key_F10]) {
            entry.command.forceActiveFocus(Qt.TabFocusReason);
            keyClick(gesture, gesture === Qt.Key_F10 ? Qt.ShiftModifier : Qt.NoModifier);
            tryVerify(() => entry.command.menu.opened);
            verify(panel.inventoryFrozen);
            verify(panel.handleEscape());
            tryVerify(() => entry.command.activeFocus);
            verify(entry.command.visualFocus);
            compare(backend.calls.length, 0);
        }
        mouseClick(entry.command.menu);
        tryVerify(() => entry.command.menu.opened);
        const action = findChild(entry.command.menu.menuContent, "overflowAction");
        verify(action);
        const trigger = action.mapToItem(panel, 0, 0);
        mouseClick(action);
        tryVerify(() => entry.cancelForget.activeFocus);
        const commit = entry.forgetCommand.mapToItem(panel, 0, 0);
        verify(commit.x + entry.forgetCommand.width < trigger.x || commit.y >= trigger.y + action.height || commit.y + entry.forgetCommand.height <= trigger.y);
        compare(backend.calls.length, 0);
        mouseClick(entry.forgetCommand);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].target, "/known/studio");
        compare(entry.forgetCommand.label.text, "Forget");
        mouseClick(entry.cancelForget);
        verify(panel.forgetPending);
        tryCompare(entry.forgetCommand.label, "text", "Forgetting…");
        verify(row("/network/guest").command.blocked);
        mouseClick(row("/network/guest").command);
        compare(backend.calls.length, 1);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[0].saved = false;
        snapshot.entries[0].known = "";
        snapshot.entries[0].connected = false;
        snapshot.adapters[0].connected = false;
        snapshot.adapters[0].state = "disconnected";
        backend.snapshot = snapshot;
        backend.ack();
        tryCompare(panel, "forgetTarget", "");
        compare(entry.command.statusText, "Password required");
        verify(!entry.command.menu.visible);
        verify(entry.command.activeFocus);
        compare(panel.announcement, "Forgot Studio");
        verify(panel.picking);
    }
    function test_join_failure_codes_data() {
        return [{tag: "failed", code: "Failed", sent: false, text: "Could not join. Try again."},
                {tag: "password", code: "Failed", sent: true, text: "Could not join. Check the password."},
                {tag: "busy", code: "InProgress", text: "Wi-Fi is busy. Try again."},
                {tag: "permission", code: "PermissionDenied", text: "Not allowed by the wireless service."},
                {tag: "profile", code: "NotConfigured", text: "Needs setup outside Harmony."},
                {tag: "unsupported", code: "NotSupported", text: "Needs setup outside Harmony."},
                {tag: "range", code: "NotFound", text: "Out of range."},
                {tag: "agent", code: "NoAgent", text: "Could not ask for the password. Try again."},
                {tag: "radio", code: "NotAvailable", text: "Radio unavailable."},
                {tag: "aborted", code: "Aborted", text: "Join interrupted. Try again."},
                {tag: "deadline", code: "Deadline", text: "Not confirmed yet. It may still connect."},
                {tag: "readback", code: "Unconfirmed", text: "Not confirmed yet. It may still connect."},
                {tag: "restart", code: "ServiceRestarted", text: "Wi-Fi service restarted. Try again."}];
    }
    function test_join_failure_codes(data) {
        picker();
        row("/network/guest").command.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        backend.errorCode = data.code;
        backend.errorText = "Diagnostic only";
        backend.passphraseSent = data.sent === true;
        backend.ack();
        tryCompare(row("/network/guest").command.statusLabel, "text", data.text);
        compare(row("/network/guest").command.statusLabel.color, PopupStyle.error);
        verify(panel.picking);
    }
    function test_forget_failure_codes_data() {
        return [{tag: "permission", code: "PermissionDenied", text: "Not allowed by the wireless service."},
                {tag: "deadline", code: "Deadline", text: "Not confirmed yet."},
                {tag: "readback", code: "Unconfirmed", text: "Not confirmed yet."},
                {tag: "restart", code: "ServiceRestarted", text: "Wi-Fi service restarted. Try again."},
                {tag: "other", code: "Failed", text: "Could not forget."}];
    }
    function test_forget_failure_codes(data) {
        picker();
        panel.beginForget(row("/network/studio").entry);
        wait(20);
        mouseClick(row("/network/studio").forgetCommand);
        backend.errorCode = data.code;
        backend.errorText = "Diagnostic only";
        backend.ack();
        tryCompare(row("/network/studio").command.statusLabel, "text", data.text);
        verify(row("/network/studio").command.menu.visible);
        tryCompare(panel, "forgetTarget", "");
    }
    function test_scroll_edges_ramp_click_and_focus_reorder_reveal() {
        const entries = fictionalNetworks().filter(entry => entry.security !== "wep");
        entries.push({path: "/fiction/extra", adapter: "/adapter/one", name: "Zephyr", security: "open", saved: false, available: true, signal: 15});
        installNetworks(entries);
        picker();
        const inventory = item("networkInventory");
        compare(inventory.height, Style.popupListMaximumHeight);
        compare(inventory.mapToItem(panel, 0, 0).y, 2 * Style.popupTrailingActionWidth + Style.spaceGroup + Style.spaceRelated);
        const fade = findChild(inventory, "networkEdgeFade");
        verify(fade);
        verify(!fade.fadeTop && fade.fadeBottom);
        inventory.contentY = (inventory.contentHeight - inventory.height) / 2;
        verify(fade.fadeTop && fade.fadeBottom);
        inventory.contentY = inventory.contentHeight - inventory.height;
        verify(fade.fadeTop && !fade.fadeBottom);
        const last = panel.nearbyRows()[panel.nearbyRows().length - 1];
        last.command.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Home);
        tryVerify(() => panel.nearbyRows()[0].command.activeFocus);
        compare(inventory.contentY, 0);
        keyClick(Qt.Key_End);
        tryVerify(() => last.command.activeFocus);
        verify(last.command.mapToItem(inventory, 0, last.command.height).y <= inventory.height + 0.1);
        mouseMove(test, 399, 1799);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries.find(entry => entry.path === last.identity).signal = 90;
        backend.snapshot = snapshot;
        wait(20);
        verify(last.command.activeFocus);
        verify(last.command.mapToItem(inventory, 0, 0).y >= 0);
        inventory.contentY = 0;
        const rampRow = panel.nearbyRows().find(row => row.command.mapToItem(inventory, 0, 0).y < inventory.height && row.command.mapToItem(inventory, 0, row.command.height).y > inventory.height);
        verify(rampRow);
        mouseClick(rampRow.command, 20, inventory.height - rampRow.command.mapToItem(inventory, 0, 0).y - 3);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].target, rampRow.identity);
    }
    function test_prompt_validation_submit_and_cancel_keep_following_rows_still() {
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries.push({path: "/network/z", adapter: "/adapter/one", name: "Zephyr", security: "open", available: true, signal: 15});
        backend.snapshot = snapshot;
        connectPrompt("stillness");
        const credential = item("credentials");
        const field = item("passwordField");
        mouseMove(field);
        credential.submit();
        compare(credential.validationText, "Enter the password.");
        wait(20);
        const next = row("/network/z").command;
        const y = next.mapToItem(panel, 0, 0).y;
        field.text = "synthetic-only";
        mouseClick(item("submitPassword"));
        compare(backend.responses, 1);
        wait(20);
        compare(next.mapToItem(panel, 0, 0).y, y);
        verify(field.readOnly);
        panel.handleEscape();
        verify(!panel.picking);
        backend.ack();
        connectPrompt("cancel-stillness");
        mouseMove(field);
        credential.submit();
        wait(20);
        const cancelY = row("/network/z").command.mapToItem(panel, 0, 0).y;
        mouseClick(item("cancelPassword"));
        wait(20);
        compare(row("/network/z").command.mapToItem(panel, 0, 0).y, cancelY);
        compare(field.text, "");
        verify(!credential.showing);
        compare(backend.responses, 1);
        mouseMove(test, 399, 1799);
        wait(20);
        const departedY = row("/network/z").command.mapToItem(panel, 0, 0).y;
        verify(departedY < cancelY);
        mouseMove(row("/network/z").command);
        wait(20);
        compare(row("/network/z").command.mapToItem(panel, 0, 0).y, departedY);
    }
    function test_real_escape_key_cancels_prompt_then_leaves_picker_with_keyboard_focus() {
        connectPrompt("escape-key");
        item("passwordField").text = "synthetic-only";
        keyClick(Qt.Key_Escape);
        tryVerify(() => row("/network/guest").command.activeFocus);
        verify(row("/network/guest").command.visualFocus);
        compare(item("passwordField").text, "");
        verify(panel.picking);
        keyClick(Qt.Key_Escape);
        verify(!panel.picking);
        verify(item("chooseNetworkAction").activeFocus && item("chooseNetworkAction").visualFocus);
    }
    function test_scan_error_and_external_scan_use_heading_slots() {
        panel.navigationFocusReason = Qt.TabFocusReason;
        panel.chooseNetwork();
        adapterState({scanning: true});
        compare(item("refreshAction").text, "Refresh");
        tryCompare(item("refreshAction"), "text", "Scanning…");
        adapterState({scanning: false});
        backend.ack();
        backend.errorCode = "Deadline";
        backend.errorText = "Diagnostic only";
        tryCompare(item("scanFailure"), "text", "Scan timed out");
        compare(item("scanFailure").color, PopupStyle.error);
        panel.scanFailure = "";
        panel.ownScan = false;
        adapterState({scanning: true});
        compare(item("refreshAction").text, "Scanning…");
        const calls = backend.calls.length;
        mouseClick(item("refreshAction"));
        compare(backend.calls.length, calls);
        adapterState({scanning: false});
        backend.errorCode = "";
        compare(item("refreshAction").text, "Refresh");
        mouseClick(item("refreshAction"));
        wait(Style.pendingDelay + 20);
        adapterState({scanning: true});
        compare(item("refreshAction").text, "Scanning…", "The delay starts at the press, not the station's later publish");
    }
    function test_empty_inventory_waits_for_scan_phase_not_dispatch_ack_and_refresh_failure_stays_scoped() {
        backend.snapshot = {adapters: [Object.assign({}, backend.snapshot.adapters[0], {connected: false, state: "disconnected", network: null})], entries: []};
        panel.navigationFocusReason = Qt.TabFocusReason;
        panel.chooseNetwork();
        wait(20);
        const empty = item("nearbyEmptyState");
        const refresh = item("refreshAction");
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "scan");
        verify(!backend.busy && !backend.pending);
        compare(empty.text, "");
        verify(!empty.visible);
        backend.ack();
        wait(20);
        compare(backend.replyRequestId, backend.requestId);
        compare(empty.text, "", "The helper publishes this acknowledgement before Scan completes");
        verify(panel.ownScan);
        verify(refresh.enabled && !refresh.pending, "The read must not occupy the write slot or wait on its own bookkeeping");
        adapterState({scanning: true});
        compare(empty.text, "");
        verify(refresh.pending);
        adapterState({scanning: false});
        wait(20);
        compare(empty.text, "", "A phase change alone does not acknowledge the Scan method's outcome");
        backend.completeScan();
        tryCompare(empty, "text", "No networks found");
        verify(!panel.ownScan);
        mouseClick(refresh);
        compare(backend.calls.length, 2);
        compare(empty.text, "");
        verify(!panel.sawScan, "Refresh must not reuse the preceding scan's true phase");
        backend.ack();
        wait(20);
        compare(empty.text, "");
        backend.errorCode = "Deadline";
        backend.errorText = "Diagnostic only";
        tryCompare(item("scanFailure"), "text", "Scan timed out");
        verify(!panel.ownScan);
        compare(empty.text, "", "A failed scan does not establish an empty result");
        mouseClick(refresh);
        compare(backend.calls.length, 3);
        compare(panel.scanFailure, "");
        compare(empty.text, "");
        adapterState({scanning: true});
        adapterState({scanning: false});
        backend.completeScan();
        tryCompare(empty, "text", "No networks found");
        compare(backend.calls.length, 3);
    }
    function test_scan_completion_snapshot_tuple_finishes_fast_scan_only_for_its_owner_data() {
        return [{tag: "lease", mismatch: "lease", value: "foreign"},
                {tag: "request", mismatch: "requestId", value: -1},
                {tag: "adapter", mismatch: "target", value: "/adapter/other"}];
    }
    function test_scan_completion_snapshot_tuple_finishes_fast_scan_only_for_its_owner(data) {
        backend.snapshot = {adapters: [Object.assign({}, backend.snapshot.adapters[0], {connected: false, state: "disconnected", network: null})], entries: []};
        panel.navigationFocusReason = Qt.TabFocusReason;
        panel.chooseNetwork();
        backend.ack();
        wait(20);
        const tuple = {lease: backend.lease, requestId: backend.requestId, target: "/adapter/one"};
        const wrong = Object.assign({}, tuple);
        wrong[data.mismatch] = data.value;
        backend.completeScan(wrong);
        wait(20);
        verify(panel.ownScan);
        compare(item("nearbyEmptyState").text, "");
        backend.completeScan(tuple);
        tryVerify(() => !panel.ownScan);
        compare(item("nearbyEmptyState").text, "No networks found");
        verify(!panel.sawScan, "The service completed before polling observed Scanning=true");
        verify(!backend.busy && !backend.pending);
        mouseClick(item("refreshAction"));
        compare(backend.calls.length, 2);
        wait(20);
        verify(panel.ownScan, "The preceding completion marker must not complete the new Refresh");
        compare(item("nearbyEmptyState").text, "");
        backend.completeScan();
        tryVerify(() => !panel.ownScan);
        compare(item("nearbyEmptyState").text, "No networks found");
    }
    function test_inventory_freeze_holds_arrivals_departure_gaps_and_open_prompts() {
        picker();
        const guest = row("/network/guest");
        const y = guest.mapToItem(panel, 0, 0).y;
        mouseMove(guest.command);
        tryVerify(() => panel.pointerInInventory);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries = snapshot.entries.filter(entry => entry.path !== "/network/guest");
        snapshot.entries.push({path: "/network/new", adapter: "/adapter/one", name: "New arrival", security: "open", available: true, signal: 99});
        backend.snapshot = snapshot;
        wait(20);
        compare(row("/network/guest"), guest);
        compare(guest.mapToItem(panel, 0, 0).y, y);
        verify(guest.command.inert);
        compare(guest.command.opacity, 0);
        verify(guest.command.Accessible.ignored);
        verify(!panel.nearbyRows().some(row => row.identity === "/network/new"));
        mouseClick(guest.command);
        compare(backend.calls.length, 0);
        mouseMove(test, 399, 1799);
        tryVerify(() => !panel.nearbyRows().some(row => row.identity === "/network/guest"));
        tryVerify(() => panel.nearbyRows().some(row => row.identity === "/network/new"));
        panel.closed();
        panel.reset();
        backend.snapshot = {adapters: backend.snapshot.adapters, entries: [{path: "/network/guest", adapter: "/adapter/one", name: "Guest", security: "psk", available: true, signal: 50}]};
        connectPrompt("freeze-prompt");
        item("passwordField").text = "synthetic-only";
        mouseMove(test, 399, 1799);
        const openSnapshot = JSON.parse(JSON.stringify(backend.snapshot));
        openSnapshot.entries.push({path: "/network/newer", adapter: "/adapter/one", name: "Newer arrival", security: "open", available: true, signal: 99});
        backend.snapshot = openSnapshot;
        wait(20);
        verify(panel.inventoryFrozen);
        compare(panel.nearbyRows().length, 1);
        compare(item("passwordField").text, "synthetic-only");
        backend.ready = false;
        tryCompare(item("passwordField"), "text", "");
        tryCompare(item("nearbyEmptyState"), "text", "Unknown");
        tryVerify(() => panel.nearbyRows().length === 0);
    }
    function test_forget_revalidates_known_path_and_escapes_untrusted_name() {
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[0].name = '<img src="invalid">';
        backend.snapshot = snapshot;
        picker();
        panel.beginForget(row("/network/studio").entry);
        wait(20);
        const question = row("/network/studio").cancelForget.parent.parent.children.find(child => child.text !== undefined);
        verify(question.text.includes("&lt;img"));
        verify(!question.text.includes('<img src='));
        snapshot.entries[0].known = "/known/replaced";
        backend.snapshot = JSON.parse(JSON.stringify(snapshot));
        wait(20);
        mouseClick(row("/network/studio").forgetCommand);
        compare(backend.calls.length, 0);
        compare(panel.forgetTarget, "");
    }
    function test_all_picker_band_counts_keep_unlit_paths_hollow_at_absolute_stroke() {
        picker();
        const command = row("/network/guest").command;
        const icon = command.readingItem.children[0];
        const shape = icon.children.find(child => child.data && Array.from(child.data).some(path => path.strokeWidth !== undefined));
        verify(shape);
        const paths = Array.from(shape.data).filter(path => path.strokeWidth !== undefined);
        compare(paths.length, 3);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        for (const sample of [{signal: 80, waves: 3}, {signal: 50, waves: 2}, {signal: 20, waves: 1}]) {
            snapshot.entries[1].signal = sample.signal;
            backend.snapshot = JSON.parse(JSON.stringify(snapshot));
            tryCompare(icon, "waves", sample.waves);
            compare(icon.opacity, 1);
            compare(command.opacity, 1);
            for (let i = 0; i < paths.length; i++) {
                const lit = sample.waves >= 3 - i;
                compare(paths[i].fillColor.a, lit ? 1 : 0);
                compare(paths[i].strokeColor, PopupStyle.secondary);
                fuzzyCompare(paths[i].strokeWidth * icon.scale, lit ? 0 : 0.75, 0.0001);
            }
        }
        snapshot.entries[1].signal = null;
        backend.snapshot = JSON.parse(JSON.stringify(snapshot));
        tryCompare(icon, "waves", 3);
        compare(command.readingText, "Signal unknown");
    }
    function test_non_passphrase_method_is_rejected_with_setup_line() {
        picker();
        panel.actions.connectEntry("/network/guest");
        backend.prompt = Object.assign({}, backend.promptFor("unsupported", "Guest"), {kind: "RequestUserPassword"});
        tryCompare(row("/network/guest").command.statusLabel, "text", "Needs setup outside Harmony.");
        verify(!backend.prompt);
        compare(backend.responses, 0);
        compare(item("passwordField").text, "");
        verify(!item("credentials").showing);
    }
    function test_restart_clears_secret_and_maps_outcome_only_after_current_inventory_data() {
        return [{tag: "target-returns", present: true}, {tag: "target-gone", present: false}];
    }
    function test_restart_clears_secret_and_maps_outcome_only_after_current_inventory(data) {
        connectPrompt("restart");
        item("passwordField").text = "synthetic-only";
        backend.ready = false;
        backend.errorCode = "ServiceRestarted";
        backend.errorText = "Diagnostic only";
        backend.ack();
        tryCompare(item("passwordField"), "text", "");
        tryCompare(item("scanFailure"), "text", "Service restarted");
        tryVerify(() => panel.nearbyRows().length === 0);
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        if (!data.present)
            snapshot.entries = snapshot.entries.filter(entry => entry.path !== "/network/guest");
        backend.snapshot = snapshot;
        backend.ready = true;
        if (data.present) {
            tryVerify(() => panel.nearbyRows().some(row => row.identity === "/network/guest"));
            compare(row("/network/guest").command.statusLabel.text, "Wi-Fi service restarted. Try again.");
            compare(item("scanFailure").text, "");
        } else {
            tryCompare(item("scanFailure"), "text", "Service restarted");
            verify(!panel.nearbyRows().some(row => row.identity === "/network/guest"));
        }
        verify(!item("credentials").showing);
    }
}
