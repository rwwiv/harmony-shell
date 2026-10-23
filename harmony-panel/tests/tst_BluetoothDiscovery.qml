pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"
import "../components/PanelStyle.js" as Style

TestCase {
    id: suite
    name: "BluetoothDiscovery"
    when: windowShown
    visible: true
    width: 760
    height: 1000
    property var fixture
    property var panel
    property var backend
    property var actions
    Component {
        id: fixtureComponent
        BluetoothPanelFixture {}
    }
    Component {
        id: frameComponent
        PanelPopupFrame {
            width: 360
            height: implicitHeight
            contentComponent: Component {
                BluetoothMenu {
                    controller: suite.backend
                }
            }
        }
    }
    function init() {
        fixture = createTemporaryObject(fixtureComponent, suite);
        panel = fixture.panel;
        backend = fixture.backend;
        actions = panel.actions;
        panel.reset();
        mouseMove(suite, width - 1, height - 1);
    }
    function cleanup() {
        panel.closed();
    }
    function child(name) {
        const item = findChild(panel, name);
        verify(item !== null, name);
        return item;
    }
    function device(path, name, extra = {}) {
        return Object.assign({
            path: path,
            adapter: "/adapter/one",
            name: name,
            named: true,
            address: "12:34:56:78:00:01",
            saved: false,
            connected: false,
            blocked: false
        }, extra);
    }
    function entries(value) {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: value
        });
    }
    function adapter(value) {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            adapters: [Object.assign({}, backend.snapshot.adapters[0], value)]
        });
    }
    function enter(reason = Qt.TabFocusReason) {
        actions.discoveryFocusReason = reason;
        actions.showAvailable = true;
        wait(0);
    }
    function paths() {
        return actions.nearbyRows().map(row => row.entry.path).join(",");
    }
    function test_navigator_keeps_overflow_removes_power_and_enters_one_list_stop() {
        enter();
        const header = child("popupHeader");
        compare(header.title, "Pair device");
        compare(header.navigation, "back");
        compare(header.backControl.Accessible.name, "Back to Bluetooth");
        compare(header.backControl.tooltip.text, "Back");
        verify(child("bluetoothOverflow").visible);
        verify(!findChild(panel, "wirelessPower"));
        const row = child("wirelessCard-/device/nearby");
        tryVerify(() => row.activeFocus && row.visualFocus);
        compare(row.activeFocusOnTab, true);
        compare(child("bluetoothPrimary-/device/nearby").activeFocusOnTab, false);
        compare(child("wirelessSection-Available").text, "Nearby devices");
        compare(child("wirelessSection-Available").font.pixelSize, Style.groupHeadingSize);
        compare(child("bluetoothInventory").Accessible.name, "Nearby devices");
        compare(panel.contentTransitionDirection, "deeper");
        header.backControl.clicked();
        tryVerify(() => actions.overview && child("bluetoothPair").activeFocus);
        compare(panel.contentTransitionDirection, "back");
        compare(child("bluetoothInventory").contentY, 0);
    }
    function test_search_reads_discovering_refuses_refresh_and_has_no_stop_verb() {
        enter();
        const refresh = child("bluetoothRefresh");
        const width = refresh.width;
        compare(refresh.label.text, "Refresh");
        compare(actions.ownSearch, true);
        compare(child("bluetoothSearchPending").elapsed, false);
        adapter({
            scanning: true
        });
        compare(refresh.label.text, "Refresh");
        const count = backend.calls.length;
        refresh.clicked();
        compare(backend.calls.length, count);
        wait(Style.pendingDelay + 20);
        compare(refresh.label.text, "Searching…");
        compare(refresh.width, width);
        verify(!child("wirelessEmptyInventory").visible);
        backend.ack();
        actions.leaveDiscovery();
        enter();
        backend.ack();
        actions.ownSearch = false;
        compare(refresh.label.text, "Searching…");
        verify(backend.calls.every(call => call.action === "scan"));
    }
    function test_empty_and_unknown_focus_never_claim_empty_during_pending_read() {
        entries([]);
        enter();
        tryVerify(() => child("wirelessDiscoveryBack").activeFocus);
        verify(!child("wirelessEmptyInventory").visible);
        backend.ack();
        verify(child("wirelessEmptyInventory").visible);
        compare(child("wirelessEmptyInventory").text, "No devices found");
        entries([device("/new", "Sam’s Pixel 9")]);
        verify(child("wirelessDiscoveryBack").activeFocus);
        child("wirelessCard-/new").forceActiveFocus(Qt.TabFocusReason);
        backend.ready = false;
        tryVerify(() => child("wirelessDiscoveryBack").activeFocus);
        verify(child("bluetoothNearbyUnknown").visible);
        verify(!child("wirelessEmptyInventory").visible);
        backend.ready = true;
        verify(child("wirelessDiscoveryBack").activeFocus);
    }
    function test_search_failures_use_the_heading_slot_once_and_clear_on_refresh_data() {
        return [
            {
                tag: "failed",
                code: "NotReady",
                text: "Could not search"
            },
            {
                tag: "deadline",
                code: "Deadline",
                text: "Search timed out"
            }
        ];
    }
    function test_search_failures_use_the_heading_slot_once_and_clear_on_refresh(data) {
        enter();
        backend.errorCode = data.code;
        backend.errorText = "Backend search outcome";
        backend.ack();
        compare(child("bluetoothSearchStatus").text, data.text);
        compare(child("bluetoothSearchStatus").color, PopupStyle.error);
        verify(!child("wirelessError").visible);
        const count = backend.calls.length;
        child("bluetoothRefresh").clicked();
        compare(backend.calls.length, count + 1);
        compare(child("bluetoothSearchStatus").text, "");
    }
    function test_lexical_order_named_buckets_and_name_resolution() {
        entries([device("/beta", "Beta"), device("/alpha2", "alpha2"), device("/alpha", "alpha"), device("/unnamed", "Unnamed device", {
                named: false,
                address: "4C:87:5D:12:34:56"
            })]);
        enter();
        compare(paths(), "/alpha,/alpha2,/beta,/unnamed");
        const old = child("wirelessCard-/unnamed");
        entries(backend.snapshot.entries.map(item => item.path === "/unnamed" ? Object.assign({}, item, {
                name: "Aardvark",
                named: true
            }) : item));
        compare(paths(), "/unnamed,/alpha,/alpha2,/beta");
        compare(child("wirelessCard-/unnamed"), old);
    }
    function test_collision_tails_and_full_address_fallback() {
        entries([device("/one", "[TV] Samsung Q80 Series", {
                address: "11:22:33:44:7F:AA",
                icon: "video-display"
            }), device("/two", "[TV] Samsung Q80 Series", {
                address: "11:22:33:44:7F:BB",
                icon: "video-display"
            })]);
        enter();
        compare(actions.nearbyStatus(backend.snapshot.entries[0]), "Display · …7F:AA");
        entries(backend.snapshot.entries.map(item => item.path === "/two" ? Object.assign({}, item, {
                address: "22:22:33:44:7F:AA"
            }) : item));
        compare(actions.nearbyStatus(backend.snapshot.entries[0]), "Display · 11:22:33:44:7F:AA");
    }
    function test_pointer_freeze_defers_arrival_departure_and_name_resolution() {
        entries([device("/sam", "Sam’s Pixel 9"), device("/keys", "MX Keys Mini")]);
        enter(Qt.OtherFocusReason);
        const inventory = child("bluetoothInventory");
        mouseMove(inventory, inventory.width / 2, inventory.height / 2);
        tryVerify(() => actions.inventoryFrozen);
        entries([device("/sam", "Aardvark"), device("/new", "New device")]);
        compare(paths(), "/keys,/sam");
        compare(child("wirelessCard-/keys").entry.available, false);
        compare(child("wirelessCard-/keys").opacity, 0);
        compare(child("wirelessCard-/sam").entry.name, "Sam’s Pixel 9");
        verify(!findChild(panel, "wirelessCard-/new"));
        mouseMove(suite, width - 1, height - 1);
        tryVerify(() => !actions.inventoryFrozen);
        compare(paths(), "/sam,/new");
    }
    function test_source_loss_clears_frozen_inventory_and_recovers_without_stealing_back_focus() {
        enter();
        const inventory = child("bluetoothInventory");
        mouseMove(inventory, inventory.width / 2, inventory.height / 2);
        tryVerify(() => actions.inventoryFrozen);
        child("wirelessCard-/device/nearby").forceActiveFocus(Qt.TabFocusReason);
        backend.ready = false;
        wait(0);
        compare(paths(), "");
        verify(child("bluetoothNearbyUnknown").visible);
        tryVerify(() => child("wirelessDiscoveryBack").activeFocus);
        backend.ready = true;
        wait(0);
        verify(child("wirelessDiscoveryBack").activeFocus);
        compare(paths(), "/device/nearby");
    }
    function test_frozen_names_keep_their_collision_qualifiers() {
        entries([device("/one", "[TV] Samsung Q80 Series", {
                address: "11:22:33:44:7F:AA"
            }), device("/two", "[TV] Samsung Q80 Series", {
                address: "11:22:33:44:7F:BB"
            })]);
        enter();
        const inventory = child("bluetoothInventory");
        mouseMove(inventory, inventory.width / 2, inventory.height / 2);
        tryVerify(() => actions.inventoryFrozen);
        entries(backend.snapshot.entries.map(item => Object.assign({}, item, {
                name: item.path === "/one" ? "Bedroom TV" : "Living room TV"
            })));
        compare(child("wirelessMetadata-/one").text, "…7F:AA");
        compare(child("wirelessMetadata-/two").text, "…7F:BB");
    }
    function test_refresh_rejects_pre_ack_repeats_and_entry_double_click() {
        mouseClick(child("bluetoothPair"));
        const count = backend.calls.length;
        child("bluetoothRefresh").clicked();
        compare(backend.calls.length, count);
        backend.ack();
        child("bluetoothRefresh").clicked();
        compare(backend.calls.length, count);
        wait(actions.platformHints.mouseDoubleClickInterval + 20);
        child("bluetoothRefresh").clicked();
        compare(backend.calls.length, count + 1);
        child("bluetoothRefresh").clicked();
        compare(backend.calls.length, count + 1);
    }
    function test_list_arrows_do_not_wrap_or_make_pills_stops() {
        entries([device("/alpha", "alpha"), device("/beta", "Beta")]);
        enter();
        const first = child("wirelessCard-/alpha");
        const last = child("wirelessCard-/beta");
        tryVerify(() => first.activeFocus);
        keyClick(Qt.Key_Left);
        verify(first.activeFocus);
        keyClick(Qt.Key_Up);
        verify(first.activeFocus);
        keyClick(Qt.Key_Down);
        verify(last.activeFocus);
        keyClick(Qt.Key_Down);
        verify(last.activeFocus);
        keyClick(Qt.Key_Home);
        verify(first.activeFocus);
        keyClick(Qt.Key_End);
        verify(last.activeFocus);
        compare(first.activeFocusOnTab, false);
        compare(last.activeFocusOnTab, true);
        compare(child("bluetoothPrimary-/alpha").activeFocusOnTab, false);
        compare(child("bluetoothPrimary-/beta").activeFocusOnTab, false);
    }
    function test_navigation_wait_shows_write_reason_after_delay_and_blocks_rows_data() {
        return [
            {
                tag: "connect",
                action: "connect",
                verb: "Connecting"
            },
            {
                tag: "disconnect",
                action: "disconnect",
                verb: "Disconnecting"
            },
            {
                tag: "forget",
                action: "forget",
                verb: "Forgetting"
            },
            {
                tag: "trust",
                action: "trust",
                verb: "Trusting"
            }
        ];
    }
    function test_navigation_wait_shows_write_reason_after_delay_and_blocks_rows(data) {
        actions.request(data.action, "/device/keyboard", true);
        enter();
        compare(child("bluetoothSearchStatus").text, "");
        compare(backend.calls.length, 1);
        wait(Style.pendingDelay + 20);
        compare(child("bluetoothSearchStatus").text, data.verb + "…");
        compare(child("bluetoothSearchStatus").color, PopupStyle.secondary);
        compare(child("bluetoothRefresh").Accessible.description, "Waiting: " + data.verb + " Desk keyboard");
        child("bluetoothPrimary-/device/nearby").clicked();
        compare(backend.calls.length, 1);
        backend.ack();
        tryCompare(backend, "requestId", 2);
        compare(backend.calls[1].action, "scan");
        compare(child("bluetoothSearchStatus").text, "");
    }
    function test_confirmed_pair_returns_to_overview() {
        enter();
        backend.ack();
        child("bluetoothPrimary-/device/nearby").clicked();
        entries(backend.snapshot.entries.map(item => item.path === "/device/nearby" ? Object.assign({}, item, {
                saved: true,
                connected: true
            }) : item));
        backend.ack();
        tryVerify(() => actions.overview);
        tryVerify(() => child("bluetoothPair").activeFocus);
        compare(actions.announcement, "Connected to Travel keyboard");
        verify(child("wirelessCard-/device/nearby").visible);
    }
    function test_partial_pair_success_holds_saved_disconnected_row_until_back() {
        entries([device("/alpha", "alpha"), device("/pair", "Beta"), device("/last", "Zulu")]);
        enter();
        backend.ack();
        const row = child("wirelessCard-/pair");
        row.forceActiveFocus(Qt.TabFocusReason);
        child("bluetoothPrimary-/pair").clicked();
        entries([device("/alpha", "alpha"), device("/pair", "Aardvark", {
                saved: true
            }), device("/last", "Zulu")]);
        backend.phase = "connecting";
        backend.errorText = "Paired. Could not connect.";
        backend.ack();
        compare(actions.showAvailable, true);
        compare(paths(), "/alpha,/pair,/last");
        compare(child("wirelessCard-/pair"), row);
        compare(row.entry.saved, true);
        compare(row.entry.connected, false);
        verify(row.activeFocus);
        compare(child("wirelessMetadata-/pair").text, "Paired. Could not connect.");
        compare(child("bluetoothPrimary-/pair").text, "Connect");
        child("bluetoothRefresh").clicked();
        compare(child("wirelessCard-/pair"), row);
        compare(child("wirelessMetadata-/pair").text, "Paired. Could not connect.");
        backend.ack();
        entries([device("/new", "Aaron"), device("/last", "Zulu")]);
        compare(paths(), "/new,/pair,/last");
        compare(child("wirelessCard-/pair"), row);
        verify(row.activeFocus);
        child("bluetoothPrimary-/pair").clicked();
        compare(backend.calls[backend.calls.length - 1].action, "connect");
        compare(backend.calls[backend.calls.length - 1].target, "/pair");
        backend.errorText = "Device gone";
        backend.ack();
        child("bluetoothPrimary-/new").clicked();
        compare(child("wirelessCard-/pair"), row);
        compare(child("wirelessMetadata-/pair").text, "Paired. Could not connect.");
        child("wirelessDiscoveryBack").clicked();
        tryVerify(() => actions.overview && child("bluetoothPair").activeFocus);
        backend.errorText = "";
        enter();
        verify(!findChild(panel, "wirelessCard-/pair"));
    }
    function test_pending_row_holds_position_and_survives_departure() {
        entries([device("/alpha", "alpha"), device("/pair", "Beta"), device("/last", "Zulu")]);
        enter();
        backend.ack();
        const row = child("wirelessCard-/pair");
        row.forceActiveFocus(Qt.TabFocusReason);
        child("bluetoothPrimary-/pair").clicked();
        entries([device("/alpha", "alpha"), device("/pair", "Aardvark"), device("/last", "Zulu")]);
        compare(paths(), "/alpha,/pair,/last");
        entries([device("/new", "Aaron"), device("/last", "Zulu")]);
        compare(paths(), "/new,/pair,/last");
        compare(child("wirelessCard-/pair"), row);
        verify(row.activeFocus);
        verify(backend.busy);
    }
    function test_forced_off_discards_partial_holds_before_the_next_entry() {
        enter();
        backend.ack();
        child("bluetoothPrimary-/device/nearby").clicked();
        entries(backend.snapshot.entries.map(item => item.path === "/device/nearby" ? Object.assign({}, item, {
                saved: true
            }) : item));
        backend.phase = "connecting";
        backend.errorText = "Connect failed after pairing";
        backend.ack();
        compare(actions.partialEntries.length, 1);
        adapter({
            powered: false,
            powerState: "off"
        });
        compare(actions.overview, true);
        compare(actions.partialEntries.length, 0);
        adapter({
            powered: true,
            powerState: "on"
        });
        enter();
        verify(!findChild(panel, "wirelessCard-/device/nearby"));
    }
    function test_pair_return_guards_the_second_pointer_click_on_real_main_view_inventory() {
        enter(Qt.OtherFocusReason);
        backend.ack();
        const command = child("bluetoothPrimary-/device/nearby");
        const point = command.mapToItem(panel, command.width / 2, command.height / 2);
        mouseClick(command);
        verify(actions.lastPointerAt > 0);
        wait(80);
        entries(backend.snapshot.entries.map(item => item.path === "/device/nearby" ? Object.assign({}, item, {
                saved: true,
                connected: true
            }) : item));
        backend.ack();
        tryVerify(() => actions.overview);
        const count = backend.calls.length;
        verify(actions.pointerGuardActive);
        wait(20);
        const underneath = child("bluetoothPrimary-/device/headphones");
        const top = underneath.mapToItem(panel, 0, 0);
        const second = Qt.point(Math.min(top.x + underneath.width - 1, Math.max(top.x + 1, point.x)), Math.max(top.y + 1, point.y));
        verify(Math.abs(second.x - point.x) <= actions.platformHints.mouseDoubleClickDistance);
        verify(Math.abs(second.y - point.y) <= actions.platformHints.mouseDoubleClickDistance);
        mouseClick(panel, second.x, second.y);
        compare(backend.calls.length, count);
        wait(actions.platformHints.mouseDoubleClickInterval + 20);
        mouseClick(panel, second.x, second.y);
        compare(backend.calls.length, count + 1);
        compare(backend.calls[count].action, "disconnect");
    }
    function test_searching_empty_region_stays_blank_until_search_completed() {
        entries([]);
        adapter({
            scanning: true
        });
        enter();
        backend.ack();
        actions.ownSearch = false;
        compare(child("bluetoothRefresh").label.text, "Searching…");
        compare(actions.nearbyRows().length, 0);
        verify(!child("wirelessEmptyInventory").visible);
        adapter({
            scanning: false
        });
        verify(child("wirelessEmptyInventory").visible);
        compare(child("wirelessEmptyInventory").text, "No devices found");
    }
    function test_forced_return_focus_data() {
        return [
            {
                tag: "off",
                state: "off",
                blocked: "",
                focus: "wirelessPower"
            },
            {
                tag: "soft",
                state: "off-blocked",
                blocked: "soft",
                focus: "bluetoothBodyAction"
            },
            {
                tag: "hard",
                state: "off-blocked",
                blocked: "hard",
                focus: "bluetoothOverflow"
            }
        ];
    }
    function test_forced_return_focus(data) {
        enter();
        tryVerify(() => child("wirelessCard-/device/nearby").activeFocus);
        adapter({
            powered: false,
            powerState: data.state,
            blocked: data.blocked
        });
        tryVerify(() => actions.overview);
        tryVerify(() => child(data.focus).activeFocus);
        compare(panel.contentTransitionDirection, "replace");
        verify(!actions.prompt);
    }
    function test_menu_escape_precedes_discovery_root() {
        enter();
        const overflow = child("bluetoothOverflow");
        overflow.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        tryVerify(() => !!panel.dropdownSurface);
        verify(panel.handleEscape());
        verify(actions.showAvailable);
        tryVerify(() => overflow.activeFocus);
        verify(panel.handleEscape());
        tryVerify(() => actions.overview && child("bluetoothPair").activeFocus);
        compare(panel.handleEscape(), false);
    }
    function test_prompt_escape_precedes_discovery_root() {
        enter();
        backend.ack();
        child("bluetoothPrimary-/device/nearby").clicked();
        backend.prompt = backend.promptFor("RequestPinCode");
        const row = child("wirelessCard-/device/nearby");
        tryVerify(() => row.credentialPrompt.field.activeFocus);
        const cancels = backend.cancels;
        verify(panel.handleEscape());
        compare(backend.prompt, null);
        verify(actions.showAvailable);
        compare(backend.cancels, cancels + 1);
        tryVerify(() => row.activeFocus);
        verify(panel.handleEscape());
        tryVerify(() => actions.overview && child("bluetoothPair").activeFocus);
        compare(panel.handleEscape(), false);
    }
    function test_real_frame_depth_direction() {
        panel.closed();
        const frame = createTemporaryObject(frameComponent, suite);
        frame.menu.reset();
        const task = findChild(frame, "taskEntrance");
        findChild(frame.menu, "bluetoothPair").clicked();
        compare(task.runningDirection, "deeper");
        compare(task.amount, 0);
        compare(task.offsetX, Style.popupMotionOffset);
        tryCompare(task, "amount", 1);
        frame.menu.actions.leaveDiscovery();
        compare(task.runningDirection, "back");
        compare(task.amount, 0);
        compare(task.offsetX, -Style.popupMotionOffset);
        tryCompare(task, "amount", 1);
        frame.menu.closed();
    }
    function test_real_frame_reduced_motion_has_no_depth_travel() {
        panel.closed();
        const frame = createTemporaryObject(frameComponent, suite, {
            animationsEnabled: false
        });
        frame.menu.reset();
        const task = findChild(frame, "taskEntrance");
        findChild(frame.menu, "bluetoothPair").clicked();
        compare(task.runningDirection, "deeper");
        compare(task.amount, 1);
        compare(task.offsetX, 0);
        frame.menu.actions.leaveDiscovery();
        compare(task.runningDirection, "back");
        compare(task.amount, 1);
        compare(task.offsetX, 0);
        frame.menu.closed();
    }
    function test_inventory_cap_data() {
        return [
            {
                tag: "one-line",
                metadata: false,
                rowHeight: 44,
                whole: 8
            },
            {
                tag: "two-line",
                metadata: true,
                rowHeight: 53.2,
                whole: 6
            }
        ];
    }
    function test_inventory_cap(data) {
        const rows = [];
        for (let i = 0; i < 10; ++i)
            rows.push(device("/device/" + i, "Keyboard " + i, {
                icon: data.metadata ? "input-keyboard" : ""
            }));
        entries(rows);
        enter();
        wait(20);
        compare(child("bluetoothInventory").height, Style.popupListMaximumHeight);
        compare(child("bluetoothInventoryScrollbar").height, Style.popupListMaximumHeight);
        for (let i = 0; i < 10; ++i)
            fuzzyCompare(child("wirelessCard-/device/" + i).height, data.rowHeight, 0.01);
        const inventory = child("bluetoothInventory");
        const last = child("wirelessCard-/device/" + (data.whole - 1));
        const next = child("wirelessCard-/device/" + data.whole);
        fuzzyCompare(last.mapToItem(inventory, 0, last.height).y, data.whole * data.rowHeight, 0.01);
        fuzzyCompare(next.mapToItem(inventory, 0, 0).y, data.whole * data.rowHeight, 0.01);
        if (data.metadata) {
            verify(next.mapToItem(inventory, 0, 0).y < inventory.height);
            verify(next.mapToItem(inventory, 0, next.height).y > inventory.height);
        } else
            compare(next.mapToItem(inventory, 0, 0).y, inventory.height);
        verify(panel.implicitHeight + 2 * Style.outerInset <= 472);
        compare(panel.animationsEnabled, false);
        actions.leaveDiscovery();
        compare(child("bluetoothInventory").contentY, 0);
    }
}
