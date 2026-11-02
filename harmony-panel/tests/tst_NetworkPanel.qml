pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"
import "../components/PanelStyle.js" as Style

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
        panel.chooseNetwork();
        backend.ack();
        wait(20);
        backend.calls = [];
    }
    function connectPrompt(id) {
        if (!panel.picking)
            picker();
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[1].security = "psk";
        backend.snapshot = snapshot;
        panel.actions.connectEntry("/network/guest");
        backend.prompt = backend.promptFor(id || "password", "Guest");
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
        compare(entrance.amount, 0);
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
        verify(!item("backAction").visible);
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
        fuzzyCompare(entry.background.color.a, 0.03, 0.001);
        compare(entry.textColor, PopupStyle.quietHoverText);
        const original = PopupStyle.palette;
        PopupStyle.palette = Object.assign({}, original, {
            button: Object.assign({}, original.button, {
                focus: "#334455"
            })
        });
        compare(entry.background.color, PopupStyle.quietFocus);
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
        const footer = item("networkFooter");
        fuzzyCompare(summary.mapToItem(panel, 0, 0).x, 0, 0.1);
        fuzzyCompare(footer.mapToItem(panel, 0, 0).x, 0, 0.1);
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
        compare(item("networkFooter").spacing, 0);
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
        compare(findChild(entry, "actionLabel").horizontalAlignment, Text.AlignLeft);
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
        compare(backend.calls.length, 0);
        panel.back();
        compare(backend.calls.length, 0);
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
        verify(namedItems(row("/network/guest"), "").some(control => control.text === backend.errorText && control.visible));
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
        compare(entry.command.secondaryText, "Joining network…");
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
        compare(row("/network/studio").command.secondaryText, "Connected");
        verify(row("/network/third").command.enabled);
        mouseClick(row("/network/third").command);
        compare(backend.calls.length, 2);
        compare(backend.calls[1].target, "/network/third");
        verify(!row("/network/guest").command.pending);
        compare(row("/network/guest").command.secondaryText, "Open network");
        verify(row("/network/third").command.pending);
        snapshot.adapters[0].state = "connecting";
        snapshot.adapters[0].network = "/network/third";
        snapshot.adapters[0].connected = false;
        snapshot.entries[0].connected = false;
        backend.snapshot = JSON.parse(JSON.stringify(snapshot));
        compare(row("/network/studio").command.secondaryText, "Password required");
        verify(row("/network/third").command.pending);
    }
    function test_second_choice_ignores_only_superseded_prompt_until_helper_rejects_it() {
        connectPrompt("old");
        tryVerify(() => item("passwordField").activeFocus);
        item("passwordField").text = "synthetic-only";
        const snapshot = JSON.parse(JSON.stringify(backend.snapshot));
        snapshot.entries[0].connected = false;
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
        verify(!item("cancelConnection").visible, "The retained form already owns Cancel");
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
        verify(item("cancelPassword").visible && !item("cancelConnection").visible);
        backend.prompt = backend.promptFor("one-cancel-retry", "Guest");
        tryCompare(backend, "responses", 2);
        compare(field.selectedText, "");
        compare(field.text, "synthetic-only");
        const cancelled = backend.cancels;
        mouseClick(item("cancelPassword"));
        compare(backend.cancels, cancelled + 1);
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
        compare(field.selectedText, data.value);
        compare(panel.actions.localError, "Invalid credential length or format.");
        verify(field.activeFocus);
        field.text = "corrected-password";
        keyClick(Qt.Key_Return);
        compare(backend.responses, 1);
        compare(panel.actions.localError, "");
        verify(field.readOnly);
        compare(backend.calls.length, 1);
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
        compare(item("refreshAction").text, "Scanning…");
        verify(!item("refreshAction").enabled);
        verify(!findChild(panel, "cancelOperation"));
        const cancels = backend.cancels;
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
        compare(entry.command.background.height, entry.command.height - 8);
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
        const footer = item("networkFooter");
        verify(footer.mapToItem(panel, 0, 0).y > field.mapToItem(panel, 0, field.height).y);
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
        tryVerify(() => item("backAction").activeFocus);
        compare(backend.calls.length, 1);
    }
    function test_cancel_restores_pointer_or_keyboard_modality() {
        connectPrompt("pointer");
        tryVerify(() => item("passwordField").activeFocus);
        wait(20);
        mouseClick(item("cancelPassword"));
        tryVerify(() => item("backAction").activeFocus);
        verify(!item("backAction").visualFocus);
        backend.ack();
        connectPrompt("keyboard");
        tryVerify(() => item("passwordField").activeFocus);
        verify(panel.handleEscape());
        tryVerify(() => item("backAction").activeFocus);
        verify(item("backAction").visualFocus);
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
}
