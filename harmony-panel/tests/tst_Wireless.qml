pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."

TestCase {
    id: testCase
    name: "Wireless"
    when: windowShown
    visible: true
    width: 760
    height: 900
    property var backend: controller
    QtObject {
        id: controller
        property var snapshot: ({adapters: [], entries: []})
        property bool ready: true
        property bool busy: false
        property bool discovering: false
        property string errorText: ""
        property var prompt: null
        property var requests: []
        property int serial: 0
        property int requestId: 0
        property string lease: ""
        property bool pending: false
        property var powerIntent: null
        property int cancellations: 0
        function acquire() {
            lease = "lease:" + (++serial);
            return lease;
        }
        function release(lease) {
            prompt = null;
        }
        function cancel(lease) {
            cancellations++;
            prompt = null;
            busy = false;
        }
        function request(action, target, value, lease) {
            requestId++;
            requests = requests.concat([{action: action, target: target, value: value, lease: lease}]);
        }
        function requestPower(target, value, owner) {
            request("power", target, value, owner);
        }
        function respond(lease, id, value) {
            requests = requests.concat([{action: "respond", lease: lease, id: id, received: typeof value === "string" && value.length > 0}]);
            prompt = null;
        }
    }
    WirelessControls {
        id: controls
        width: 328
        controller: testCase.backend
    }
    function init() {
        controller.discovering = false;
        controller.snapshot = {
            adapters: [{path: "/adapter", name: "hci0", powered: true, scanning: false}],
            entries: [{path: "/network", adapter: "/adapter", name: "Example device", connected: true, saved: true, trusted: false, blocked: false}]
        };
        controller.requests = [];
        controller.prompt = null;
        controller.busy = false;
        controller.pending = false;
        controller.powerIntent = null;
        controller.ready = true;
        controller.errorText = "";
        controls.reset();
        wait(20);
    }
    function cleanup() {
        controls.closed();
        controls.animationsEnabled = true;
    }
    function test_open_does_not_scan() {
        compare(controller.requests.length, 0);
        compare(controls.adapterPath, "/adapter");
        mouseClick(findChild(controls, "wirelessScan"));
        compare(controller.requests.length, 1);
        compare(controller.requests[0].action, "scan");
    }
    function test_discovery_is_explicit() {
        addEntry("/nearby", {name: "Nearby"});
        compare(controls.displayedEntries.length, 1);
        compare(controls.displayedEntries[0].path, "/network");
        compare(controller.requests.length, 0);
        const button = findChild(controls, "wirelessScan");
        compare(button.text, "Pair device");
        mouseClick(button);
        compare(controls.displayedEntries.length, 1);
        compare(controls.displayedEntries[0].path, "/nearby");
        compare(controller.requests[0].action, "scan");
        verify(findChild(controls, "wirelessDiscoveryBack").visible);
        controller.discovering = true;
        controller.snapshot = Object.assign({}, controller.snapshot, {
            adapters: controller.snapshot.adapters.map(item => Object.assign({}, item, {scanning: true}))
        });
        compare(findChild(controls, "wirelessSection-Available").text, "Searching for devices…");
        controller.discovering = false;
        controller.snapshot = Object.assign({}, controller.snapshot, {
            adapters: controller.snapshot.adapters.map(item => Object.assign({}, item, {scanning: false}))
        });
        compare(findChild(controls, "wirelessSection-Available").text, "Available");
        verify(controls.handleEscape());
        compare(controls.displayedEntries.length, 1);
        verify(button.activeFocus);
        verify(!controls.handleEscape());
        mouseClick(button);
        wait(20);
        mouseClick(findChild(controls, "wirelessDiscoveryBack"));
        verify(!controls.showAvailable);
        compare(controls.displayedEntries.length, 1);
    }
    function test_saved_sections_and_collapsed_current_actions() {
        addEntry("/saved", {name: "Remembered", saved: true, trusted: true, available: false});
        wait(20);
        const saved = findChild(controls, "wirelessEntry-/saved");
        compare(saved.text, "Remembered");
        compare(controller.requests.length, 0);
    }
    function test_prompt_owner_password_and_clear() {
        controls.animationsEnabled = false;
        controls.request("connect", "/network", null);
        const card = findChild(controls, "wirelessCard-/network");
        const field = findChild(card, "wirelessPassword");
        controller.prompt = {lease: "other", requestId: controller.requestId, id: "p0", kind: "RequestPinCode", display: false};
        verify(!field.visible);
        controller.prompt = {lease: controls.lease, requestId: controller.requestId, id: "p1", kind: "RequestPinCode", display: false};
        verify(field.visible);
        compare(field.echoMode, TextInput.Password);
        field.text = "synthetic-password";
        verify(waitForRendering(card));
        mouseClick(findChild(card, "wirelessRespond"));
        compare(field.text, "");
        compare(controller.requests[1].received, true);
        compare(controller.prompt, null);
    }
    function test_close_clears_secret_and_lease() {
        controls.request("connect", "/network", null);
        showPrompt();
        const field = findChild(controls, "wirelessPassword");
        field.text = "synthetic-password";
        controls.closed();
        compare(field.text, "");
        compare(controls.lease, "");
        compare(controller.prompt, null);
    }
    function test_escape_confirmation_before_close() {
        controls.ask("forget", controller.snapshot.entries[0], null);
        verify(controls.confirmation !== null);
        verify(controls.handleEscape());
        compare(controls.confirmation, null);
        compare(controller.requests.length, 0);
        verify(controls.handleEscape());
        verify(!controls.handleEscape());
    }
    function test_confirm_forget_sends_exact_target() {
        controls.animationsEnabled = false;
        controls.ask("forget", controller.snapshot.entries[0], null);
        const card = findChild(controls, "wirelessCard-/network");
        verify(waitForRendering(card));
        mouseClick(findChild(card, "wirelessConfirm"));
        compare(controller.requests.length, 1);
        compare(controller.requests[0].action, "forget");
        compare(controller.requests[0].target, "/network");
        compare(controls.confirmation, null);
    }
    function test_forget_confirmation_stays_at_entry_and_restores_focus() {
        const row = findChild(controls, "wirelessMore-/network");
        mouseClick(row);
        controls.ask("forget", controller.snapshot.entries[0], null, row);
        wait(20);
        const cancel = findChild(controls, "wirelessCancelConfirmation");
        const confirm = findChild(controls, "wirelessConfirm");
        verify(cancel.visible && confirm.visible);
        verify(cancel.activeFocus);
        verify(cancel.mapToItem(controls, 0, 0).y > row.mapToItem(controls, 0, row.height).y);
        verify(!findChild(controls, "wirelessActions-/network").visible);
        mouseClick(cancel);
        compare(controls.confirmation, null);
        verify(row.activeFocus);
        verify(findChild(controls, "wirelessActions-/network").visible);
        compare(controller.requests.length, 0);
    }
    function addEntry(path, overrides) {
        const item = Object.assign({path: path, adapter: "/adapter", name: "Long device name that must never overlap actions", saved: false, connected: false, available: true, blocked: false, trusted: false}, overrides || {});
        controller.snapshot = Object.assign({}, controller.snapshot, {entries: controller.snapshot.entries.concat([item])});
        return item;
    }
    function showPrompt(kind) {
        controller.busy = true;
        controller.prompt = {lease: controls.lease, requestId: controller.requestId, id: "credential", kind: kind || "RequestPinCode", name: "Untrusted display name", display: false, code: "123456"};
    }
    function test_more_action_centers_glyph_within_hit_area() {
        addEntry("/saved", {saved: true});
        wait(20);
        const more = findChild(controls, "wirelessMore-/saved");
        const glyph = findChild(more, "wirelessMoreGlyph");
        compare(glyph.horizontalAlignment, Text.AlignHCenter);
        fuzzyCompare(glyph.mapToItem(more, glyph.width / 2, glyph.height / 2).x, more.width / 2, 0.5);
        fuzzyCompare(glyph.mapToItem(more, glyph.width / 2, glyph.height / 2).y, more.height / 2, 0.5);
    }
    function test_saved_device_name_is_vertically_centered_without_metadata() {
        addEntry("/saved", {saved: true});
        wait(20);
        const name = findChild(controls, "wirelessEntry-/saved");
        const label = findChild(controls, "wirelessNameLabel-/saved");
        const primary = findChild(controls, "wirelessPrimary-/saved");
        fuzzyCompare(label.mapToItem(name, 0, label.height / 2).y, name.height / 2, 0.5);
        verify(primary.mapToItem(controls, 0, 0).y >= name.mapToItem(controls, 0, name.height).y + 8);
        fuzzyCompare(primary.label.mapToItem(controls, 0, 0).x, label.mapToItem(controls, 0, 0).x, 0.5);
    }
    function test_bluetooth_primary_needs_no_entry_page() {
        addEntry("/saved", {saved: true});
        wait(20);
        const primary = findChild(controls, "wirelessPrimary-/saved");
        verify(primary.visible && primary.enabled);
        mouseClick(primary);
        compare(controller.requests[0].action, "connect");
        compare(controller.requests[0].target, "/saved");
        compare(controls.selectedPath, "");
        verify(controls.overview);
    }
    function test_pair_prompt_local_code_and_escape_cancel() {
        addEntry("/nearby");
        mouseClick(findChild(controls, "wirelessScan"));
        wait(20);
        mouseClick(findChild(controls, "wirelessPrimary-/nearby"));
        compare(controller.requests[1].action, "pair");
        showPrompt("RequestConfirmation");
        wait(20);
        const card = findChild(controls, "wirelessCard-/nearby");
        compare(findChild(card, "wirelessPrompt").text, "Confirm code");
        compare(findChild(card, "wirelessCode").text, "123456");
        verify(!findChild(card, "wirelessPassword").visible);
        verify(controls.handleEscape());
        compare(controller.prompt, null);
        verify(controls.showAvailable);
        verify(controls.handleEscape());
        verify(controls.overview);
    }
    function test_stale_request_and_replaced_popup_lease_clear_secret() {
        controls.request("connect", "/network", null);
        showPrompt();
        const field = findChild(controls, "wirelessPassword");
        field.text = "synthetic-password";
        controller.prompt = Object.assign({}, controller.prompt, {requestId: controller.requestId - 1});
        compare(field.text, "");
        verify(!field.visible);
        showPrompt();
        field.text = "synthetic-password";
        controller.acquire();
        verify(!controls.ownsLease);
        verify(!field.visible);
        compare(field.text, "");
        verify(!controls.powerReady);
    }
    function test_busy_target_and_local_error() {
        addEntry("/saved", {saved: true});
        wait(20);
        mouseClick(findChild(controls, "wirelessPrimary-/saved"));
        controller.busy = true;
        compare(findChild(controls, "wirelessPrimary-/saved").text, "Working…");
        compare(findChild(controls, "wirelessPrimary-/network").text, "Disconnect");
        verify(!findChild(controls, "wirelessPrimary-/network").enabled);
        controller.errorText = "Connection failed; retry.";
        controller.busy = false;
        verify(!findChild(controls, "wirelessError").visible);
        const error = findChild(findChild(controls, "wirelessCard-/saved"), "wirelessEntryError");
        verify(error.visible);
        compare(error.text, controller.errorText);
        controller.ready = false;
        verify(findChild(controls, "wirelessError").visible);
        compare(findChild(controls, "wirelessError").text, "Change not confirmed. Retry when available.");
        compare(controls.status, "Unavailable");
        compare(controls.displayedEntries.length, 0);
        verify(!controls.powerReady);
    }
    function test_background_failure_hides_stale_connections_without_banner_or_writes() {
        controller.ready = false;
        controller.errorText = "Wireless controller unavailable; use external controls.";
        compare(controls.status, "Unavailable");
        compare(controls.displayedEntries.length, 0);
        verify(!findChild(controls, "wirelessError").visible);
        verify(findChild(controls, "wirelessScan").enabled);
        controls.togglePower();
        controls.request("connect", "/network", null);
        compare(controller.requests.length, 0);
        controller.ready = true;
        verify(!findChild(controls, "wirelessEntryError").visible);
        compare(controls.status, "On · 1 connected");
        controls.request("forget", "/gone", null);
        compare(controller.requests.length, 0);
    }
    function test_unready_prompt_clears_secrets_and_cannot_respond() {
        controls.request("connect", "/network", null);
        showPrompt();
        const field = findChild(controls, "wirelessPassword");
        field.text = "synthetic-password";
        controller.ready = false;
        compare(controls.prompt, null);
        compare(controls.displayedEntries.length, 0);
        compare(controller.requests.length, 1);
    }
    function test_successful_request_does_not_own_later_background_failure() {
        controls.request("connect", "/network", null);
        controller.busy = true;
        controller.busy = false;
        controller.ready = false;
        controller.errorText = "Wireless controller unavailable; use external controls.";
        compare(controls.actionError, "");
        verify(!findChild(controls, "wirelessError").visible);
    }
    function test_interrupted_request_keeps_local_recovery_when_process_exits() {
        controls.request("connect", "/network", null);
        controller.busy = true;
        controller.ready = false;
        controller.busy = false;
        controller.errorText = "Wireless controller unavailable; use external controls.";
        compare(controls.actionError, "Change not confirmed. Retry when available.");
        verify(findChild(controls, "wirelessError").visible);
        verify(!controls.actionable);
    }
    function test_long_name_action_bounds() {
        addEntry("/saved", {saved: true});
        wait(20);
        const name = findChild(controls, "wirelessEntry-/saved");
        const action = findChild(controls, "wirelessPrimary-/saved");
        const more = findChild(controls, "wirelessMore-/saved");
        verify(name.width > 0);
        verify(name.x + name.width + 8 <= more.x);
        verify(action.mapToItem(controls, 0, 0).y >= name.mapToItem(controls, 0, name.height).y + 8);
        fuzzyCompare(action.label.mapToItem(controls, 0, 0).x, name.mapToItem(controls, 0, 0).x, 0.5);
        verify(more.x + more.width <= name.parent.width);
        compare(action.leftPadding, 12);
        compare(action.rightPadding, 12);
        verify(action.height >= 36);
    }
    function test_trust_confirmation_is_local_and_preserves_readback() {
        controls.animationsEnabled = false;
        addEntry("/saved", {saved: true});
        wait(20);
        mouseClick(findChild(controls, "wirelessMore-/saved"));
        tryCompare(findChild(controls, "wirelessActions-/saved"), "animating", false);
        verify(waitForRendering(controls));
        mouseClick(findChild(controls, "wirelessTrust-/saved"));
        wait(20);
        const card = findChild(controls, "wirelessCard-/saved");
        compare(findChild(card, "wirelessConfirmationText").text, "Trust device?");
        const confirm = findChild(card, "wirelessConfirm");
        confirm.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        compare(controller.requests[0].action, "trust");
        compare(controller.requests[0].target, "/saved");
        compare(controller.requests[0].value, true);
        compare(card.entry.trusted, false);
    }
}
