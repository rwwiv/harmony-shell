import QtQuick
import QtTest
import QtQuick.Controls.Basic as Controls
import ".."
import "../components"
import "../components/PanelStyle.js" as Style
import "TailscaleFixture.js" as Tailscale

TestCase {
    id: testCase
    name: "VpnPanel"
    width: 430
    height: 900
    visible: true
    when: windowShown
    Component {
        id: controllerFactory
        VpnPanelFixture {}
    }
    Component {
        id: textMetricsFactory
        TextMetrics {}
    }
    Component {
        id: menuFactory
        VpnMenu {
            x: 16
            y: 16
            width: 328
            animationsEnabled: false
        }
    }
    Component {
        id: alignmentFrameFactory
        PanelPopupFrame {
            width: 360
            animationsEnabled: false
            contentComponent: VpnMenu {
                controller: VpnPanelFixture {}
            }
        }
    }
    Component {
        id: frameFactory
        PanelPopupFrame {
            width: 360
            height: 340
            animationsEnabled: false
            contentComponent: VpnMenu {
                advanced: true
                controller: VpnPanelFixture {}
            }
        }
    }
    SignalSpy {
        id: copySpy
        signalName: "copyRequested"
    }
    function fixture() {
        const controller = createTemporaryObject(controllerFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, {
            controller: controller
        });
        copySpy.target = menu;
        copySpy.clear();
        wait(0);
        return {
            controller: controller,
            menu: menu
        };
    }
    function control(f, name) {
        const item = findChild(f.menu, name);
        return item instanceof PopupSelector ? item.field : item;
    }
    function selector(f, name) {
        return findChild(f.menu, name);
    }
    function countNamed(item, name) {
        return (item.objectName === name ? 1 : 0) + Array.from(item.children || []).reduce((count, child) => count + countNamed(child, name), 0);
    }
    function test_exit_toggle_retains_confirmed_choice_and_requires_readback() {
        const f = fixture();
        const toggle = control(f, "exitNodeEnabled");
        mouseClick(toggle);
        compare(f.controller.calls, [["exit-node", ""]]);
        compare(toggle.value, false);
        f.controller.actionError = "Disable failed";
        compare(toggle.value, true);
        const off = Tailscale.snapshot();
        off.exitNode = "";
        f.controller.snapshot = off;
        compare(toggle.value, false);
        compare(selector(f, "exitNodeChooser").displayText, "Home gateway");
        mouseClick(toggle);
        compare(f.controller.calls[1], ["exit-node", "100.64.0.2"]);
        compare(toggle.value, true);
        f.controller.actionError = "Enable failed";
        compare(toggle.value, false);
        f.controller.snapshot = Tailscale.snapshot();
        compare(toggle.value, true);
        const chooser = control(f, "exitNodeChooser");
        const center = chooser.mapToItem(f.menu, 0, chooser.height / 2).y;
        compare(toggle.mapToItem(f.menu, 0, toggle.height / 2).y, center);
        const dot = control(f, "vpnStatusDot");
        const label = control(f, "vpnStatus");
        compare(dot.mapToItem(f.menu, 0, dot.height / 2).y, label.mapToItem(f.menu, 0, label.height / 2).y);
    }
    function test_off_closes_selector_and_preserves_account_owned_memory() {
        const f = fixture();
        f.menu.choosingExit = true;
        wait(0);
        const off = Tailscale.snapshot();
        off.tailscale = "disconnected";
        off.exitNode = "";
        f.controller.snapshot = off;
        verify(!control(f, "vpnRoutingGroup").visible);
        verify(!control(f, "exitNodeChooser").visible);
        verify(!control(f, "exitNodeEnabled").visible);
        verify(!f.menu.choosingExit);
        compare(f.controller.calls.length, 0);
        off.tailscale = "connected";
        f.controller.snapshot = JSON.parse(JSON.stringify(off));
        verify(control(f, "exitNodeEnabled").visible);
        mouseClick(control(f, "exitNodeEnabled"));
        compare(f.controller.calls, [["exit-node", "100.64.0.2"]]);
    }
    function test_active_selection_waits_for_readback_and_off_selection_is_local() {
        const f = fixture();
        const snap = Tailscale.snapshot();
        snap.exits[1].online = true;
        f.controller.snapshot = snap;
        f.controller.exitSelection.choose(snap.exits[1].address, snap.exits[1].id);
        compare(f.controller.calls, [["exit-node", snap.exits[1].address]]);
        compare(f.controller.exitSelection.selected.id, snap.exits[0].id);
        f.controller.actionError = "Change failed";
        compare(f.controller.exitSelection.selected.id, snap.exits[0].id);
        snap.exitNode = "";
        f.controller.snapshot = JSON.parse(JSON.stringify(snap));
        f.controller.exitSelection.choose(snap.exits[1].address, snap.exits[1].id);
        compare(f.controller.calls.length, 1);
        compare(f.controller.exitSelection.selected.id, snap.exits[1].id);
        compare(control(f, "exitNodeEnabled").value, false);
        mouseClick(control(f, "exitNodeEnabled"));
        compare(f.controller.calls[1], ["exit-node", snap.exits[1].address]);
    }
    function test_held_toggle_key_dispatches_once_and_pending_accepts_latest_intent() {
        const f = fixture();
        const toggle = control(f, "exitNodeEnabled");
        toggle.forceActiveFocus(Qt.TabFocusReason);
        keyPress(Qt.Key_Return);
        compare(f.controller.calls.length, 1);
        f.controller.actionBusy = true;
        keyRelease(Qt.Key_Return);
        keyClick(Qt.Key_Return);
        compare(f.controller.calls.length, 2);
        compare(toggle.value, true);
    }
    function test_unknown_missing_offline_reused_identity_pending_and_accounts_block_restore_data() {
        return ["unknown", "missing", "offline", "reused", "pending", "account", "tailnet"].map(tag => ({
                    tag: tag
                }));
    }
    function test_unknown_missing_offline_reused_identity_pending_and_accounts_block_restore(data) {
        const f = fixture();
        const snap = Tailscale.snapshot();
        snap.exitNode = "";
        if (data.tag === "missing")
            snap.exits = [];
        if (data.tag === "offline")
            snap.exits[0].online = false;
        if (data.tag === "reused")
            snap.exits[0].id = "other-node";
        if (data.tag === "account")
            snap.profile = "two";
        if (data.tag === "tailnet")
            snap.tailnet = "replacement.test";
        f.controller.snapshot = snap;
        if (data.tag === "unknown")
            f.controller.available = false;
        if (data.tag === "pending")
            f.controller.actionBusy = true;
        f.controller.exitSelection.toggle();
        compare(f.controller.calls.length, data.tag === "pending" ? 1 : 0);
        if (data.tag === "unknown") {
            compare(control(f, "exitNodeEnabled").value, null);
            compare(selector(f, "exitNodeChooser").displayText, "Unknown");
            verify(!control(f, "vpnRoutingGroup").visible);
            verify(f.controller.exitSelection.selected !== null);
        }
    }
    function test_no_previous_choice_requires_local_selection_without_silent_enable() {
        const controller = createTemporaryObject(controllerFactory, testCase, {
            snapshot: null
        });
        const snap = Tailscale.snapshot();
        snap.exitNode = "";
        controller.snapshot = snap;
        const menu = createTemporaryObject(menuFactory, testCase, {
            controller: controller
        });
        const f = {
            controller: controller,
            menu: menu
        };
        verify(!control(f, "exitNodeEnabled").enabled);
        compare(controller.calls.length, 0);
        compare(selector(f, "exitNodeChooser").displayText, "Select a node");
        controller.exitSelection.choose(snap.exits[0].address, snap.exits[0].id);
        compare(controller.calls.length, 0);
        compare(control(f, "exitNodeEnabled").value, false);
        compare(selector(f, "exitNodeChooser").displayText, "Home gateway");
        verify(control(f, "exitNodeEnabled").enabled);
        mouseClick(control(f, "exitNodeEnabled"));
        compare(controller.calls, [["exit-node", "100.64.0.2"]]);
        menu.reset();
        compare(controller.calls.length, 1);
    }
    function test_refresh_retains_keyboard_identity_data() {
        const cases = [];
        for (const account of [false, true])
            for (const change of ["unchanged", "reordered", "removed", "disabled"])
                cases.push({
                    tag: (account ? "account-" : "exit-") + change,
                    account: account,
                    change: change
                });
        return cases;
    }
    function test_refresh_retains_keyboard_identity(data) {
        const f = fixture();
        f.menu.advanced = data.account;
        wait(50);
        mouseClick(control(f, data.account ? "accountChooser" : "exitNodeChooser"));
        wait(0);
        if (data.account)
            keyClick(Qt.Key_Down);
        else
            keyClick(Qt.Key_Home);
        const snap = Tailscale.snapshot();
        const target = data.account ? snap.accounts[1] : snap.exits[0];
        const expected = data.account ? ["switch", target.id] : ["exit-node", target.address];
        target.label = "Renamed during refresh";
        if (data.change === "reordered") {
            snap.accounts.reverse();
            snap.exits.reverse();
        } else if (data.change === "removed") {
            if (data.account)
                snap.accounts.splice(1, 1);
            else
                snap.exits.splice(0, 1);
        } else if (data.change === "disabled") {
            if (data.account)
                target.selected = true;
            else
                target.online = false;
        }
        f.controller.snapshot = snap;
        wait(0);
        compare(f.controller.calls.length, 0);
        keyPress(Qt.Key_Return);
        compare(f.controller.calls, ["removed", "disabled"].includes(data.change) ? [] : [expected]);
        keyRelease(Qt.Key_Return);
    }
    function test_pointer_press_clears_dropdown_keyboard_highlight_data() {
        return [
            {
                tag: "disabled-row",
                scrollbar: false
            },
            {
                tag: "scrollbar",
                scrollbar: true
            }
        ];
    }
    function test_pointer_press_clears_dropdown_keyboard_highlight(data) {
        const f = fixture();
        const snap = Tailscale.snapshot();
        for (let i = 3; i < 12; ++i)
            snap.exits.push({
                id: "node" + i,
                address: "100.64.0." + (i + 10),
                label: "Gateway " + i,
                online: true
            });
        f.controller.snapshot = snap;
        verify(waitForRendering(f.menu));
        mouseClick(control(f, "exitNodeChooser"));
        wait(50);
        const list = row(f, "exitNodeChooserList");
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        verify(list.keyboardMode);
        const pressedRow = row(f, "exitNode-node2");
        if (data.scrollbar)
            mousePress(row(f, "exitNodeChooserScrollBar"));
        else
            mousePress(pressedRow);
        verify(!list.keyboardMode);
        if (data.scrollbar)
            mouseRelease(row(f, "exitNodeChooserScrollBar"));
        else
            mouseRelease(pressedRow);
        compare(f.controller.calls.length, 0);
        keyClick(Qt.Key_Down);
        verify(list.keyboardMode);
    }
    function test_selector_activation_uses_shared_press_or_space_release_data() {
        return [
            {
                tag: "Return",
                key: Qt.Key_Return
            },
            {
                tag: "Enter",
                key: Qt.Key_Enter
            },
            {
                tag: "Space",
                key: Qt.Key_Space
            }
        ];
    }
    function test_selector_activation_uses_shared_press_or_space_release(data) {
        const f = fixture();
        mouseClick(control(f, "exitNodeChooser"));
        wait(0);
        const list = row(f, "exitNodeChooserList");
        verify(!list.keyboardMode);
        keyClick(Qt.Key_Home);
        const repeated = {
            key: data.key,
            accepted: false,
            isAutoRepeat: true
        };
        selector(f, "exitNodeChooser").handleKeyPress(repeated);
        verify(repeated.accepted);
        compare(f.controller.calls.length, 0);
        keyPress(data.key);
        compare(f.controller.calls, data.key === Qt.Key_Space ? [] : [["exit-node", "100.64.0.2"]]);
        compare(f.menu.choosingExit, data.key === Qt.Key_Space);
        keyRelease(data.key);
        compare(f.controller.calls, [["exit-node", "100.64.0.2"]]);
        verify(!f.menu.choosingExit);
        compare(f.controller.calls.length, 1);
    }
    function test_removed_identity_requires_navigation_even_when_restored() {
        const f = fixture();
        f.menu.choosingExit = true;
        wait(0);
        keyClick(Qt.Key_Home);
        const snap = Tailscale.snapshot();
        snap.exits.splice(0, 1);
        f.controller.snapshot = snap;
        wait(0);
        f.controller.snapshot = Tailscale.snapshot();
        wait(0);
        keyClick(Qt.Key_Return);
        compare(f.controller.calls.length, 0);
        keyClick(Qt.Key_Down);
        keyPress(Qt.Key_Return);
        compare(f.controller.calls, [["exit-node", "100.64.0.2"]]);
        keyRelease(Qt.Key_Return);
    }
    function test_node_identity_and_latest_permissions() {
        const f = fixture();
        f.menu.choosingExit = true;
        wait(0);
        keyClick(Qt.Key_Home);
        const snap = Tailscale.snapshot();
        snap.exits.reverse();
        f.controller.snapshot = snap;
        wait(0);
        const list = row(f, "exitNodeChooserList");
        const choice = selector(f, "exitNodeChooser");
        const identity = choice.highlightedIdentity;
        f.controller.actionBusy = true;
        wait(0);
        choice.choose(choice.model.findIndex(row => row.identity === identity));
        compare(f.controller.calls.length, 1);
        f.controller.actionBusy = false;
        f.menu.choosingExit = true;
        wait(0);
        keyPress(Qt.Key_Return);
        compare(f.controller.calls, [["exit-node", "100.64.0.2"], ["exit-node", "100.64.0.2"]]);
        keyRelease(Qt.Key_Return);
    }
    function row(f, name) {
        const account = name.startsWith("accountChooser") || name.startsWith("tailscaleAccount-");
        const choice = selector(f, account ? "accountChooser" : "exitNodeChooser");
        if (name.endsWith("List"))
            return choice.choiceList;
        if (name.endsWith("ScrollBar"))
            return choice.choiceList.Controls.ScrollBar.vertical;
        const id = name.slice((account ? "tailscaleAccount-" : "exitNode-").length);
        const index = choice.model.findIndex(row => (account ? row.value : row.id) === id);
        return index < 0 ? null : choice.choiceList.itemAtIndex(index);
    }
    function test_exit_keyboard_identity_includes_address_and_restoration_does_not_rearm() {
        const f = fixture();
        mouseClick(control(f, "exitNodeChooser"));
        keyClick(Qt.Key_Home);
        const choice = selector(f, "exitNodeChooser");
        const snapshot = Tailscale.snapshot();
        snapshot.exits[0].address = "100.64.0.99";
        f.controller.snapshot = snapshot;
        wait(0);
        compare(choice.highlightedIdentity, null);
        keyClick(Qt.Key_Return);
        compare(f.controller.calls.length, 0);
        f.controller.snapshot = Tailscale.snapshot();
        wait(0);
        compare(choice.highlightedIdentity, null);
        keyClick(Qt.Key_Return);
        compare(f.controller.calls.length, 0);
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_Return);
        compare(f.controller.calls, [["exit-node", "100.64.0.2"]]);
    }
    function test_readback_failure_unknown_and_busy() {
        const f = fixture();
        f.menu.advanced = true;
        wait(50);
        const dns = control(f, "acceptDns");
        mouseClick(dns);
        compare(f.controller.calls, [["accept-dns", false]]);
        compare(dns.value, false);
        f.controller.actionBusy = true;
        mouseClick(dns);
        compare(f.controller.calls.length, 2);
        compare(control(f, "copyTailscaleIP"), null);
        compare(copySpy.count, 0);
        verify(control(f, "tailscaleAdvanced").enabled);
        verify(control(f, "exitNodeChooser").enabled);
        f.controller.actionBusy = false;
        f.controller.actionError = "Change not confirmed";
        compare(dns.value, true);
        compare(control(f, "vpnError").text, "Change not confirmed");
        const snap = Tailscale.snapshot();
        snap.acceptDns = false;
        f.controller.snapshot = snap;
        compare(dns.value, false);
        f.controller.available = false;
        compare(dns.value, null);
        verify(!dns.enabled);
        verify(!f.menu.vpnState.connected);
        verify(!control(f, "allowLan").visible);
    }
    function test_selector_keyboard_once_and_identity() {
        const f = fixture();
        const trigger = control(f, "exitNodeChooser");
        trigger.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        tryCompare(f.menu, "choosingExit", true);
        wait(0);
        const list = row(f, "exitNodeChooserList");
        verify(list !== null);
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_Return);
        compare(f.controller.calls, [["exit-node", "100.64.0.2"]]);
        compare(f.controller.snapshot.exitNode, "100.64.0.2");
        f.menu.choosingExit = true;
        wait(0);
        verify(row(f, "exitNode-node1").selectionMarked);
        compare(row(f, "exitNodeNone"), null);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        compare(f.controller.calls.length, 1);
        verify(f.menu.choosingExit);
        f.menu.closeDropdown();
        f.menu.advanced = true;
        f.menu.choosingAccount = true;
        wait(0);
        const accounts = row(f, "accountChooserList");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        compare(f.controller.calls[1], ["switch", "two"]);
        compare(f.controller.snapshot.profile, "one");
    }
    function test_empty_refresh_no_dispatch_and_label_not_identity() {
        const f = fixture();
        let snap = Tailscale.snapshot();
        snap.exitNode = snap.exits[0].label;
        snap.exits[0].id = "replacement";
        snap.accounts = [];
        f.controller.snapshot = snap;
        verify(!f.menu.selectedExit(snap.exits[0]));
        f.menu.advanced = true;
        verify(!control(f, "accountChooser").enabled);
        f.menu.choosingExit = true;
        wait(0);
        compare(f.controller.calls.length, 0);
        f.controller.snapshot = Tailscale.snapshot();
        wait(0);
        compare(f.controller.calls.length, 0);
        f.menu.reset();
        compare(f.controller.calls.length, 0);
    }
    function test_host_bounds_escape_outside_and_close_hook() {
        const f = fixture();
        f.menu.popupHost = testCase;
        const height = f.menu.height;
        f.menu.choosingExit = true;
        wait(0);
        const surface = f.menu.dropdownSurface;
        verify(surface !== null);
        const p = surface.mapToItem(testCase, 0, 0);
        verify(p.x >= 0 && p.y >= 0);
        verify(p.x + surface.width <= testCase.width);
        verify(p.y + surface.height <= testCase.height);
        compare(f.menu.height, height);
        keyClick(Qt.Key_Escape);
        tryCompare(f.menu, "choosingExit", false);
        verify(!f.menu.handleEscape());
        f.menu.choosingExit = true;
        wait(0);
        mouseClick(testCase, 420, 5);
        tryCompare(f.menu, "choosingExit", false);
        f.menu.choosingExit = true;
        f.menu.closeDropdown();
        compare(f.menu.dropdownSurface, null);
    }
    function test_command_pointer_clears_focus_and_enter_once() {
        const f = fixture();
        const command = control(f, "tailscaleConnect");
        command.forceActiveFocus(Qt.TabFocusReason);
        verify(command.visualFocus);
        keyClick(Qt.Key_Return);
        compare(f.controller.calls.length, 1);
        mouseClick(command);
        compare(f.controller.calls.length, 2);
        verify(!command.visualFocus);
    }
    function test_frame_scroll_closes_mask_surface() {
        const frame = createTemporaryObject(frameFactory, testCase);
        wait(50);
        frame.menu.choosingExit = true;
        wait(0);
        verify(frame.dropdownSurface !== null);
        findChild(frame, "popupViewport").contentY = 30;
        compare(frame.dropdownSurface, null);
        verify(!frame.menu.choosingExit);
    }
    function test_selector_overflow_keeps_its_cap_and_draws_no_ramp_data() {
        return [
            {
                tag: "exit-node",
                account: false
            },
            {
                tag: "account",
                account: true
            }
        ];
    }
    function test_selector_overflow_keeps_its_cap_and_draws_no_ramp(data) {
        const f = fixture();
        const snapshot = Tailscale.snapshot();
        for (let index = 4; index < 12; ++index) {
            snapshot.exits.push({
                id: "peek-node-" + index,
                address: "100.64.0." + index,
                label: "Peek gateway " + index,
                online: true
            });
            snapshot.accounts.push({
                id: "peek-account-" + index,
                label: "peek" + index + "@example.test",
                tailnet: "peek" + index + ".test",
                selected: false
            });
        }
        f.controller.snapshot = snapshot;
        f.menu.advanced = data.account;
        wait(50);
        const name = data.account ? "accountChooser" : "exitNodeChooser";
        mouseClick(control(f, name));
        verify(data.account ? f.menu.choosingAccount : f.menu.choosingExit, "selector opens on its press");
        const list = row(f, name + "List");
        tryVerify(() => list.contentHeight > list.height);
        compare(list.height, Style.popupChoiceVisibleRows * Style.popupChoiceRowHeight);
        const bar = row(f, name + "ScrollBar");
        compare(list.layer.enabled, false);
        compare(findChild(f.menu.popupHost, "popupEdgeFadeEffect"), null);
        for (const position of [0.5, 1]) {
            list.contentY = (list.contentHeight - list.height) * position;
            verify(bar.shown, "the indicator shows while the list scrolls");
            verify(waitForRendering(list));
            compare(list.layer.enabled, false);
            compare(findChild(f.menu.popupHost, "popupEdgeFadeEffect"), null);
        }
    }
    function test_live_palette_and_switch_resting_surface() {
        const f = fixture();
        const command = control(f, "tailscaleConnect");
        const original = PopupStyle.palette;
        command.forceActiveFocus(Qt.TabFocusReason);
        const before = findChild(command, "switchTrack").color.toString();
        try {
            const palette = JSON.parse(JSON.stringify(original));
            palette.button.normal = "#114466";
            palette.button.hover = "#114466";
            palette.button.focus = "#114466";
            palette.button.pressed = "#114466";
            palette.button.disabled = "#114466";
            palette.accent.color = "#4499BB";
            PopupStyle.palette = palette;
            verify(findChild(command, "switchTrack").color.toString() !== before);
            compare(findChild(command, "switchTrack").color, PopupStyle.activeBackground);
            compare(control(f, "allowLan").background.color.a, 0);
            f.menu.cornerScale = 0;
            compare(findChild(control(f, "allowLan"), "switchTrack").radius, 9);
            compare(findChild(control(f, "allowLan"), "switchThumb").radius, 7);
        } finally {
            PopupStyle.palette = original;
        }
    }
    function test_connection_action_is_compact_and_groups_share_text_edges() {
        const f = fixture();
        mouseMove(testCase, 420, 800);
        f.menu.advanced = true;
        wait(0);
        const action = control(f, "tailscaleConnect");
        const header = control(f, "popupHeader");
        compare(action.width, 44);
        compare(action.height, 44);
        verify(findChild(action, "switchTrack").color.a > 0);
        const actionBounds = action.mapToItem(header, 0, 0, action.width, action.height);
        const title = control(f, "vpnTitle");
        const icon = control(f, "vpnHeaderIcon");
        const artwork = icon.mapToItem(header, 0, 0, icon.implicitWidth, icon.implicitHeight);
        fuzzyCompare(Math.max(artwork.width, artwork.height), Style.popupCompactHeaderIconSize, 0.01);
        verify(actionBounds.x >= title.mapToItem(header, title.width, 0).x);
        compare(header.height, 32);
        compare(actionBounds.y, -6);
        verify(action.mapToItem(testCase, 0, 0).y >= 0);
        verify(control(f, "vpnStatus").contentWidth <= control(f, "vpnStatus").width - control(f, "vpnStatus").leftPadding);
        verify(control(f, "vpnStatus").contentHeight <= control(f, "vpnStatus").height);
        const connection = control(f, "vpnConnectionGroup");
        const divider = control(f, "vpnRoutingDivider");
        const routing = control(f, "vpnRoutingGroup");
        const options = control(f, "vpnOptionsGroup");
        verify(divider.y >= connection.y + connection.height + 12);
        verify(routing.y >= divider.y + divider.height + 12);
        verify(options.y >= routing.y + routing.height + 12);
        const propertyLabel = control(f, "vpnTailnet");
        const leading = propertyLabel.mapToItem(f.menu, propertyLabel.leftPadding, 0).x;
        for (const name of ["exitNodeLabel", "accountLabel"]) {
            const label = control(f, name);
            compare(label.mapToItem(f.menu, 0, 0).x, leading);
        }
        compare(selector(f, "exitNodeChooser").displayText, "Home gateway");
        compare(control(f, "exitNodeChooser").Accessible.name, "Exit node: Home gateway");
        compare(selector(f, "accountChooser").displayText, "demo@example.test");
        compare(control(f, "accountChooser").Accessible.name, "Saved account: demo@example.test");
        compare(f.controller.calls.length, 0);
    }
    function test_address_rows_align_labels_and_selectable_values_data() {
        return [
            {
                tag: "normal",
                width: 328,
                size: 13,
                ips: ["100.64.0.1", "fd7a:115c:a1e0::1"]
            },
            {
                tag: "narrow-long-multiple",
                width: 240,
                size: 13,
                ips: ["100.64.0.1", "100.64.0.123", "fd7a:115c:a1e0:ab12:abcd:1234:5678:9999", "fd7a:115c:a1e0:ab12:abcd:1234:5678:8888"]
            },
            {
                tag: "enlarged-long-multiple",
                width: 304,
                size: 22,
                ips: ["100.64.0.1", "100.64.0.123", "fd7a:115c:a1e0:ab12:abcd:1234:5678:9999", "fd7a:115c:a1e0:ab12:abcd:1234:5678:8888"]
            },
            {
                tag: "missing",
                width: 240,
                size: 13,
                ips: []
            }
        ];
    }
    function test_address_rows_align_labels_and_selectable_values(data) {
        const f = fixture();
        f.menu.detailsExpanded = true;
        f.menu.width = data.width;
        const snap = Tailscale.snapshot();
        snap.tailnet = "_grafana_dev";
        snap.ips = data.ips;
        f.controller.snapshot = snap;
        for (const name of ["vpnIPv4", "vpnIPv6"])
            control(f, name).font.pixelSize = data.size;
        verify(waitForRendering(f.menu));
        const tailnet = control(f, "vpnTailnet");
        const ipv4 = control(f, "vpnIPv4");
        const ipv6 = control(f, "vpnIPv6");
        compare(ipv4.mapToItem(f.menu, 0, 0).x, ipv6.mapToItem(f.menu, 0, 0).x);
        verify(ipv4.mapToItem(f.menu, 0, 0).y >= tailnet.mapToItem(f.menu, 0, tailnet.height).y + 12);
        const row4 = control(f, "vpnIPv4Row");
        const row6 = control(f, "vpnIPv6Row");
        compare(row6.y - row4.y - row4.height, Style.spaceAttached);
        for (const family of ["IPv4", "IPv6"]) {
            const addresses = control(f, "vpn" + family);
            const label = control(f, "vpn" + family + "Label");
            verify(control(f, "vpn" + family + "Row") instanceof PropertyRow);
            verify(!addresses.activeFocusOnTab && !label.activeFocusOnTab);
            const expected = data.ips.filter(ip => ip.includes(":") === (family === "IPv6")).join("\n") || "No address";
            compare(label.text, family);
            compare(label.mapToItem(f.menu, 0, 0).x, 0);
            compare(label.mapToItem(f.menu, 0, 0).y, addresses.mapToItem(f.menu, 0, 0).y);
            verify(addresses.mapToItem(f.menu, 0, 0).x >= label.width + 8);
            compare(addresses.mapToItem(f.menu, addresses.width, 0).x, f.menu.width);
            compare(addresses.text, expected);
            verify(addresses.contentWidth <= addresses.width + 1);
            verify(addresses.contentHeight <= addresses.height + 1);
            verify(addresses.readOnly && addresses.selectByMouse);
            addresses.forceActiveFocus(Qt.MouseFocusReason);
            addresses.selectAll();
            compare(addresses.selectedText, expected);
            addresses.deselect();
            keyClick(Qt.Key_A, Qt.ControlModifier);
            compare(addresses.selectedText, expected);
            addresses.deselect();
        }
        if (data.ips.length > 2)
            verify(ipv6.height > ipv4.height);
        compare(f.controller.calls.length, 0);
    }
    function test_address_pointer_selection_and_unknown_placeholders_do_not_dispatch() {
        const f = fixture();
        f.menu.detailsExpanded = true;
        const address = control(f, "vpnIPv4");
        verify(waitForRendering(f.menu));
        const start = address.positionToRectangle(0);
        mouseDrag(address, start.x, start.y + start.height / 2, 70, 0);
        verify(address.selectedText.length > 0);
        f.controller.available = false;
        compare(control(f, "vpnIPv4").text, "Unknown");
        compare(control(f, "vpnIPv6").text, "Unknown");
        compare(control(f, "vpnTailnet").text, "Unavailable");
        verify(!control(f, "vpnRoutingGroup").visible);
        compare(f.controller.calls.length, 0);
    }
    function test_connection_details_expand_explicitly_collapse_without_gap_and_reset() {
        const f = fixture();
        const trigger = control(f, "tailscaleDetails");
        const section = control(f, "vpnDetailsSection");
        const group = control(f, "vpnDetailsGroup");
        const collapsedHeight = f.menu.height;
        verify(!f.menu.detailsExpanded);
        verify(!control(f, "vpnTailnet").visible);
        verify(!control(f, "vpnIPv4").visible);
        compare(section.height, 0);
        compare(group.height, trigger.height);
        verify(control(f, "vpnRoutingGroup").y < group.y);
        verify(group.y < control(f, "vpnOptionsGroup").y);
        f.controller.snapshot = Tailscale.snapshot();
        verify(!f.menu.detailsExpanded);
        f.controller.actionBusy = true;
        verify(trigger.enabled);
        mouseClick(trigger);
        verify(waitForRendering(f.menu));
        verify(f.menu.detailsExpanded);
        verify(trigger.expanded);
        verify(!f.menu.advanced);
        verify(control(f, "vpnTailnet").visible);
        verify(control(f, "vpnIPv4").visible && control(f, "vpnIPv6").visible);
        verify(section.y >= trigger.y + trigger.height + 12, "section=" + section.y + " trigger=" + trigger.y + " height=" + trigger.height);
        verify(f.menu.height > collapsedHeight);
        mouseClick(trigger);
        verify(waitForRendering(f.menu));
        compare(f.menu.height, collapsedHeight);
        compare(group.height, trigger.height);
        compare(section.height, 0);
        verify(!control(f, "vpnIPv4").visible);
        f.menu.detailsExpanded = true;
        f.menu.advanced = true;
        f.menu.reset();
        verify(waitForRendering(f.menu));
        verify(!f.menu.detailsExpanded && !f.menu.advanced);
        compare(f.menu.height, collapsedHeight);
        compare(f.controller.calls.length, 0);
    }
    function test_framed_details_content_alignment_and_target_clearance_data() {
        const cases = [];
        for (const width of [360, 272])
            for (const expanded of [false, true])
                for (const feedback of ["rest", "hover", "focus"])
                    cases.push({
                        tag: width + "-" + expanded + "-" + feedback,
                        width: width,
                        expanded: expanded,
                        feedback: feedback
                    });
        return cases;
    }
    function test_framed_details_content_alignment_and_target_clearance(data) {
        const frame = createTemporaryObject(alignmentFrameFactory, testCase, {
            x: 16,
            y: 16,
            width: data.width
        });
        tryVerify(() => frame.menu !== null);
        frame.menu.detailsExpanded = data.expanded;
        const trigger = findChild(frame.menu, "tailscaleDetails");
        mouseMove(testCase, 420, 800);
        testCase.forceActiveFocus();
        verify(waitForRendering(frame));
        const resting = grabImage(frame);
        if (data.feedback === "hover")
            mouseMove(frame, trigger.mapToItem(frame, 1, trigger.height / 2).x, trigger.mapToItem(frame, 1, trigger.height / 2).y);
        else if (data.feedback === "focus")
            trigger.forceActiveFocus(Qt.TabFocusReason);
        else
            mouseMove(testCase, 420, 800);
        wait(40);
        const leading = frame.menu.mapToItem(frame, frame.menu.frameFeedbackGutter, 0).x;
        compare(leading, 16);
        compare(trigger.leftPadding, 0);
        compare(trigger.rightPadding, 0);
        compare(trigger.label.mapToItem(frame, 0, 0).x, leading);
        const tailnet = findChild(frame.menu, "vpnTailnet");
        compare(tailnet.mapToItem(frame, tailnet.leftPadding, 0).x, leading);
        compare(findChild(frame.menu, "exitNodeLabel").mapToItem(frame, 0, 0).x, leading);
        const target = trigger.mapToItem(frame, 0, 0, trigger.width, trigger.height);
        verify(target.x >= 2 && target.x + target.width <= frame.width - 2);
        verify(target.y >= 2 && target.y + target.height <= frame.height - 2);
        verify(trigger.height >= 32);
        const paint = trigger.background.mapToItem(frame, 0, 0, trigger.background.width, trigger.background.height);
        compare(paint.x, leading - Style.popupQuietPaintInsetX);
        verify(paint.x >= 2 && paint.x + paint.width <= frame.width - 2);
        verify(paint.y >= 2 && paint.y + paint.height <= frame.height - 2);
        verify(trigger.label.contentHeight <= trigger.label.height + 1);
        if (data.feedback === "hover")
            tryCompare(trigger, "hovered", true);
        if (data.feedback === "focus")
            verify(trigger.visualFocus);
        const image = grabImage(frame);
        if (data.feedback === "hover") {
            const y = Math.round(paint.y + paint.height / 2);
            let first = frame.width;
            let last = -1;
            for (let x = 0; x < frame.width; ++x) {
                if (Math.abs(image.red(x, y) - resting.red(x, y)) > 2) {
                    first = Math.min(first, x);
                    last = Math.max(last, x);
                }
            }
            verify(first <= Math.ceil(paint.x) + 1, "Hover left edge painted inside frame margin: " + first);
            verify(last >= Math.floor(paint.x + paint.width) - 2, "Hover right edge painted: " + last);
            verify(first >= 2 && last <= frame.width - 3);
            verify(leading - first >= Style.popupQuietPaintInsetX, "Shared disclosure's inset surrounds aligned label");
            const expanded = frame.menu.detailsExpanded;
            mouseClick(frame, target.x + 1, target.y + target.height / 2);
            compare(frame.menu.detailsExpanded, !expanded, "Shared disclosure target accepts pointer");
            frame.menu.detailsExpanded = expanded;
        }
        const labelBounds = trigger.label.mapToItem(frame, 0, 0, trigger.label.width, trigger.label.height);
        let inkLeft = image.width;
        for (let y = Math.ceil(labelBounds.y); y < Math.floor(labelBounds.y + labelBounds.height); ++y)
            for (let x = Math.floor(labelBounds.x); x < Math.ceil(labelBounds.x + labelBounds.width); ++x) {
                if (Math.max(image.red(x, y), image.green(x, y), image.blue(x, y)) > 140)
                    inkLeft = Math.min(inkLeft, x);
            }
        verify(inkLeft >= leading && inkLeft <= leading + 2, "label ink left=" + inkLeft + " body=" + leading);
        const more = findChild(frame.menu, "tailscaleAdvanced");
        compare(more.label.mapToItem(frame, 0, 0).x, leading);
        compare(more.leftPadding, 0);
        compare(frame.menu.controller.calls.length, 0);
    }
    function test_disclosures_share_quiet_rest_and_padded_feedback() {
        const frame = createTemporaryObject(alignmentFrameFactory, testCase);
        tryVerify(() => frame.menu !== null);
        const menu = frame.menu;
        const details = findChild(menu, "tailscaleDetails");
        const more = findChild(menu, "tailscaleAdvanced");
        const leading = frame.contentPadding;
        for (const button of [details, more]) {
            mouseMove(testCase, 420, 800);
            testCase.forceActiveFocus();
            verify(waitForRendering(frame));
            verify(button.flat);
            compare(button.background.color.a, 0);
            compare(button.background.border.width, 0);
            compare(button.height, details.height);
            compare(button.font.pixelSize, details.font.pixelSize);
            compare(button.label.mapToItem(frame, 0, 0).x, leading);
            const paint = button.background.mapToItem(frame, 0, 0, button.background.width, button.background.height);
            compare(paint.x, details.background.mapToItem(frame, 0, 0).x);
            compare(leading - paint.x, Style.popupQuietPaintInsetX);
            verify(paint.x >= 2 && paint.x + paint.width <= frame.width - 2);
            mouseMove(button, button.width / 2, button.height / 2);
            tryCompare(button, "hovered", true);
            tryCompare(button.background, "color", PopupStyle.hoverFill);
            compare(button.background.radius, details.background.radius);
            mouseMove(testCase, 420, 800);
            button.forceActiveFocus(Qt.TabFocusReason);
            verify(button.visualFocus);
            compare(button.background.border.width, Math.max(1, button.borderWidth));
            compare(button.background.border.color, PopupStyle.foreground);
            verify(!menu.detailsExpanded && !menu.advanced);
            compare(menu.controller.calls.length, 0);
        }
    }
    function test_framed_visible_edges_ignore_disclosure_paint_data() {
        const cases = [];
        for (const width of [360, 272])
            for (const connected of [true, false])
                cases.push({
                    tag: width + "-" + connected,
                    width: width,
                    connected: connected
                });
        return cases;
    }
    function test_framed_visible_edges_ignore_disclosure_paint(data) {
        const frame = createTemporaryObject(alignmentFrameFactory, testCase, {
            width: data.width
        });
        tryVerify(() => frame.menu !== null);
        const menu = frame.menu;
        const snap = Tailscale.snapshot();
        snap.tailscale = data.connected ? "connected" : "disconnected";
        menu.controller.snapshot = snap;
        verify(waitForRendering(frame));
        const divider = findChild(menu, "vpnRoutingDivider");
        const leading = frame.contentPadding;
        compare(divider.mapToItem(frame, 0, 0).x, leading);
        compare(frame.width - divider.mapToItem(frame, divider.width, 0).x, leading);
        const icon = findChild(menu, "vpnHeaderIcon");
        fuzzyCompare(icon.mapToItem(frame, icon.headerOpticalBounds.x, 0).x, leading, 0.01);
        for (const name of ["tailscaleDetails", "tailscaleAdvanced"]) {
            const button = findChild(menu, name);
            compare(button.label.mapToItem(frame, 0, 0).x, leading);
            const paint = button.background.mapToItem(frame, 0, 0, button.background.width, button.background.height);
            verify(paint.x >= 2 && paint.x + paint.width <= frame.width - 2);
            compare(leading - paint.x, Style.popupQuietPaintInsetX, name + " retains shared paint around aligned text");
        }
        const more = findChild(menu, "tailscaleAdvanced");
        const target = more.mapToItem(frame, 0, 0, more.width, more.height);
        verify(target.x >= 2 && target.x + target.width <= frame.width - 2);
        mouseClick(frame, target.x + 1, target.y + target.height / 2);
        verify(menu.advanced, "The target inside the frame margin remains clickable");
        verify(waitForRendering(frame));
        const client = findChild(menu, "tailscaleConnect");
        const center = client.mapToItem(frame, client.width / 2, 0).x;
        for (const name of ["exitNodeEnabled", "allowLan", "acceptDns", "acceptRoutes"]) {
            const control = findChild(menu, name);
            if (control.visible)
                compare(control.mapToItem(frame, control.width / 2, 0).x, center);
        }
        for (const name of ["accountLabel", "exitNodeLabel"]) {
            const label = findChild(menu, name);
            if (label.visible)
                compare(label.mapToItem(frame, 0, 0).x, leading);
        }
        compare(menu.controller.calls.length, 0);
    }
    function test_details_collapse_restores_focus_modality_data() {
        return [
            {
                tag: "pointer",
                reason: Qt.MouseFocusReason,
                keyboard: false
            },
            {
                tag: "keyboard",
                reason: Qt.TabFocusReason,
                keyboard: true
            }
        ];
    }
    function test_flat_details_hover_and_extended_target_stay_clipped_when_scrolled() {
        const frame = createTemporaryObject(alignmentFrameFactory, testCase, {
            x: 16,
            y: 16,
            width: 272,
            height: 180
        });
        const menu = frame.menu;
        menu.detailsExpanded = true;
        const trigger = findChild(menu, "tailscaleDetails");
        trigger.forceActiveFocus(Qt.OtherFocusReason);
        const viewport = findChild(frame, "popupViewport");
        // Account's direct field increases the rest body. Scroll the actual
        // disclosure into the viewport before testing its shared hit target.
        viewport.contentY = trigger.mapToItem(viewport.contentItem, 0, 0).y - Style.spaceRelated;
        tryVerify(() => trigger.mapToItem(frame, 0, trigger.height).y <= frame.height - frame.contentPadding);
        mouseMove(testCase, 420, 800);
        verify(waitForRendering(frame));
        const rest = grabImage(frame);
        const point = trigger.mapToItem(frame, 1, trigger.height / 2);
        mouseMove(frame, point.x, point.y);
        tryCompare(trigger, "hovered", true);
        verify(waitForRendering(frame));
        const hover = grabImage(frame);
        const paint = trigger.background.mapToItem(frame, 0, 0, trigger.background.width, trigger.background.height);
        const y = Math.round(point.y);
        verify(Math.abs(hover.red(Math.ceil(paint.x) + 2, y) - rest.red(Math.ceil(paint.x) + 2, y)) > 2);
        for (let row = 0; row < frame.height; ++row) {
            if (row >= viewport.y && row < viewport.y + viewport.height)
                continue;
            for (let x = 0; x < Math.floor(paint.x + paint.width); ++x)
                compare(hover.pixel(x, row), rest.pixel(x, row), "Scrolled feedback escaped vertical viewport");
        }
        mouseClick(frame, point.x, point.y);
        verify(!menu.detailsExpanded);
        compare(menu.controller.calls.length, 0);
    }
    function test_details_collapse_restores_focus_modality(data) {
        const f = fixture();
        f.menu.detailsExpanded = true;
        verify(waitForRendering(f.menu));
        const address = control(f, "vpnIPv4");
        address.forceActiveFocus(data.reason);
        wait(0);
        verify(address.activeFocus);
        compare(address.focusReason, data.reason);
        f.menu.detailsExpanded = false;
        const trigger = control(f, "tailscaleDetails");
        verify(trigger.activeFocus);
        compare(trigger.visualFocus, data.keyboard, "restore=" + control(f, "vpnDetailsSection").restoreReason + " address=" + address.focusReason + " trigger=" + trigger.focusReason);
        compare(f.controller.calls.length, 0);
    }
    function test_details_disclosure_stays_independent_for_unknown_and_confirmed_off_data() {
        return [
            {
                tag: "unknown",
                unknown: true
            },
            {
                tag: "off",
                unknown: false
            }
        ];
    }
    function test_details_disclosure_stays_independent_for_unknown_and_confirmed_off(data) {
        const f = fixture();
        const snap = Tailscale.snapshot();
        snap.tailscale = "disconnected";
        snap.exitNode = "";
        f.controller.snapshot = snap;
        f.controller.available = !data.unknown;
        compare(control(f, "vpnRoutingGroup").visible, false);
        compare(control(f, "tailscaleConnect").value, data.unknown ? null : false);
        mouseClick(control(f, "tailscaleDetails"));
        verify(f.menu.detailsExpanded);
        verify(control(f, "vpnIPv4").visible);
        compare(control(f, "vpnIPv4").text, data.unknown ? "Unknown" : "100.64.0.1");
        compare(control(f, "vpnStatus").text, data.unknown ? "Unknown" : "Disconnected");
        verify(!f.menu.advanced);
        compare(f.controller.calls.length, 0);
    }

    function test_routing_arrives_only_on_confirmation_and_disconnect_blocks() {
        const f = fixture();
        f.controller.snapshot = Tailscale.snapshot("disconnected");
        verify(!control(f, "vpnRoutingGroup").visible);
        mouseClick(control(f, "tailscaleConnect"));
        compare(control(f, "tailscaleConnect").value, true);
        compare(control(f, "vpnStatus").text, "Connecting…");
        verify(!control(f, "vpnRoutingGroup").visible);
        f.controller.snapshot = Tailscale.snapshot();
        verify(control(f, "vpnRoutingGroup").visible);
        mouseClick(control(f, "tailscaleConnect"));
        f.controller.disconnecting = true;
        compare(control(f, "vpnStatus").text, "Disconnecting…");
        verify(control(f, "vpnRoutingGroup").visible);
        verify(!control(f, "exitNodeEnabled").enabled);
        verify(selector(f, "exitNodeChooser").blocked);
        verify(control(f, "exitNodeChooser").activeFocusOnTab);
        compare(control(f, "exitNodeChooser").Accessible.description, "Disconnecting…");
        compare(control(f, "exitNodeEnabled").Accessible.description, "Disconnecting…");
        f.controller.snapshot = Tailscale.snapshot("disconnected");
        verify(!control(f, "vpnRoutingGroup").visible);
    }
    function test_disconnect_status_dims_selector_on_its_press_without_losing_tab_stop() {
        const f = fixture();
        const choice = selector(f, "exitNodeChooser");
        mouseClick(control(f, "tailscaleConnect"));
        f.controller.disconnecting = true;
        compare(control(f, "vpnStatus").text, "Disconnecting…");
        verify(choice.blocked && choice.field.enabled && choice.field.activeFocusOnTab);
        compare(choice.field.Accessible.description, "Disconnecting…");
        compare(choice.valueLabel.color, PopupStyle.disabledText);
        mouseClick(choice.field);
        verify(!f.menu.choosingExit);
        compare(f.controller.calls, [["enabled", false]]);
    }
    function test_header_wrap_accounts_for_status_dot_padding() {
        const f = fixture();
        const header = control(f, "popupHeader");
        const title = createTemporaryObject(textMetricsFactory, testCase, {font: header.titleLabel.font, text: header.title});
        const status = createTemporaryObject(textMetricsFactory, testCase, {font: header.subtitleLabel.font, text: header.status});
        f.menu.width = header.textOffset + header.trailingSpace + Math.ceil(title.advanceWidth) + header.subtitleSpacing + Math.ceil(status.advanceWidth) + header.subtitleLabel.leftPadding - 1;
        verify(waitForRendering(f.menu));
        verify(!header.statusInline, "The dot belongs to the status width, not a second line beside the title");
        compare(header.subtitleLabel.x, 0);
        compare(header.subtitleLabel.y, header.titleLabel.height + header.subtitleSpacing);
        verify(header.subtitleLabel.contentWidth <= header.subtitleLabel.width - header.subtitleLabel.leftPadding);
        compare(f.controller.calls.length, 0);
    }
    function test_only_unknown_switch_has_question_mark() {
        const f = fixture();
        for (const state of ["needs-login", "needs-approval", "other-user", "not-ready"]) {
            const snapshot = Tailscale.snapshot(state);
            snapshot.canToggle = false;
            f.controller.snapshot = snapshot;
            compare(control(f, "tailscaleConnect").value, state === "not-ready" ? null : false);
            verify(!control(f, "tailscaleConnect").enabled);
            verify(!control(f, "vpnRoutingGroup").visible);
        }
        f.controller.snapshot = Tailscale.snapshot();
        f.controller.available = false;
        f.controller.statusCode = "service-unavailable";
        compare(control(f, "vpnStatus").text, "Not running");
        compare(control(f, "tailscaleConnect").value, false);
        verify(!control(f, "tailscaleConnect").enabled);
        verify(!control(f, "vpnRoutingGroup").visible);
    }
    function test_account_mark_waits_for_own_dispatch_keeps_confirmed_text() {
        const f = fixture();
        f.menu.advanced = true;
        f.controller.actionBusy = true;
        f.controller.inFlight = {action: "accept-dns"};
        f.controller.request("switch", "two");
        const account = selector(f, "accountChooser");
        const mark = account.waitingMark;
        verify(account.pending); verify(!account.inFlight);
        verify(account.model.every(row => row.enabled), "queued account can be changed or cancelled to confirmed account");
        wait(250); verify(!mark.visible); compare(account.displayText, "demo@example.test");
        f.controller.inFlight = {action: "switch"};
        tryCompare(mark, "visible", true); compare(account.displayText, "demo@example.test");
        verify(!selector(f, "exitNodeChooser").waitingMark.visible);
    }
    function test_unavailable_states_have_one_exact_explanation_and_known_refused_switch_data() {
        return [{tag: "signed-out", state: "needs-login", status: "Signed out", copy: "Sign in with the Tailscale app to connect."},
                {tag: "not-running", state: "connected", status: "Not running", copy: "Start the tailscaled service to connect."},
                {tag: "needs-approval", state: "needs-approval", status: "Needs approval", copy: "Approve this device in the Tailscale admin console."},
                {tag: "other-user", state: "other-user", status: "In use by another user", copy: "Another user on this computer is signed in to Tailscale."}];
    }
    function test_unavailable_states_have_one_exact_explanation_and_known_refused_switch(data) {
        const f = fixture();
        const snap = Tailscale.snapshot(data.state);
        snap.canToggle = false;
        f.controller.snapshot = snap;
        if (data.tag === "not-running") {
            f.controller.available = false;
            f.controller.statusCode = "service-unavailable";
        }
        compare(control(f, "vpnStatus").text, data.status);
        const explanation = control(f, "vpnSetup");
        verify(explanation.visible);
        compare(explanation.text, data.copy);
        compare(countNamed(f.menu, "vpnSetup"), 1);
        const client = control(f, "tailscaleConnect");
        verify(client.known && !client.enabled);
        compare(client.value, false);
        verify(!findChild(client, "switchUnknown").visible);
        compare(findChild(client, "switchTrack").opacity, 0.5);
        mouseClick(client);
        client.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Space);
        compare(f.controller.calls.length, 0);
    }
    function test_account_is_direct_for_all_current_states_and_not_in_preferences_data() {
        return ["Connected", "Disconnected", "Connecting…", "Disconnecting…", "Signed out", "Needs approval", "In use by another user", "Not running", "Unknown"].map(tag => ({tag: tag}));
    }
    function setStatus(f, status) {
        const states = {"Connected": "connected", "Disconnected": "disconnected", "Signed out": "needs-login", "Needs approval": "needs-approval", "In use by another user": "other-user", "Unknown": "not-ready"};
        f.controller.snapshot = Tailscale.snapshot(states[status] || "connected");
        if (["Signed out", "Needs approval", "In use by another user", "Unknown"].includes(status)) {
            const snap = JSON.parse(JSON.stringify(f.controller.snapshot));
            snap.canToggle = false;
            f.controller.snapshot = snap;
        }
        if (status === "Connecting…") {
            f.controller.snapshot = Tailscale.snapshot("disconnected");
            f.controller.request("enabled", true);
        } else if (status === "Disconnecting…") {
            f.controller.request("enabled", false);
            f.controller.disconnecting = true;
        } else if (status === "Not running") {
            f.controller.available = false;
            f.controller.statusCode = "service-unavailable";
        }
    }
    function test_account_is_direct_for_all_current_states_and_not_in_preferences(data) {
        const f = fixture();
        setStatus(f, data.tag);
        compare(control(f, "vpnStatus").text, data.tag);
        const account = selector(f, "accountChooser");
        const present = !["Not running", "Unknown"].includes(data.tag);
        compare(account.visible, present);
        verify(!f.menu.advanced);
        let ancestor = account.parent;
        const options = control(f, "vpnOptionsGroup");
        while (ancestor) {
            verify(ancestor !== options, "Account must remain outside Preferences");
            ancestor = ancestor.parent;
        }
        f.menu.advanced = true;
        compare(account.visible, present);
        if (present) {
            f.menu.advanced = false;
            mouseClick(account.field);
            verify(f.menu.choosingAccount, "Account opens without Preferences");
            keyClick(Qt.Key_Escape);
        }
        if (!["Signed out", "Needs approval", "In use by another user", "Not running"].includes(data.tag)) {
            compare(control(f, "vpnSetup").text, "");
            verify(!control(f, "vpnSetup").visible);
        }
    }
    function test_disclosures_are_shared_and_preferences_has_literal_name() {
        const f = fixture();
        const details = control(f, "tailscaleDetails");
        const preferences = control(f, "tailscaleAdvanced");
        verify(details instanceof PopupDisclosure);
        verify(preferences instanceof PopupDisclosure);
        compare(details.text, "Connection details");
        compare(details.Accessible.name, "Connection details");
        compare(preferences.text, "Preferences");
        compare(preferences.Accessible.name, "Preferences");
        compare(details.chevronKind, "down");
        mouseClick(details);
        compare(details.chevronKind, "up");
        mouseClick(preferences);
        compare(preferences.chevronKind, "up");
        compare(f.controller.calls.length, 0);
    }
    function test_status_dot_accents_only_connected_data() {
        return test_account_is_direct_for_all_current_states_and_not_in_preferences_data();
    }
    function test_status_dot_accents_only_connected(data) {
        const f = fixture();
        setStatus(f, data.tag);
        const original = PopupStyle.palette;
        try {
            for (const enabled of [true, false]) {
                const palette = JSON.parse(JSON.stringify(original));
                palette.accent.enabled = enabled;
                PopupStyle.palette = palette;
                compare(control(f, "vpnStatusDot").color, enabled && data.tag === "Connected" ? Qt.color(PopupStyle.palette.accent.color) : PopupStyle.secondary);
                compare(control(f, "vpnStatus").color, PopupStyle.secondary);
            }
        } finally {
            PopupStyle.palette = original;
        }
    }
    function test_wrapped_bounds_and_corners_data() {
        return [
            {
                tag: "304",
                width: 304
            },
            {
                tag: "328",
                width: 328
            }
        ];
    }
    function test_wrapped_bounds_and_corners(data) {
        const f = fixture();
        f.menu.width = data.width;
        f.menu.font.pixelSize = 22;
        f.menu.advanced = true;
        const snap = Tailscale.snapshot();
        snap.tailnet = "a-very-long-tailnet-name-with-unbroken-labels.example.test";
        snap.ips = ["100.64.0.1", "fd7a:115c:a1e0:ab12:abcd:1234:5678:9999"];
        snap.exits[0].label = "An unusually long exit node name that must wrap within its selector";
        snap.accounts[0].label = "a-very-long-saved-account-name@example.test";
        f.controller.snapshot = snap;
        wait(0);
        for (const name of ["accountChooser", "tailscaleAdvanced"]) {
            const item = control(f, name);
            item.font.pixelSize = 22;
            wait(0);
            const label = name === "accountChooser" ? selector(f, name).valueLabel : item.label;
            const p = label.mapToItem(item, 0, 0);
            verify(p.x >= item.leftPadding);
            verify(p.x + label.width <= item.width - item.rightPadding + 0.1);
            verify(label.contentHeight <= label.height + 1);
        }
        f.menu.choosingExit = true;
        wait(50);
        const exitRow = row(f, "exitNode-node1");
        compare(exitRow.height, Style.popupChoiceRowHeight);
        compare(exitRow.label.wrapMode, Text.NoWrap);
        compare(exitRow.label.elide, Text.ElideRight);
        verify(exitRow.label.truncated);
        compare(exitRow.text, selector(f, "exitNodeChooser").optionText(0));
        verify(exitRow.label.contentHeight <= exitRow.label.height + 1);
        const labelPosition = exitRow.label.mapToItem(exitRow, 0, 0);
        verify(labelPosition.x >= exitRow.leftPadding);
        verify(labelPosition.x + exitRow.label.width <= exitRow.width - exitRow.rightPadding + 0.1);
        f.menu.closeDropdown();
        compare(control(f, "copyTailscaleIP"), null);
        compare(f.menu.popupRadius, 8);
        f.menu.cornerScale = 0;
        compare(f.menu.popupRadius, 0);
        compare(findChild(control(f, "tailscaleConnect"), "switchTrack").radius, 9);
    }
}
