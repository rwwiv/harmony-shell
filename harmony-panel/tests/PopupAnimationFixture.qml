// The runner copies this beside production popups and its FakePanelWindow.
// qmllint disable import unqualified unused-imports
import QtQuick
import QtTest
import Quickshell
import Quickshell.Wayland
import "."

TestCase {
    id: tests
    name: "PopupAnimation"
    when: true
    width: 1000
    height: 800
    visible: true

    Component {
        id: menuComponent
        Item {
            implicitHeight: 120
            property int resets: 0
            property int closes: 0
            property bool lease: false
            property bool dropdown: false
            property var resetArguments: []
            function reset(keyboard) {
                resets++;
                resetArguments = resetArguments.concat([keyboard]);
                lease = true;
            }
            function closed() {
                closes++;
                lease = false;
            }
            function closeDropdown() {
                dropdown = false;
            }
        }
    }
    Component {
        id: controlsComponent
        ControlsMenu {}
    }
    Component {
        id: noResetComponent
        Item { implicitHeight: 120 }
    }
    Component {
        id: trayComponent
        TrayStrip {
            items: [
                {
                    id: "fixture",
                    icon: "",
                    status: 0
                }
            ]
        }
    }
    Component {
        id: fixtureComponent
        Item {
            id: fixture
            width: 1000
            height: 800
            property var selectedControl: null
            property bool animationsEnabled: true
            property bool mappingEnabled: true
            readonly property alias popup: popup
            readonly property alias child: child
            readonly property alias bar: bar
            FakePanelWindow {
                id: bar
                implicitWidth: 1000
                implicitHeight: 36
            }
            PanelPopover {
                id: popup
                animationsEnabled: fixture.animationsEnabled
                mappingEnabled: fixture.mappingEnabled
                panelWindow: bar
                childPopup: child
                contentComponent: menuComponent
            }
            ConnectivityPopover {
                id: child
                animationsEnabled: fixture.animationsEnabled
                mappingEnabled: fixture.mappingEnabled
                parentPopup: popup
            }
        }
    }
    PopupCoordinator {
        id: coordinator
    }
    Item {
        id: trigger
        width: 20
        height: 20
    }
    SignalSpy {
        id: focusRequests
        signalName: "keyboardFocusRequested"
    }

    function fixture() {
        const f = createTemporaryObject(fixtureComponent, tests);
        verify(f);
        return f;
    }
    function cleanup() {
        focusRequests.target = null;
        focusRequests.clear();
        console.info("POPUP_TEST", qtest_results.functionName, qtest_results.failed ? "FAIL" : "PASS");
        coordinator.dismiss();
        coordinator.hosts = [];
    }
    function cleanupTestCase() {
        console.info("POPUP_RESULTS", qtest_results.passCount, qtest_results.failCount, qtest_results.skipCount);
    }
    function settledOpen(popup) {
        popup.open();
        tryCompare(popup, "presentationOpacity", 1);
        verify(popup.opened && popup.visible && popup.menu.lease);
    }
    function checkReleased(popup) {
        verify(!popup.opened);
        verify(!popup.contentItem.enabled);
        compare(popup.keyboardFocus, WlrKeyboardFocus.None);
        verify(!popup.menu.lease);
        verify(!popup.menu.dropdown);
        const regions = popup.mask.regions;
        const gate = regions[regions.length - 1];
        compare(gate.intersection, Intersection.Intersect);
        compare(gate.width, 0);
        compare(gate.height, 0);
    }
    function test_root_close_releases_before_fade_finishes() {
        const f = fixture();
        settledOpen(f.popup);
        f.popup.menu.dropdown = true;
        f.popup.close();
        checkReleased(f.popup);
        verify(f.popup.visible && f.popup.presentationOpacity > 0);
        compare(f.popup.menu.closes, 1);
        f.popup.close();
        compare(f.popup.menu.closes, 1);
        tryCompare(f.popup, "visible", false);
        compare(f.popup.presentationOpacity, 0);
        compare(f.popup.menu.closes, 1);
    }
    function test_open_fades_without_resizing_or_moving() {
        const f = fixture();
        const geometry = [f.popup.width, f.popup.height, f.popup.mask.item.x, f.popup.mask.item.y];
        f.popup.open();
        compare(f.popup.presentationOpacity, 0);
        verify(f.popup.visible && f.popup.opened);
        wait(35);
        verify(f.popup.presentationOpacity > 0 && f.popup.presentationOpacity < 1);
        compare([f.popup.width, f.popup.height, f.popup.mask.item.x, f.popup.mask.item.y], geometry);
        tryCompare(f.popup, "presentationOpacity", 1);
        compare([f.popup.width, f.popup.height, f.popup.mask.item.x, f.popup.mask.item.y], geometry);
    }
    function test_open_host_switch_replays_incoming_paint_without_remapping() {
        const f = fixture();
        settledOpen(f.popup);
        const geometry = [f.popup.width, f.popup.height];
        f.popup.open();
        compare(f.popup.presentationOpacity, 0);
        verify(f.popup.mappedFrameSubmitted);
        verify(!f.popup.openingFramePending);
        compare(f.popup.keyboardFocus, WlrKeyboardFocus.OnDemand);
        tryVerify(() => f.popup.presentationOpacity > 0 && f.popup.presentationOpacity < 1);
        tryCompare(f.popup, "presentationOpacity", 1);
        compare([f.popup.width, f.popup.height], geometry);
        f.child.open(menuComponent, trigger);
        tryCompare(f.child, "presentationOpacity", 1);
        f.child.open(menuComponent, trigger);
        compare(f.child.presentationOpacity, 0);
        verify(f.child.mappedFrameSubmitted);
        tryVerify(() => f.child.presentationOpacity > 0 && f.child.presentationOpacity < 1);
        f.animationsEnabled = false;
        compare(f.child.presentationOpacity, 1);
        f.popup.open();
        compare(f.popup.presentationOpacity, 1);
    }
    function test_module_switch_rebinds_content_and_frame_variant_before_the_fade() {
        const f = fixture();
        f.popup.contentComponent = controlsComponent;
        f.popup.open();
        tryCompare(f.popup, "presentationOpacity", 1);
        compare(f.popup.mask.item.variant, "popup");
        for (const component of [trayComponent, controlsComponent]) {
            f.popup.contentComponent = component;
            f.popup.open();
            const tray = component === trayComponent;
            compare(f.popup.mask.item.variant, tray ? "osd" : "popup");
            verify(tray ? f.popup.menu instanceof TrayStrip : f.popup.menu instanceof ControlsMenu);
            compare(f.popup.loadedContent, f.popup.menu);
            compare(f.popup.presentationOpacity, 0);
            verify(f.popup.mappedFrameSubmitted);
            tryVerify(() => f.popup.presentationOpacity > 0 && f.popup.presentationOpacity < 1);
            tryCompare(f.popup, "presentationOpacity", 1);
        }
    }
    function test_paint_motion_preserves_input_geometry_data() {
        return [
            {
                tag: "top",
                placement: "top",
                offset: -4
            },
            {
                tag: "bottom",
                placement: "bottom",
                offset: 4
            }
        ];
    }
    function test_paint_motion_preserves_input_geometry(data) {
        const f = fixture();
        f.popup.placement = data.placement;
        f.popup.open();
        f.child.open(menuComponent, trigger);
        const hosts = [f.popup, f.child];
        function geometry(host) {
            const frame = host.mask.item;
            const point = frame.mapToItem(host.contentItem, 0, 0);
            return [host.width, host.height, frame.x, frame.y, frame.width, frame.height, point.x, point.y];
        }
        const before = hosts.map(geometry);
        for (const host of hosts) {
            compare(host.presentationOffset, data.offset);
            compare(host.mask.item.transform.length, 0);
            compare(findChild(host, "framePresentation").transform[0].y, data.offset);
            compare(findChild(host, "overlayPresentation").transform[0].y, data.offset);
        }
        for (const host of hosts) {
            tryCompare(host, "presentationOpacity", 1);
            compare(host.presentationOffset, 0);
        }
        compare(hosts.map(geometry), before);
        f.popup.close();
        wait(25);
        const interrupted = hosts.map(host => host.presentationOffset);
        for (const offset of interrupted)
            verify(Math.abs(offset) > 0 && Math.abs(offset) < 4);
        f.popup.open();
        f.child.open(menuComponent, trigger);
        compare(hosts.map(host => host.presentationOffset), interrupted);
        for (const host of hosts)
            tryCompare(host, "presentationOpacity", 1);
        compare(hosts.map(geometry), before);
        f.popup.close();
        for (const host of hosts) {
            tryCompare(host, "visible", false);
            compare(host.presentationOffset, data.offset);
            checkReleased(host);
        }
        compare(hosts.map(geometry), before);
    }
    function test_child_and_root_cleanup_immediate() {
        const f = fixture();
        settledOpen(f.popup);
        f.child.open(menuComponent, trigger);
        tryCompare(f.child, "presentationOpacity", 1);
        f.child.menu.dropdown = true;
        f.popup.close();
        checkReleased(f.popup);
        checkReleased(f.child);
        verify(f.child.visible);
        compare(f.child.menu.closes, 1);
        tryCompare(f.child, "visible", false);
        compare(f.child.menu.closes, 1);
    }
    function test_rapid_reopen_survives_old_close_completion() {
        const f = fixture();
        settledOpen(f.popup);
        f.popup.close();
        wait(25);
        f.popup.open();
        tryCompare(f.popup, "presentationOpacity", 1);
        wait(100);
        verify(f.popup.visible && f.popup.opened && f.popup.menu.lease);
        compare(f.popup.menu.closes, 1);
    }
    function test_child_reopen_invalidates_deferred_reset() {
        const f = fixture();
        f.child.open(menuComponent, trigger);
        f.child.close(false);
        f.child.open(menuComponent, trigger);
        wait(0);
        compare(f.child.menu.resets, 1);
        verify(f.child.menu.lease);
        tryCompare(f.child, "presentationOpacity", 1);
        verify(f.child.visible);
    }
    function test_disabled_animations_unmap_synchronously() {
        const f = createTemporaryObject(fixtureComponent, tests, {
            animationsEnabled: false
        });
        f.popup.open();
        f.child.open(menuComponent, trigger);
        compare(f.popup.presentationOpacity, 1);
        compare(f.child.presentationOpacity, 1);
        compare(f.popup.presentationOffset, 0);
        compare(f.child.presentationOffset, 0);
        f.popup.close();
        verify(!f.popup.visible && !f.child.visible);
        compare(f.popup.presentationOpacity, 0);
        compare(f.child.presentationOpacity, 0);
        compare(f.popup.presentationOffset, 0);
        compare(f.child.presentationOffset, 0);
    }
    function test_disabling_animations_settles_inflight_close() {
        const f = fixture();
        settledOpen(f.popup);
        f.popup.close();
        f.popup.animationsEnabled = false;
        verify(!f.popup.visible);
        compare(f.popup.presentationOpacity, 0);
    }
    function test_cancel_mapping_cancels_entire_group() {
        const f = fixture();
        settledOpen(f.popup);
        f.child.open(menuComponent, trigger);
        wait(0);
        f.popup.cancelMapping();
        checkReleased(f.popup);
        checkReleased(f.child);
        verify(!f.popup.visible && !f.child.visible);
        wait(120);
        verify(!f.popup.visible && !f.child.visible);
    }
    function test_transfer_cancels_retired_mapping_and_ignores_stale_dismiss() {
        const first = fixture();
        const second = fixture();
        coordinator.registerHost(first);
        coordinator.registerHost(second);
        coordinator.toggle(first, trigger, "controls");
        tryCompare(first.popup, "presentationOpacity", 1);
        coordinator.dismiss();
        verify(first.popup.visible && !coordinator.visible);
        coordinator.toggle(second, trigger, "controls");
        verify(!first.popup.visible);
        verify(second.popup.opened && coordinator.visible);
        coordinator.dismiss(first);
        verify(second.popup.opened);
        coordinator.unregisterHost(second);
        verify(!second.popup.visible && !coordinator.visible);
        coordinator.unregisterHost(first);
    }
    function test_mapping_gate_closes_without_delayed_cleanup() {
        const f = fixture();
        settledOpen(f.popup);
        f.popup.mappingEnabled = false;
        checkReleased(f.popup);
        verify(!f.popup.visible);
        f.popup.mappingEnabled = true;
        verify(!f.popup.visible);
    }
    function test_close_before_first_frame_cancels_pending_open() {
        const f = fixture();
        f.popup.open();
        f.child.open(menuComponent, trigger);
        verify(f.popup.openingFramePending && f.child.openingFramePending);
        f.popup.close();
        verify(!f.popup.openingFramePending && !f.child.openingFramePending);
        checkReleased(f.popup);
        checkReleased(f.child);
        tryCompare(f.popup, "visible", false);
        tryCompare(f.child, "visible", false);
        compare(f.popup.presentationOpacity, 0);
        compare(f.child.presentationOpacity, 0);
    }
    function test_initial_mapping_gate_keeps_fixture_hidden() {
        const f = createTemporaryObject(fixtureComponent, tests, {
            mappingEnabled: false
        });
        f.popup.open();
        f.child.open(menuComponent, trigger);
        wait(0);
        verify(!f.popup.visible && !f.child.visible);
        f.popup.close();
        checkReleased(f.popup);
        checkReleased(f.child);
    }

    function test_keyboard_waits_for_mapping_not_animation() {
        const f = fixture();
        focusRequests.target = f.popup;
        f.popup.open();
        compare(f.popup.keyboardFocus, WlrKeyboardFocus.None);
        compare(focusRequests.count, 0);
        f.popup.frameSubmitted();
        compare(f.popup.keyboardFocus, WlrKeyboardFocus.OnDemand);
        compare(focusRequests.count, 1);
        compare(f.popup.presentationOpacity, 0);
        f.popup.frameSubmitted();
        compare(focusRequests.count, 1);
        f.child.open(menuComponent, trigger);
        compare(f.child.keyboardFocus, WlrKeyboardFocus.None);
        f.child.frameSubmitted();
        compare(f.child.keyboardFocus, WlrKeyboardFocus.OnDemand);
        f.child.close(true);
        compare(focusRequests.count, 2);
        checkReleased(f.child);
    }

    function test_keyboard_handshake_survives_animation_opt_out() {
        const f = fixture();
        f.animationsEnabled = false;
        focusRequests.target = f.child;
        f.popup.open();
        f.child.open(menuComponent, trigger);
        compare(f.child.presentationOpacity, 1);
        compare(f.child.keyboardFocus, WlrKeyboardFocus.None);
        compare(focusRequests.count, 0);
        f.child.frameSubmitted();
        compare(focusRequests.count, 1);
        compare(f.child.keyboardFocus, WlrKeyboardFocus.OnDemand);
    }

    function test_retained_reopen_focuses_without_waiting_for_frame() {
        const f = fixture();
        settledOpen(f.popup);
        focusRequests.target = f.popup;
        f.popup.close();
        f.popup.open();
        compare(focusRequests.count, 1);
        compare(f.popup.keyboardFocus, WlrKeyboardFocus.OnDemand);
        f.popup.cancelMapping();
        f.popup.open();
        compare(f.popup.keyboardFocus, WlrKeyboardFocus.None);
        compare(focusRequests.count, 1);
        f.popup.frameSubmitted();
        compare(focusRequests.count, 2);
    }

    function test_keyboard_opening_flag_reaches_reset_once() {
        const f = fixture();
        f.popup.keyboardOpening = true;
        f.popup.open();
        tryCompare(f.popup.menu, "resets", 1);
        compare(f.popup.menu.resetArguments, [true]);
        compare(f.popup.keyboardOpening, false);
        f.popup.resetVisibleContent();
        wait(0);
        compare(f.popup.menu.resets, 1);
        compare(f.popup.menu.resetArguments, [true]);
        f.popup.close();
        f.popup.open();
        tryCompare(f.popup.menu, "resets", 2);
        compare(f.popup.menu.resetArguments, [true, false]);
        f.popup.close();
        f.popup.keyboardOpening = true;
        f.popup.open();
        f.popup.close();
        compare(f.popup.keyboardOpening, false);
        wait(0);
        compare(f.popup.menu.resets, 2);
        f.popup.open();
        tryCompare(f.popup.menu, "resets", 3);
        compare(f.popup.menu.resetArguments, [true, false, false]);
    }

    function test_keyboard_flag_clears_without_reset_hook_and_on_repeated_close() {
        const f = fixture();
        f.popup.contentComponent = noResetComponent;
        f.popup.keyboardOpening = true;
        f.popup.open();
        tryCompare(f.popup, "contentResetPending", false);
        compare(f.popup.keyboardOpening, false);
        f.popup.close();
        f.popup.keyboardOpening = true;
        f.popup.close();
        compare(f.popup.keyboardOpening, false);
        compare(f.popup.contentResetPending, false);
    }

    function test_late_frame_cannot_reacquire_closed_keyboard() {
        const f = fixture();
        focusRequests.target = f.popup;
        f.popup.open();
        f.child.open(menuComponent, trigger);
        f.popup.close();
        f.popup.frameSubmitted();
        f.child.frameSubmitted();
        compare(focusRequests.count, 0);
        compare(f.popup.keyboardFocus, WlrKeyboardFocus.None);
        compare(f.child.keyboardFocus, WlrKeyboardFocus.None);
    }
}
