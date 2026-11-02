pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"
import "../Network.js" as Network
import "GeometryAssertions.js" as Geometry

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
        property var snapshot: ({
                adapters: [
                    {
                        path: "/adapter",
                        name: "wlan0",
                        powered: true,
                        scanning: false
                    }
                ],
                entries: [
                    {
                        path: "/network",
                        adapter: "/adapter",
                        name: "Example Wi-Fi",
                        connected: true,
                        saved: true,
                        trusted: false,
                        blocked: false,
                        signal: 84,
                        security: "psk"
                    }
                ]
            })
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
        property bool optimisticPower: false
        property var powerIntent: null
        property string powerTarget: ""
        property string powerOwner: ""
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
            requests = requests.concat([
                {
                    action: action,
                    target: target,
                    value: value,
                    lease: lease
                }
            ]);
        }
        function requestPower(target, value, owner) {
            if (optimisticPower) {
                powerIntent = value;
                powerTarget = target;
                powerOwner = owner;
            }
            request("power", target, value, owner);
        }
        function respond(lease, id, value) {
            requests = requests.concat([
                {
                    action: "respond",
                    lease: lease,
                    id: id,
                    received: typeof value === "string" && value.length > 0
                }
            ]);
            prompt = null;
        }
    }
    WirelessControls {
        id: controls
        width: 328
        controller: testCase.backend
        kind: "wifi"
    }
    function init() {
        controls.details = [];
        controls.kind = "wifi";
        controller.discovering = false;
        controller.snapshot = {
            adapters: [
                {
                    path: "/adapter",
                    name: "wlan0",
                    powered: true,
                    scanning: false
                }
            ],
            entries: [
                {
                    path: "/network",
                    adapter: "/adapter",
                    name: "Example Wi-Fi",
                    connected: true,
                    saved: true,
                    trusted: false,
                    blocked: false,
                    signal: 84,
                    security: "psk"
                }
            ]
        };
        controller.requests = [];
        controller.prompt = null;
        controller.busy = false;
        controller.pending = false;
        controller.optimisticPower = false;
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
    function test_discovery_is_explicit_data() {
        return [
            {
                tag: "wifi",
                kind: "wifi",
                label: "Join network"
            },
            {
                tag: "bluetooth",
                kind: "bluetooth",
                label: "Pair device"
            }
        ];
    }
    function test_discovery_is_explicit(data) {
        controls.kind = data.kind;
        controller.snapshot = Object.assign({}, controller.snapshot, {
            entries: controller.snapshot.entries.concat([
                {
                    path: "/nearby",
                    adapter: "/adapter",
                    name: "Nearby",
                    connected: false,
                    saved: false,
                    trusted: false,
                    blocked: false,
                    signal: 60,
                    security: "psk"
                }
            ])
        });
        compare(controls.displayedEntries.length, 1);
        compare(controls.displayedEntries[0].path, "/network");
        compare(controller.requests.length, 0);
        const button = findChild(controls, "wirelessScan");
        compare(button.text, data.label);
        mouseClick(button);
        compare(controls.displayedEntries.length, 1);
        compare(controls.displayedEntries[0].path, "/nearby");
        compare(controller.requests[0].action, "scan");
        verify(findChild(controls, "wirelessDiscoveryBack").visible);
        controller.discovering = data.kind === "bluetooth";
        controller.snapshot = Object.assign({}, controller.snapshot, {
            adapters: controller.snapshot.adapters.map(item => Object.assign({}, item, {
                    scanning: true
                }))
        });
        compare(findChild(controls, "wirelessSection-Available").text, data.kind === "bluetooth" ? "Searching for devices…" : "Scanning…");
        controller.discovering = false;
        controller.snapshot = Object.assign({}, controller.snapshot, {
            adapters: controller.snapshot.adapters.map(item => Object.assign({}, item, {
                    scanning: false
                }))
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
        compare(controls.selectedPath, "");
        const actions = findChild(controls, "wirelessActions-/network");
        verify(!actions.visible);
        controller.snapshot = Object.assign({}, controller.snapshot, {
            entries: controller.snapshot.entries.concat([
                {
                    path: "/saved",
                    adapter: "/adapter",
                    name: "Remembered",
                    connected: false,
                    saved: true,
                    trusted: true,
                    blocked: false,
                    signal: 0,
                    security: "psk",
                    available: false
                }
            ])
        });
        wait(20);
        const current = findChild(controls, "wirelessEntry-/network");
        mouseClick(current);
        verify(findChild(controls, "wirelessActions-/network").visible);
        mouseClick(current);
        verify(!findChild(controls, "wirelessActions-/network").visible);
        controls.kind = "bluetooth";
        const saved = findChild(controls, "wirelessEntry-/saved");
        compare(saved.text, "Remembered");
        compare(controller.requests.length, 0);
    }
    function test_saved_wifi_submenu_back_escape_and_reset() {
        controller.snapshot = Object.assign({}, controller.snapshot, {
            entries: controller.snapshot.entries.concat([
                {
                    path: "/saved",
                    adapter: "/adapter",
                    name: "Remembered",
                    connected: false,
                    saved: true,
                    available: false,
                    trusted: false,
                    blocked: false,
                    security: "psk",
                    signal: 0
                }
            ])
        });
        wait(20);
        compare(findChild(controls, "wirelessEntry-/saved"), null);
        const button = findChild(controls, "wirelessSaved");
        mouseClick(button);
        verify(controls.showSaved);
        verify(findChild(controls, "wirelessEntry-/saved").visible);
        compare(findChild(controls, "wirelessEntry-/network"), null);
        compare(controller.requests.length, 0);
        verify(controls.handleEscape());
        verify(!controls.showSaved);
        verify(button.activeFocus);
        mouseClick(button);
        wait(20);
        mouseClick(findChild(controls, "wirelessSavedBack"));
        verify(!controls.showSaved);
        mouseClick(button);
        controls.reset();
        verify(!controls.showSaved);
    }
    function test_prompt_owner_password_and_clear() {
        controls.animationsEnabled = false;
        controls.request("connect", "/network", null);
        const card = findChild(controls, "wirelessCard-/network");
        const field = findChild(card, "wirelessPassword");
        controller.prompt = {
            lease: "other",
            requestId: controller.requestId,
            id: "p0",
            kind: "RequestPassphrase",
            name: "Fake network",
            display: false
        };
        verify(!field.visible);
        controller.prompt = {
            lease: controls.lease,
            requestId: controller.requestId,
            id: "p1",
            kind: "RequestPassphrase",
            name: "Fake network",
            display: false
        };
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
        controller.prompt = {
            lease: controls.lease,
            requestId: controller.requestId,
            id: "p1",
            kind: "RequestPassphrase",
            name: "Fake",
            display: false
        };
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
        const row = findChild(controls, "wirelessEntry-/network");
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
        const item = Object.assign({
            path: path,
            adapter: "/adapter",
            name: "Long device or SSID name that must never overlap actions",
            saved: false,
            connected: false,
            available: true,
            blocked: false,
            trusted: false,
            security: "psk",
            signal: 67
        }, overrides || {});
        controller.snapshot = Object.assign({}, controller.snapshot, {
            entries: controller.snapshot.entries.concat([item])
        });
        return item;
    }
    function beginPendingScan() {
        addEntry("/nearby");
        mouseClick(findChild(controls, "wirelessScan"));
        controller.pending = true;
        controller.busy = true;
    }
    function test_wifi_choice_activation_data() {
        return [
            {
                tag: "join-click",
                saved: false,
                key: 0
            },
            {
                tag: "join-enter",
                saved: false,
                key: Qt.Key_Return
            },
            {
                tag: "join-space",
                saved: false,
                key: Qt.Key_Space
            },
            {
                tag: "saved-click",
                saved: true,
                key: 0
            },
            {
                tag: "saved-enter",
                saved: true,
                key: Qt.Key_Return
            },
            {
                tag: "saved-space",
                saved: true,
                key: Qt.Key_Space
            }
        ];
    }
    function test_wifi_choice_activation(data) {
        controls.animationsEnabled = false;
        addEntry("/choice", {
            saved: data.saved,
            name: "Guest"
        });
        addEntry("/next", {
            saved: data.saved,
            name: "Office"
        });
        controls.showSaved = data.saved;
        controls.showAvailable = !data.saved;
        const row = findChild(controls, "wirelessEntry-/choice");
        const card = findChild(controls, "wirelessCard-/choice");
        verify(waitForRendering(row));
        verify(card.height >= 52 && card.height <= 56, "Compact choice height: " + card.height);
        const next = findChild(controls, "wirelessCard-/next");
        compare(next.mapToItem(controls, 0, 0).y - card.mapToItem(controls, 0, card.height).y, 4);
        verify(!findChild(card, "wirelessPrimary-/choice").visible);
        row.forceActiveFocus(Qt.TabFocusReason);
        compare(controller.requests.length, 0);
        if (data.key)
            keyClick(data.key);
        else
            mouseClick(row);
        compare(controller.requests.length, 1);
        compare(controller.requests[0].action, "connect");
        compare(controller.requests[0].target, "/choice");
        compare(controls.selectedPath, "");
        controller.pending = true;
        verify(!row.enabled);
        mouseClick(row);
        compare(controller.requests.length, 1);
    }
    function test_wifi_more_is_separate_and_unavailable_row_skips_keyboard_focus() {
        controls.animationsEnabled = false;
        addEntry("/saved", {
            saved: true,
            available: false
        });
        controls.showSaved = true;
        const back = findChild(controls, "wirelessSavedBack");
        const more = findChild(controls, "wirelessMore-/saved");
        verify(waitForRendering(more));
        back.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        verify(more.activeFocus);
        keyClick(Qt.Key_Space);
        compare(controls.selectedPath, "/saved");
        verify(findChild(controls, "wirelessForget-/saved").enabled);
        compare(controller.requests.length, 0);
        mouseClick(more);
        compare(controls.selectedPath, "");
        compare(controller.requests.length, 0);
    }
    function test_wifi_activation_rechecks_snapshot_and_security() {
        const stale = addEntry("/nearby");
        controls.showAvailable = true;
        for (const change of [
            {
                available: false
            },
            {
                blocked: true
            },
            {
                security: "8021x"
            },
            {
                security: "unknown"
            },
            {
                connected: true
            }
        ]) {
            controller.snapshot = Object.assign({}, controller.snapshot, {
                entries: [Object.assign({}, stale, change)]
            });
            controls.activate(stale, null);
            compare(controller.requests.length, 0);
        }
        controller.snapshot = Object.assign({}, controller.snapshot, {
            entries: []
        });
        controls.activate(stale, null);
        compare(controller.requests.length, 0);
    }
    function test_wifi_password_cancel_restores_activated_row() {
        controls.animationsEnabled = false;
        addEntry("/nearby");
        controls.showAvailable = true;
        const row = findChild(controls, "wirelessEntry-/nearby");
        verify(waitForRendering(row));
        row.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(controller.requests.length, 1);
        showPrompt();
        const card = findChild(controls, "wirelessCard-/nearby");
        const field = findChild(card, "wirelessPassword");
        tryCompare(field, "activeFocus", true);
        field.text = "synthetic-password";
        keyClick(Qt.Key_Tab);
        const cancel = findChild(card, "wirelessCancelPrompt");
        verify(cancel.activeFocus);
        keyClick(Qt.Key_Space);
        compare(field.text, "");
        compare(controller.prompt, null);
        tryCompare(row, "activeFocus", true);
        verify(row.visualFocus);
        compare(controller.requests.length, 1);
        verify(controls.showAvailable);
    }
    function test_list_navigation_remains_available_while_scan_finishes() {
        beginPendingScan();
        controls.leaveDiscovery();
        // Real helper cancellation is asynchronous, unlike this fixture's cancel().
        controller.busy = true;
        const join = findChild(controls, "wirelessScan");
        const saved = findChild(controls, "wirelessSaved");
        verify(join.enabled);
        verify(saved.enabled);
        mouseClick(saved);
        verify(controls.showSaved);
        compare(controller.requests.length, 1);
        controls.leaveSaved();
        controller.busy = true;
        verify(waitForRendering(join));
        mouseClick(join);
        verify(controls.showAvailable);
        compare(controller.requests.length, 1);
        verify(!join.enabled); // Refresh still waits; no duplicate scan.
    }
    function test_list_navigation_does_not_require_power_or_fresh_state() {
        controller.ready = false;
        const join = findChild(controls, "wirelessScan");
        verify(join.enabled);
        verify(findChild(controls, "wirelessSaved").enabled);
        mouseClick(join);
        verify(controls.showAvailable);
        compare(controller.requests.length, 0);
        verify(!join.enabled);
    }
    function test_submenu_return_focus_tracks_input_method_data() {
        return [
            {
                tag: "discovery-mouse",
                saved: false,
                keyboard: false
            },
            {
                tag: "saved-mouse",
                saved: true,
                keyboard: false
            },
            {
                tag: "discovery-keyboard",
                saved: false,
                keyboard: true
            },
            {
                tag: "saved-keyboard",
                saved: true,
                keyboard: true
            }
        ];
    }
    function test_submenu_return_focus_tracks_input_method(data) {
        const trigger = findChild(controls, data.saved ? "wirelessSaved" : "wirelessScan");
        mouseClick(trigger);
        const back = findChild(controls, data.saved ? "wirelessSavedBack" : "wirelessDiscoveryBack");
        verify(waitForRendering(back));
        if (data.keyboard) {
            back.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Space);
        } else {
            mouseClick(back);
        }
        mouseMove(controls, controls.width + 30, 0);
        verify(controls.overview);
        verify(trigger.activeFocus);
        compare(trigger.visualFocus, data.keyboard);
        verify(!trigger.down);
        verify(!trigger.hovered);
    }
    function test_escape_from_submenu_keeps_keyboard_focus_visible() {
        mouseClick(findChild(controls, "wirelessScan"));
        const back = findChild(controls, "wirelessDiscoveryBack");
        verify(waitForRendering(back));
        back.forceActiveFocus(Qt.OtherFocusReason);
        verify(controls.handleEscape());
        const trigger = findChild(controls, "wirelessScan");
        verify(trigger.activeFocus);
        verify(trigger.visualFocus);
        verify(!trigger.down);
    }
    function test_connect_during_scan_queues_once_and_dispatches_after_ack() {
        beginPendingScan();
        const connect = findChild(controls, "wirelessEntry-/nearby");
        verify(connect.enabled);
        compare(findChild(controls, "wirelessSection-Available").text, "Scanning…");
        mouseClick(connect);
        compare(controls.queuedConnect, "/nearby");
        compare(findChild(controls, "wirelessMetadata-/nearby").text, "Connecting…");
        compare(controller.requests.length, 1);
        verify(!connect.enabled);
        controller.busy = false;
        wait(0);
        compare(controller.requests.length, 1); // Still waiting for acknowledgement.
        controller.pending = false;
        tryCompare(controller, "requests", [
            {
                action: "scan",
                target: "/adapter",
                value: null,
                lease: controls.lease
            },
            {
                action: "connect",
                target: "/nearby",
                value: null,
                lease: controls.lease
            }
        ]);
        compare(controls.queuedConnect, "");
    }
    function test_leaving_discovery_cancels_queued_connection() {
        beginPendingScan();
        mouseClick(findChild(controls, "wirelessEntry-/nearby"));
        controls.leaveDiscovery();
        controller.pending = false;
        controller.busy = false;
        wait(0);
        compare(controller.requests.length, 1);
        compare(controls.queuedConnect, "");
    }
    function test_queued_connection_revalidates_network_after_scan() {
        beginPendingScan();
        mouseClick(findChild(controls, "wirelessEntry-/nearby"));
        controller.snapshot = Object.assign({}, controller.snapshot, {
            entries: controller.snapshot.entries.filter(item => item.path !== "/nearby")
        });
        controller.pending = false;
        controller.busy = false;
        tryCompare(controls, "queuedConnect", "");
        compare(controller.requests.length, 1);
        compare(controls.connectionError, "Network changed. Choose a network again.");
    }
    function test_controller_loss_drops_queued_connection() {
        beginPendingScan();
        mouseClick(findChild(controls, "wirelessEntry-/nearby"));
        controller.ready = false;
        compare(controls.queuedConnect, "");
        controller.pending = false;
        controller.busy = false;
        controller.ready = true;
        wait(0);
        compare(controller.requests.length, 1);
    }
    function showPrompt(kind) {
        controller.busy = true;
        controller.prompt = {
            lease: controls.lease,
            requestId: controller.requestId,
            id: "credential",
            kind: kind || "RequestPassphrase",
            name: "Untrusted display name",
            display: false,
            code: "123456"
        };
    }
    function test_direct_saved_actions_and_out_of_range_forget() {
        controls.animationsEnabled = false;
        addEntry("/saved", {
            saved: true,
            available: false
        });
        mouseClick(findChild(controls, "wirelessSaved"));
        wait(20);
        const primary = findChild(controls, "wirelessPrimary-/saved");
        verify(!primary.visible);
        const row = findChild(controls, "wirelessEntry-/saved");
        verify(!row.enabled);
        compare(findChild(controls, "wirelessMetadata-/saved").text, "Out of range");
        mouseClick(row);
        compare(controller.requests.length, 0);
        mouseClick(findChild(controls, "wirelessMore-/saved"));
        tryCompare(findChild(controls, "wirelessActions-/saved"), "animating", false);
        verify(waitForRendering(controls));
        mouseClick(findChild(controls, "wirelessForget-/saved"));
        const card = findChild(controls, "wirelessCard-/saved");
        compare(findChild(card, "wirelessConfirmationText").text, "Forget network?");
        verify(waitForRendering(card));
        verify(findChild(card, "wirelessCancelConfirmation").activeFocus);
        mouseClick(findChild(card, "wirelessConfirm"));
        compare(controller.requests[0].target, "/saved");
        compare(controller.requests[0].action, "forget");
    }
    function test_more_action_centers_glyph_within_hit_area() {
        controls.kind = "bluetooth";
        addEntry("/saved", {
            saved: true
        });
        wait(20);
        const more = findChild(controls, "wirelessMore-/saved");
        const glyph = findChild(more, "wirelessMoreGlyph");
        compare(glyph.horizontalAlignment, Text.AlignHCenter);
        fuzzyCompare(glyph.mapToItem(more, glyph.width / 2, glyph.height / 2).x, more.width / 2, 0.5);
        fuzzyCompare(glyph.mapToItem(more, glyph.width / 2, glyph.height / 2).y, more.height / 2, 0.5);
    }
    function test_expanded_commands_share_footer_and_stay_inside_card() {
        controls.animationsEnabled = false;
        mouseClick(findChild(controls, "wirelessEntry-/network"));
        const card = findChild(controls, "wirelessCard-/network");
        verify(waitForRendering(card));
        const divider = findChild(card, "wirelessActionsSeparator");
        verify(divider.visible);
        compare(divider.height, 1);
        for (const key of ["wirelessDisconnect", "wirelessForget-/network"]) {
            const action = findChild(card, key);
            compare(action.leftPadding, 12);
            compare(action.rightPadding, 12);
            Geometry.inset(testCase, action, card.background, 12, 0);
            Geometry.inset(testCase, action.label, action.background, 12, 4);
            compare(action.label.horizontalAlignment, Text.AlignLeft);
        }
        compare(findChild(card, "wirelessDetails"), null);
        const disconnect = findChild(card, "wirelessDisconnect");
        const forget = findChild(card, "wirelessForget-/network");
        compare(disconnect.mapToItem(card, 0, 0).y, forget.mapToItem(card, 0, 0).y);
        compare(disconnect.height, forget.height);
        compare(forget.x - disconnect.width, 8);
    }
    function test_disclosures_animate_and_settle_closed() {
        controls.details = [
            {
                label: "IPv4",
                value: "192.0.2.1"
            }
        ];
        const more = findChild(controls, "wirelessEntry-/network");
        const actions = findChild(controls, "wirelessActions-/network");
        mouseClick(more);
        tryCompare(actions, "animating", true);
        tryCompare(actions, "animating", false);
        const details = findChild(actions, "wirelessConnectionDetails");
        verify(details.visible && details.height > 0);
        mouseClick(more);
        tryCompare(actions, "height", 0);
        verify(!details.visible);
    }
    function test_inline_details_keep_complete_addresses_and_skip_diagnostics() {
        controls.animationsEnabled = false;
        const ipv6 = "2001:db8:1234:5678:90ab:cdef:1234:5678/128";
        controls.details = [
            {
                label: "Interface",
                value: "wlan0"
            },
            {
                label: "SSID",
                value: "Example Wi-Fi"
            },
            {
                label: "IPv4",
                value: "192.0.2.1/24"
            },
            {
                label: "IPv6",
                value: ipv6
            },
            {
                label: "IPv6",
                value: "2001:db8::2/64"
            },
            {
                label: "Signal",
                value: "84%"
            },
            {
                label: "Frequency",
                value: "5 GHz"
            },
            {
                label: "MAC",
                value: "02:00:00:00:00:01"
            },
            {
                label: "MTU",
                value: "1500"
            }
        ];
        const header = findChild(controls, "wirelessEntry-/network");
        header.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        const card = findChild(controls, "wirelessCard-/network");
        const details = findChild(card, "wirelessConnectionDetails");
        compare(details.rows.map(row => row.label), ["IPv4", "IPv6", "Security"]);
        compare(details.rows[1].value, ipv6);
        compare(details.rows[2].value, "Personal");
        compare(controls.details.length, 9);
        verify(waitForRendering(details));
        verify(details.height > 0);
        const disconnect = findChild(card, "wirelessDisconnect");
        verify(details.mapToItem(card, 0, details.height).y <= disconnect.mapToItem(card, 0, 0).y);
        disconnect.forceActiveFocus(Qt.TabFocusReason);
        verify(controls.handleEscape());
        verify(header.activeFocus && header.visualFocus);
        verify(!details.visible);
        compare(controller.requests.length, 0);
    }
    function test_inline_addresses_require_matching_connection() {
        controls.animationsEnabled = false;
        controls.details = [
            {
                label: "Interface",
                value: "wlan0"
            },
            {
                label: "SSID",
                value: "Previous network"
            },
            {
                label: "IPv4",
                value: "192.0.2.1"
            }
        ];
        mouseClick(findChild(controls, "wirelessEntry-/network"));
        const card = findChild(controls, "wirelessCard-/network");
        compare(card.connectionDetails.map(row => row.label), ["Security"]);
        controls.details = controls.details.map(row => row.label === "SSID" ? {
                label: "SSID",
                value: "Example Wi-Fi"
            } : row);
        compare(card.connectionDetails.map(row => row.label), ["IPv4", "Security"]);
        controls.details = controls.details.map(row => row.label === "Interface" ? {
                label: "Interface",
                value: "wlan1"
            } : row);
        compare(card.connectionDetails.map(row => row.label), ["Security"]);
        controls.details = [];
        compare(card.connectionDetails.map(row => row.label), ["Security"]);
        controller.snapshot = Object.assign({}, controller.snapshot, {
            adapters: controller.snapshot.adapters.map(item => Object.assign({}, item, {
                    powered: false
                }))
        });
        compare(card.connectionDetails, []);
        verify(!findChild(card, "wirelessConnectionDetails").visible);
        controller.ready = false;
        compare(controls.displayedEntries.length, 0);
    }
    function test_saved_network_never_shows_active_addresses() {
        controls.details = [
            {
                label: "Interface",
                value: "wlan0"
            },
            {
                label: "SSID",
                value: "Example Wi-Fi"
            },
            {
                label: "IPv4",
                value: "192.0.2.1"
            }
        ];
        addEntry("/saved", {
            saved: true,
            available: false
        });
        mouseClick(findChild(controls, "wirelessSaved"));
        mouseClick(findChild(controls, "wirelessMore-/saved"));
        const card = findChild(controls, "wirelessCard-/saved");
        compare(card.connectionDetails, []);
        verify(!findChild(card, "wirelessConnectionDetails").visible);
    }
    function test_tonal_commands_keep_edges_through_details_busy_error_and_confirmation() {
        controls.animationsEnabled = false;
        controls.details = [
            {
                label: "IPv4",
                value: "192.0.2.1",
                monospace: true
            }
        ];
        mouseClick(findChild(controls, "wirelessEntry-/network"));
        tryCompare(findChild(controls, "wirelessActions-/network"), "animating", false);
        waitForRendering(controls);
        const card = findChild(controls, "wirelessCard-/network");
        const disconnect = findChild(card, "wirelessDisconnect");
        const details = findChild(card, "wirelessConnectionDetails");
        const forget = findChild(card, "wirelessForget-/network");
        const more = findChild(card, "wirelessEntry-/network");
        const left = disconnect.mapToItem(card, 0, 0).x;
        const right = details.mapToItem(card, details.width, 0).x;
        verify(disconnect.tonal && forget.tonal);
        verify(!more.tonal);
        verify(details.visible);
        waitForRendering(controls);
        compare(disconnect.mapToItem(card, 0, 0).x, left);
        compare(forget.mapToItem(card, forget.width, 0).x, card.width - 12);
        compare(details.mapToItem(card, details.width, 0).x, right);
        verify(details.mapToItem(card, 0, 0).y < disconnect.mapToItem(card, 0, 0).y);
        compare(disconnect.mapToItem(card, 0, 0).y, forget.mapToItem(card, 0, 0).y);
        mouseClick(disconnect);
        controller.busy = true;
        verify(!disconnect.enabled);
        verify(details.enabled);
        compare(disconnect.mapToItem(card, 0, 0).x, left);
        compare(details.mapToItem(card, details.width, 0).x, right);
        controller.errorText = "Could not disconnect";
        controller.busy = false;
        verify(findChild(card, "wirelessEntryError").visible);
        verify(waitForRendering(controls));
        compare(disconnect.mapToItem(card, 0, 0).x, left);
        compare(details.mapToItem(card, details.width, 0).x, right);
        mouseClick(forget);
        verify(card.confirming);
        const cancel = findChild(card, "wirelessCancelConfirmation");
        const confirm = findChild(card, "wirelessConfirm");
        tryCompare(cancel, "activeFocus", true);
        verify(cancel.tonal && confirm.tonal);
        verify(cancel.mapToItem(card, 0, 0).x < confirm.mapToItem(card, 0, 0).x);
        mouseClick(cancel);
        compare(disconnect.mapToItem(card, 0, 0).x, left);
        compare(details.mapToItem(card, details.width, 0).x, right);
    }
    function test_current_connection_uses_centered_vector_chevron() {
        const more = findChild(controls, "wirelessEntry-/network");
        const icon = findChild(more, "wirelessEntryChevron");
        verify(icon.visible);
        verify(icon.custom);
        compare(icon.kind, "down");
        fuzzyCompare(icon.mapToItem(more, icon.width / 2, icon.height / 2).x, more.width - more.rightPadding - 14, 0.5);
        fuzzyCompare(icon.mapToItem(more, icon.width / 2, icon.height / 2).y, more.height / 2, 0.5);
        mouseClick(more);
        compare(icon.kind, "up");
        mouseClick(more);
        compare(icon.kind, "down");
    }
    function test_current_header_is_one_target_and_footer_is_independent() {
        controls.animationsEnabled = false;
        const header = findChild(controls, "wirelessEntry-/network");
        const overflow = findChild(controls, "wirelessMore-/network");
        verify(!overflow.visible);
        compare(header.width, header.parent.width);
        verify(header.disclosure);
        header.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        compare(controls.selectedPath, "/network");
        keyClick(Qt.Key_Return);
        compare(controls.selectedPath, "");
        mouseMove(header, 4, header.height / 2);
        tryCompare(header, "hovered", true);
        mouseMove(header, header.width - 14, header.height / 2);
        verify(header.hovered);
        mouseClick(header, header.width - 14, header.height / 2);
        compare(controls.selectedPath, "/network");
        compare(controller.requests.length, 0);
        header.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        const disconnect = findChild(controls, "wirelessDisconnect");
        verify(disconnect.activeFocus);
        // Observe an explicitly requested frame, even if focus paint is idle.
        Qt.callLater(() => controls.Window.window.update());
        verify(waitForRendering(controls));
        mouseClick(disconnect);
        compare(controller.requests.length, 1);
        compare(controller.requests[0].action, "disconnect");
        compare(controls.selectedPath, "/network");
        mouseClick(findChild(controls, "wirelessForget-/network"));
        compare(controls.confirmation.action, "forget");
        compare(controller.requests.length, 1);
        Qt.callLater(() => controls.Window.window.update());
        verify(waitForRendering(controls));
        mouseClick(findChild(controls, "wirelessCancelConfirmation"));
        verify(header.activeFocus);
        compare(controls.selectedPath, "/network");
    }
    function test_observer_mapping_preserves_raw_ssid_identity() {
        controls.animationsEnabled = false;
        const ssid = " Example  Wi-Fi ";
        controller.snapshot = Object.assign({}, controller.snapshot, {
            entries: controller.snapshot.entries.map(item => Object.assign({}, item, {
                    name: ssid
                }))
        });
        const view = Network.view({
            available: true,
            connected: true,
            kind: "wifi",
            interface: "wlan0",
            name: ssid,
            addresses: [
                {
                    family: "inet",
                    address: "192.0.2.1",
                    prefixlen: 24
                }
            ]
        });
        controls.details = view.details;
        const card = findChild(controls, "wirelessCard-/network");
        compare(view.details.find(row => row.label === "SSID").value, "Example Wi-Fi");
        compare(card.connectionDetails.map(row => row.label), ["IPv4", "Security"]);
        compare(card.connectionDetails[0].value, "192.0.2.1/24");
        controller.snapshot = Object.assign({}, controller.snapshot, {
            entries: controller.snapshot.entries.map(item => Object.assign({}, item, {
                    name: "Example Wi-Fi"
                }))
        });
        compare(card.connectionDetails.map(row => row.label), ["Security"]);
    }
    function test_saved_device_name_is_vertically_centered_without_metadata() {
        controls.kind = "bluetooth";
        addEntry("/saved", {
            saved: true
        });
        wait(20);
        const name = findChild(controls, "wirelessEntry-/saved");
        const label = findChild(controls, "wirelessNameLabel-/saved");
        const primary = findChild(controls, "wirelessPrimary-/saved");
        fuzzyCompare(label.mapToItem(name, 0, label.height / 2).y, name.height / 2, 0.5);
        verify(primary.mapToItem(controls, 0, 0).y >= name.mapToItem(controls, 0, name.height).y + 8);
        fuzzyCompare(primary.label.mapToItem(controls, 0, 0).x, label.mapToItem(controls, 0, 0).x, 0.5);
    }
    function test_bluetooth_primary_needs_no_entry_page() {
        controls.kind = "bluetooth";
        addEntry("/saved", {
            saved: true
        });
        wait(20);
        const primary = findChild(controls, "wirelessPrimary-/saved");
        verify(primary.visible && primary.enabled);
        mouseClick(primary);
        compare(controller.requests[0].action, "connect");
        compare(controller.requests[0].target, "/saved");
        compare(controls.selectedPath, "");
        verify(controls.overview);
    }
    function test_discovery_prompt_survives_refresh_and_missing_target() {
        controls.animationsEnabled = false;
        addEntry("/nearby");
        addEntry("/other");
        mouseClick(findChild(controls, "wirelessScan"));
        wait(20);
        mouseClick(findChild(controls, "wirelessEntry-/nearby"));
        showPrompt();
        wait(20);
        const card = findChild(controls, "wirelessCard-/nearby");
        const field = findChild(card, "wirelessPassword");
        verify(field.visible);
        field.text = "synthetic-password";
        const pos = field.mapToItem(card, 0, 0);
        verify(pos.x >= 12 && pos.y > 36);
        verify(pos.x + field.width <= card.width - 12);
        verify(pos.y + field.height <= card.height - 8);
        verify(findChild(controls, "wirelessEntry-/other").visible);
        controller.snapshot = Object.assign({}, controller.snapshot, {
            entries: controller.snapshot.entries.filter(item => item.path !== "/nearby").map(item => Object.assign({}, item, {
                    signal: 12
                }))
        });
        controller.prompt = Object.assign({}, controller.prompt);
        wait(20);
        compare(findChild(controls, "wirelessCard-/nearby"), card);
        compare(findChild(card, "wirelessPassword"), field);
        compare(field.text, "synthetic-password");
        verify(waitForRendering(card));
        mouseClick(findChild(card, "wirelessRespond"));
        compare(field.text, "");
        compare(controller.requests[2].received, true);
    }
    function test_pair_prompt_local_code_and_escape_cancel() {
        controls.kind = "bluetooth";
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
        controller.prompt = Object.assign({}, controller.prompt, {
            requestId: controller.requestId - 1
        });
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
        controls.kind = "bluetooth";
        addEntry("/saved", {
            saved: true
        });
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
        verify(findChild(controls, "wirelessScan").enabled); // Opens list, not a write.
        controls.togglePower();
        controls.request("connect", "/network", null);
        compare(controller.requests.length, 0);
        controller.ready = true;
        verify(!findChild(controls, "wirelessEntryError").visible);
        compare(controls.status, "Connected");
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
        controls.kind = "bluetooth";
        addEntry("/saved", {
            saved: true
        });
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
    Component {
        id: menuFrame
        PanelPopupFrame {
            width: 360
            height: 240
            contentComponent: Component {
                NetworkMenu {
                    controller: testCase.backend
                }
            }
        }
    }
    Component {
        id: powerButtonFixture
        WirelessPowerSwitch {}
    }
    function test_power_button_matches_tile_and_keeps_width_when_state_changes() {
        const button = createTemporaryObject(powerButtonFixture, testCase);
        compare(button.background.radius, 4);
        compare(button.text, "Off");
        verify(!button.inverted);
        const initialWidth = button.implicitWidth;
        button.powered = true;
        compare(button.text, "On");
        verify(button.inverted);
        compare(button.implicitWidth, initialWidth);
        compare(button.implicitHeight, 36);
        compare(button.contentItem.horizontalAlignment, Text.AlignHCenter);
        compare(button.contentItem.color, button.foregroundColor);
        button.cornerRadius = 0;
        compare(button.background.radius, 0);
    }
    function test_network_corner_rollback_and_selectable_summary() {
        controller.snapshot = Object.assign({}, controller.snapshot, {
            adapters: controller.snapshot.adapters.map(item => Object.assign({}, item, {
                    connected: true,
                    state: "connected",
                    network: "/network"
                }))
        });
        const frame = createTemporaryObject(menuFrame, testCase);
        frame.menu.animationsEnabled = false;
        frame.menu.networkState = {
            available: true,
            connected: true,
            kind: "wifi",
            signal: 84,
            primaryInterface: "wlan0",
            connections: [
                {
                    kind: "wifi",
                    interface: "wlan0",
                    ssid: "Example Wi-Fi",
                    ipv4: ["192.0.2.1/24"],
                    primaryFamilies: [4],
                    signal: 84
                }
            ]
        };
        frame.menu.reset();
        wait(20);
        const card = findChild(frame.menu, "wifiConnection");
        frame.menu.overflowMenu.clicked();
        tryVerify(() => findChild(frame.menu.overflowMenu.menuContent, "advancedAction") !== null);
        const advanced = findChild(frame.menu.overflowMenu.menuContent, "advancedAction");
        wait(20);
        compare(frame.radius, 8);
        compare(advanced.background.radius, 4);
        const power = findChild(frame.menu, "wifiPower");
        // Keyboard paint follows the switch track's uniformly enlarged contour.
        compare(power.background.width, 40);
        compare(power.background.height, 22.5);
        compare(power.background.radius, 11.25);
        const value = findChild(card, "connectionSummaryText");
        verify(value !== null);
        compare(value.text, "Example Wi-Fi");
        verify(value.readOnly);
        compare(value.font.family, frame.menu.font.family);
        frame.menu.cornerScale = 0;
        compare(frame.radius, 0);
        compare(advanced.background.radius, 0);
        compare(power.background.radius, 11.25);
        frame.menu.closed();
    }
    function test_wifi_power_intent_and_picker_scroll_clamp() {
        for (let i = 0; i < 12; i++)
            addEntry("/saved" + i, {
                saved: true
            });
        const frame = createTemporaryObject(menuFrame, testCase, {
            x: 380
        });
        frame.menu.reset();
        controller.optimisticPower = true;
        wait(20);
        const power = findChild(frame.menu, "wifiPower");
        verify(power.enabled && power.checked);
        power.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        compare(controller.requests[0].action, "power");
        compare(controller.requests[0].value, false);
        verify(!power.checked && power.pending);
        controller.pending = true;
        verify(power.enabled);
        controller.pending = false;
        controller.powerIntent = null;
        verify(power.checked && !power.pending, "A failed request returns to observed power");
        wait(20);
        frame.menu.chooseNetwork();
        wait(20);
        compare(frame.menu.actions.page, "nearby");
        compare(findChild(frame.menu, "savedTab"), null);
        const viewport = findChild(frame, "popupViewport");
        compare(frame.height, 240);
        verify(viewport.height <= frame.height);
        verify(viewport.contentHeight > viewport.height);
        viewport.contentY = 200;
        const previousHeight = viewport.contentHeight;
        controller.snapshot = Object.assign({}, controller.snapshot, {
            entries: controller.snapshot.entries.filter(item => item.path === "/network" || item.path === "/saved0")
        });
        tryVerify(() => viewport.contentHeight < previousHeight);
        tryVerify(() => viewport.contentY <= Math.max(0, viewport.contentHeight - viewport.height));
        frame.menu.back();
        compare(frame.menu.actions.page, "overview");
        tryCompare(viewport, "contentY", 0);
        frame.menu.closed();
    }
    function test_trust_confirmation_is_local_and_preserves_readback() {
        controls.animationsEnabled = false;
        controls.kind = "bluetooth";
        addEntry("/saved", {
            saved: true
        });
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
