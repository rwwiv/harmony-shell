pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import QtQuick.Controls.Basic as Controls
import ".."
import "../components"
import "../components/PanelStyle.js" as Style

TestCase {
    id: suite
    name: "BluetoothPanel"
    when: windowShown
    visible: true
    width: 760
    height: 1100
    property var fixture
    property var panel
    property var backend
    property var actions
    Component {
        id: fixtureComponent
        BluetoothPanelFixture {}
    }
    Component {
        id: buttonComponent
        BluetoothButton {}
    }
    function visibleTextCount(item, text) {
        let count = item.visible && item.text === text ? 1 : 0;
        for (const child of item.children || [])
            count += visibleTextCount(child, text);
        return count;
    }
    function test_controller_header_wins_then_observer_readings_replace_all_controller_rows() {
        fixture.observer = Object.assign({}, fixture.observer, {
            power: "off",
            connected: false
        });
        const header = child("popupHeader");
        compare(header.loadedIcon.bluetoothState.power, "on");
        fixture.observer = Object.assign({}, fixture.observer, {
            power: "on",
            connected: true
        });
        backend.powerIntent = true;
        backend.ready = false;
        compare(header.loadedIcon.bluetoothState.power, "on");
        compare(child("bluetoothStatus").text, "");
        compare(child("wirelessPower").value, null);
        verify(!child("wirelessPower").enabled);
        verify(!findChild(panel, "wirelessCard-/device/headphones"));
        verify(!findChild(panel, "wirelessCard-/device/keyboard"));
        const reading = child("bluetoothReading-Observer headphones");
        verify(reading instanceof PopupListRow);
        compare(reading.lane, "none");
        verify(!reading.command.visible && !reading.menu.visible);
        compare(reading.focusPolicy, Qt.NoFocus);
        compare(child("bluetoothFallbackDevicesHeading").text, "Devices · 1 connected");
        fixture.observer = {
            available: false,
            power: "unknown",
            devices: []
        };
        compare(header.loadedIcon.bluetoothState.available, false);
        compare(child("bluetoothStatus").text, "Unknown");
        compare(visibleTextCount(panel, "Unknown"), 1);
        verify(!child("bluetoothFallbackHeading").visible);
        compare(backend.calls.length, 0);
    }
    function test_absent_daemon_and_missing_adapter_are_known_distinct_states() {
        backend.ready = false;
        backend.service = "absent";
        const header = child("popupHeader");
        compare(header.loadedIcon.bluetoothState.power, "off");
        compare(child("bluetoothStatus").text, "Not running");
        compare(child("bluetoothStateExplanation").text, "Start the bluetooth service to use Bluetooth.");
        compare(child("bluetoothStateExplanation").color, PopupStyle.secondary);
        compare(child("bluetoothStateExplanation").font.pixelSize, Style.quietSize);
        const power = child("wirelessPower");
        compare(power.value, false);
        verify(!power.enabled);
        verify(!child("switchUnknown", power).visible);
        verify(!child("bluetoothReadings").visible);
        backend.service = "";
        backend.snapshot = {
            adapters: [],
            entries: []
        };
        backend.ready = true;
        compare(child("bluetoothStatus").text, "");
        compare(header.loadedIcon.bluetoothState.power, "off");
        verify(!findChild(panel, "wirelessPower"));
        compare(visibleTextCount(panel, "No Bluetooth adapter"), 1);
        compare(visibleTextCount(panel, "Unknown"), 0);
        verify(!child("bluetoothDevicesHeader").visible);
        verify(!child("bluetoothFallbackHeading").visible);
        compare(backend.calls.length, 0);
    }
    function test_blocked_adapter_has_one_reason_and_focuses_only_its_recovery_data() {
        return [
            {
                tag: "soft",
                kind: "soft"
            },
            {
                tag: "hard",
                kind: "hard"
            }
        ];
    }
    function test_blocked_adapter_has_one_reason_and_focuses_only_its_recovery(data) {
        changeAdapter({
            powered: false,
            powerState: "off-blocked",
            blocked: data.kind
        });
        const power = child("wirelessPower");
        compare(power.value, false);
        verify(!power.enabled);
        verify(child("switchTrack", power).visible);
        verify(!child("switchUnknown", power).visible);
        compare(child("bluetoothStatus").text, "Blocked");
        compare(child("popupHeader").loadedIcon.bluetoothState.power, "blocked");
        verify(!actions.actionable);
        verify(!child("bluetoothDevicesHeader").visible);
        const action = child("bluetoothBodyAction");
        if (data.kind === "soft") {
            verify(action.visible);
            compare(action.text, "Unblock in Bluetooth settings");
            compare(action.tier, "quiet");
            compare(action.label.mapToItem(panel, 0, 0).x, 0);
            compare(action.mapToItem(panel, 0, 0).y - child("popupHeader").height, Style.spaceRelated);
            tryVerify(() => action.activeFocus);
            compare(child("bluetoothStateExplanation").text, "");
            mouseClick(action);
            compare(fixture.handoffs, 1);
            verify(fixture.cleanHandoff);
        } else {
            verify(!action.visible);
            compare(child("bluetoothStateExplanation").text, "Use the Bluetooth hardware switch or key.");
            compare(child("bluetoothStateExplanation").color, PopupStyle.secondary);
            compare(child("bluetoothStateExplanation").mapToItem(panel, 0, 0).y - child("popupHeader").height, Style.spaceRelated);
            tryVerify(() => child("bluetoothOverflow").activeFocus);
        }
        compare(backend.calls.length, 0);
    }
    function test_missing_power_state_never_claims_off_or_a_software_block() {
        changeAdapter({
            powered: false,
            powerState: null,
            blocked: "soft"
        });
        compare(child("wirelessPower").value, null);
        verify(!child("wirelessPower").enabled);
        compare(child("bluetoothStatus").text, "Unknown");
        verify(!child("bluetoothBodyAction").visible);
        verify(!child("popupHeader").loadedIcon.bluetoothState.available);
        compare(visibleTextCount(panel, "Unknown"), 1);
    }
    function test_terminal_source_loss_leaves_no_task_rows_and_uses_main_recovery_focus_data() {
        return [
            {
                tag: "unavailable",
                source: "unavailable",
                focus: "bluetoothFallbackAction"
            },
            {
                tag: "absent",
                source: "absent",
                focus: "bluetoothOverflow"
            },
            {
                tag: "no-adapter",
                source: "no-adapter",
                focus: "bluetoothOverflow"
            }
        ];
    }
    function test_terminal_source_loss_leaves_no_task_rows_and_uses_main_recovery_focus(data) {
        child("bluetoothPair").clicked();
        verify(actions.showAvailable);
        backend.ack();
        if (data.source === "no-adapter") {
            backend.snapshot = {
                adapters: [],
                entries: []
            };
        } else {
            backend.ready = false;
            if (data.source === "absent")
                backend.service = "absent";
            else
                backend.unavailable = true;
        }
        verify(actions.overview);
        verify(!findChild(panel, "wirelessCard-/device/nearby"));
        tryVerify(() => child(data.focus).activeFocus);
        compare(visibleTextCount(panel, "Unknown"), 0);
    }
    function test_unavailable_holds_three_failed_starts_and_recovers_before_unknown_restart() {
        backend.ready = false;
        backend.unavailable = true;
        let height = -1;
        for (let i = 0; i < 3; ++i) {
            backend.errorText = "Wireless controller unavailable; use external controls.";
            wait(0);
            verify(!findChild(panel, "wirelessPower"));
            compare(child("bluetoothStateExplanation").text, "Bluetooth controls unavailable");
            compare(child("bluetoothStateExplanation").color, PopupStyle.secondary);
            compare(child("bluetoothFallbackAction").text, "Open Bluetooth settings");
            verify(child("bluetoothReading-Observer headphones").visible);
            if (height < 0)
                height = panel.implicitHeight;
            compare(panel.implicitHeight, height);
        }
        tryVerify(() => child("bluetoothFallbackAction").activeFocus);
        backend.unavailable = false;
        backend.ready = true;
        verify(child("wirelessCard-/device/headphones").visible);
        backend.ready = false;
        compare(child("bluetoothFallbackAction").text, "Pair device");
        compare(child("bluetoothStateExplanation").text, "");
        compare(child("wirelessPower").value, null);
        verify(!backend.unavailable);
    }
    function test_flag_zero_keeps_readings_and_settings_without_an_unavailable_line() {
        panel.controller = null;
        verify(!panel.showPower);
        tryVerify(() => !findChild(panel, "wirelessPower"));
        verify(child("bluetoothReading-Observer headphones").visible);
        verify(!findChild(panel, "bluetoothAdapters"));
        compare(child("bluetoothStateExplanation").text, "");
        const action = child("bluetoothFallbackAction");
        compare(action.text, "Open Bluetooth settings");
        tryVerify(() => action.activeFocus);
        fixture.observer = {
            available: false,
            power: "unknown",
            devices: []
        };
        verify(action.visible);
        compare(child("bluetoothStatus").text, "Unknown");
        compare(visibleTextCount(panel, "Unknown"), 1);
        mouseClick(action);
        compare(fixture.handoffs, 1);
        verify(fixture.cleanHandoff);
    }
    function test_saved_blocked_device_has_no_lane_or_nonverb_pill() {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(entry => entry.path === "/device/keyboard" ? Object.assign({}, entry, {
                    blocked: true
                }) : entry)
        });
        const row = child("wirelessListRow-/device/keyboard");
        compare(row.statusText, "Blocked · Unblock with bluetoothctl");
        compare(row.lane, "none");
        verify(!row.command.visible && !row.menu.visible);
        verify(!row.statusLabel.truncated);
        compare(row.nameWidth, row.width);
        compare(backend.calls.length, 0);
    }
    function test_handoff_failure_survives_reopen_under_header_until_the_next_attempt_data() {
        return [
            {
                tag: "start",
                kind: "start",
                text: "Could not open Bluetooth settings."
            },
            {
                tag: "exit",
                kind: "exit",
                text: "Bluetooth settings exited with an error."
            }
        ];
    }
    function test_handoff_failure_survives_reopen_under_header_until_the_next_attempt(data) {
        panel.closed();
        panel.errorText = "Legacy sentence must not choose the failure copy.";
        panel.failure = data.kind;
        panel.reset();
        const line = child("bluetoothHandoffError");
        compare(line.text, data.text);
        compare(line.color, PopupStyle.error);
        compare(visibleTextCount(panel, data.text), 1);
        verify(!findChild(panel, "bluetoothError"));
        const header = child("popupHeader");
        verify(line.mapToItem(panel, 0, 0).y >= header.mapToItem(panel, 0, header.height).y);
        verify(line.mapToItem(panel, 0, line.height).y <= child("bluetoothDevicesHeader").mapToItem(panel, 0, 0).y);
        panel.closed();
        panel.reset();
        compare(line.text, data.text);
        panel.failure = "";
        verify(!line.visible);
        const button = createTemporaryObject(buttonComponent, suite, {
            failure: data.kind
        });
        const menu = createTemporaryObject(button.menuComponent, suite);
        compare(menu.failure, data.kind);
        button.failure = "";
        compare(menu.failure, "");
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
    Component {
        id: indicatorColumnComponent
        Column {
            width: 100
            spacing: 10
            Item {
                id: wrapper
                implicitWidth: columnViewport.implicitWidth
                implicitHeight: columnViewport.implicitHeight
                width: columnViewport.width
            }
            Flickable {
                id: columnViewport
                objectName: "columnViewport"
                parent: wrapper
                width: 100
                implicitHeight: 100
                contentHeight: 300
                PopupEdgeFade {
                    view: columnViewport
                }
                Controls.ScrollBar.vertical: PopupScrollIndicator {
                    objectName: "columnIndicator"
                    view: columnViewport
                }
            }
            Item {
                objectName: "columnFooter"
                width: 100
                height: 20
            }
        }
    }
    function test_indicator_wrapper_preserves_column_height_and_viewport_edge() {
        const column = createTemporaryObject(indicatorColumnComponent, suite);
        tryCompare(column, "implicitHeight", 130);
        compare(findChild(column, "columnFooter").y, 110);
        const view = findChild(column, "columnViewport");
        const bar = findChild(column, "columnIndicator");
        compare(view.parent.height, view.height);
        compare(bar.parent, view.parent);
        compare(bar.x + bar.width, view.x + view.width);
        compare(bar.y, view.y);
        compare(bar.height, view.height);
        view.implicitHeight = 80;
        tryCompare(column, "implicitHeight", 110);
        compare(findChild(column, "columnFooter").y, 90);
        compare(bar.height, view.height);
    }
    function test_inventory_wrapper_preserves_popup_layout_and_lanes() {
        const inventory = child("bluetoothInventory");
        const wrapper = child("bluetoothInventoryFrame");
        const bar = child("bluetoothInventoryScrollbar");
        compare(inventory.parent, wrapper);
        compare(wrapper.implicitWidth, inventory.implicitWidth);
        compare(wrapper.implicitHeight, inventory.implicitHeight);
        compare(inventory.y, 0);
        compare(inventory.x, Style.popupFeedbackClearance - Style.outerInset);
        const children = actions.children.filter(item => item.visible && item.width > 0 && item.height > 0);
        let y = 0;
        for (const item of children) {
            compare(item.y, y);
            y += item.height + actions.spacing;
        }
        compare(actions.implicitHeight, y - actions.spacing);
        compare(fixture.height, panel.implicitHeight + 2 * Style.outerInset);
        compare(bar.parent, wrapper);
        compare(bar.x + bar.width, inventory.x + inventory.width);
        compare(bar.y, inventory.y);
        compare(bar.height, inventory.height);
    }
    function test_discovery_task_motion_and_prompt_cancel_are_independent() {
        panel.closed();
        const frame = createTemporaryObject(frameComponent, suite);
        frame.menu.reset();
        const task = findChild(frame, "taskEntrance");
        const pairButton = findChild(frame.menu, "bluetoothPair");
        pairButton.clicked();
        compare(task.amount, 0);
        compare(backend.calls[0].action, "scan");
        tryVerify(() => task.amount > 0 && task.amount < 1);
        tryCompare(task, "amount", 1);
        backend.ack();
        findChild(frame.menu, "bluetoothPrimary-/device/nearby").clicked();
        backend.prompt = backend.promptFor("RequestPinCode");
        const row = findChild(frame.menu, "wirelessCard-/device/nearby");
        row.settleCredential();
        const motion = row.credentialPrompt.entrance;
        compare(motion.amount, 0);
        tryVerify(() => motion.amount > 0 && motion.amount < 1);
        frame.menu.actions.cancelOperation();
        verify(!frame.menu.actions.prompt);
        compare(backend.responses, 0);
        frame.animationsEnabled = false;
        compare(motion.amount, 1);
        frame.menu.closed();
    }
    function test_compact_header_body_gap_preserves_switch_target() {
        const header = findChild(panel, "popupHeader");
        const devices = findChild(panel, "bluetoothDevicesHeader");
        const power = findChild(panel, "wirelessPower");
        verify(header && devices && power);
        compare(power.width, 44);
        compare(power.height, 44);
        compare(header.height, 32);
        const headerBottom = header.mapToItem(panel, 0, header.height).y;
        const devicesTop = devices.mapToItem(panel, 0, 0).y;
        compare(devicesTop - headerBottom, 16);
        verify(header.titleLabel.height <= header.height);
        const icon = header.loadedIcon;
        const ink = icon.headerOpticalBounds;
        const inkTop = icon.mapToItem(header, ink.x, ink.y);
        const inkBottom = icon.mapToItem(header, ink.x, ink.y + ink.height);
        fuzzyCompare(inkTop.x, devices.mapToItem(header, 0, 0).x, 0.01);
        verify(inkBottom.y - inkTop.y >= 18);
        const divider = findChild(panel, "bluetoothInventoryDivider");
        verify(divider.visible);
        compare(divider.width, devices.width);
        compare(divider.height, 1);
        verify(divider.color.a > 0);
        verify(divider.mapToItem(panel, 0, 0).y > devicesTop + devices.height);
        const inventory = findChild(panel, "bluetoothInventory");
        verify(inventory.mapToItem(panel, 0, 0).y > divider.mapToItem(panel, 0, 1).y);
        compare(backend.calls.length, 0);
    }
    function test_header_ink_edge_and_inventory_center_lane() {
        const overflow = child("bluetoothOverflow");
        const more = child("wirelessMore-/device/headphones");
        const saved = child("wirelessSection-Saved", child("wirelessCard-/device/keyboard").parent.parent.parent);
        const caret = findChild(saved, "disclosureChevron");
        fuzzyCompare(overflow.mapToItem(panel, overflow.width - overflow.inkInsetEnd, 0).x, panel.width, 0.01);
        const center = panel.width - 16;
        fuzzyCompare(more.mapToItem(panel, more.width / 2, 0).x, center, 0.01);
        fuzzyCompare(caret.mapToItem(panel, caret.width, 0).x, panel.width, 0.01);
        compare(center, panel.width - 16);
        compare(backend.calls.length, 0);
    }
    function test_device_overflow_hover_is_visible_circle_without_dispatch() {
        panel.animationsEnabled = false;
        const more = findChild(panel, "wirelessMore-/device/headphones");
        verify(more);
        mouseMove(suite, 740, 1080);
        suite.forceActiveFocus();
        tryCompare(more, "hovered", false);
        tryCompare(more.background, "color", Qt.color("transparent"));
        const restAlpha = more.background.color.a;
        const calls = backend.calls.length;
        mouseMove(more, more.width / 2, more.height / 2);
        tryCompare(more, "hovered", true);
        tryVerify(() => more.background.color.a > restAlpha);
        compare(more.background.width, more.background.height);
        compare(more.background.radius, more.background.width / 2);
        compare(backend.calls.length, calls);
    }
    function test_framed_device_overflow_ink_and_circle_keep_content_lane_data() {
        return [
            {
                tag: "normal",
                expanded: false,
                scrolling: false
            },
            {
                tag: "expanded",
                expanded: true,
                scrolling: false
            },
            {
                tag: "long-scroll",
                expanded: true,
                scrolling: true
            }
        ];
    }
    function inkCenter(item, frame) {
        const image = grabImage(frame);
        const bounds = item.mapToItem(frame, 0, 0, item.width, item.height);
        let left = image.width;
        let right = -1;
        for (let y = Math.ceil(bounds.y); y < Math.floor(bounds.y + bounds.height); ++y) {
            for (let x = Math.ceil(bounds.x); x < Math.floor(bounds.x + bounds.width); ++x) {
                const color = image.pixel(x, y);
                if (Math.max(color.r, color.g, color.b) > 0.55) {
                    left = Math.min(left, x);
                    right = Math.max(right, x);
                }
            }
        }
        verify(right >= left, "Visible overflow glyph ink");
        return (left + right + 1) / 2;
    }
    function test_framed_device_overflow_ink_and_circle_keep_content_lane(data) {
        panel.closed();
        fixture.visible = false;
        if (data.scrolling) {
            backend.snapshot = Object.assign({}, backend.snapshot, {
                entries: backend.snapshot.entries.concat(Array.from({
                    length: 12
                }, (_, index) => ({
                            path: "/device/extra-" + index,
                            adapter: "/adapter/one",
                            name: "Very long Bluetooth device identity " + index,
                            connected: true,
                            saved: true,
                            trusted: true,
                            blocked: false
                        })))
            });
        }
        const frame = createTemporaryObject(frameComponent, suite, {
            animationsEnabled: false
        });
        const menu = frame.menu;
        menu.reset();
        const more = findChild(menu, "wirelessMore-/device/headphones");
        if (data.expanded)
            mouseClick(more);
        mouseMove(suite, 740, 1080);
        suite.forceActiveFocus();
        verify(waitForRendering(frame));
        const overflow = findChild(menu, "bluetoothOverflow");
        const savedRow = findChild(menu, "wirelessCard-/device/keyboard");
        const saved = findChild(savedRow.parent.parent.parent, "wirelessSection-Saved");
        const caret = findChild(saved, "disclosureChevron");
        compare(overflow.mapToItem(frame, overflow.width - overflow.inkInsetEnd, 0).x, frame.width - frame.contentPadding);
        const center = frame.width - 32;
        compare(more.mapToItem(frame, more.width / 2, 0).x, center);
        compare(caret.mapToItem(frame, caret.width, 0).x, frame.width - frame.contentPadding);
        fuzzyCompare(inkCenter(more, frame), center, 0.5);
        const rest = grabImage(frame);
        mouseMove(more, more.width / 2, more.height / 2);
        tryCompare(more, "hovered", true);
        verify(waitForRendering(frame));
        const hover = grabImage(frame);
        const paint = more.background;
        compare(paint.width, 32);
        compare(paint.height, 32);
        const origin = paint.mapToItem(frame, 0, 0);
        verify(origin.x + paint.width <= frame.width - 2);
        const x = Math.round(origin.x + 3);
        const y = Math.round(origin.y + paint.height / 2);
        verify(Math.abs(hover.pixel(x, y).r - rest.pixel(x, y).r) > 0.01, "Circle actually painted through frame clip");
        compare(hover.pixel(Math.round(origin.x), Math.round(origin.y)), rest.pixel(Math.round(origin.x), Math.round(origin.y)));
        if (data.scrolling) {
            const inventory = findChild(menu, "bluetoothInventory");
            verify(inventory.interactive);
            const scrollbar = findChild(inventory, "bluetoothInventoryScrollbar");
            verify(scrollbar.mapToItem(frame, 0, 0).x >= menu.mapToItem(frame, menu.width, 0).x);
            verify(scrollbar.mapToItem(frame, scrollbar.width, 0).x <= frame.width - 2);
        }
        compare(backend.calls.length, 0);
        menu.closed();
    }
    function test_framed_header_retains_switch_target_in_margin() {
        panel.closed();
        fixture.visible = false;
        const frame = createTemporaryObject(frameComponent, suite, {
            animationsEnabled: false
        });
        frame.menu.reset();
        verify(waitForRendering(frame));
        const power = findChild(frame.menu, "wirelessPower");
        compare(power.width, 44);
        compare(power.height, 44);
        // Header paint is 32px tall; its lower target extension remains usable.
        // The upper extension still obeys the existing vertical viewport clip.
        const point = power.mapToItem(frame, power.width / 2, power.height - 1);
        mouseClick(frame, point.x, point.y);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "power");
        frame.menu.closed();
    }
    function test_framed_saved_hover_has_unclipped_balanced_padding_data() {
        return [
            {
                tag: "normal",
                width: 360,
                scrolling: false
            },
            {
                tag: "narrow",
                width: 272,
                scrolling: false
            },
            {
                tag: "scrolled",
                width: 360,
                scrolling: true
            },
            {
                tag: "narrow-scrolled",
                width: 272,
                scrolling: true
            }
        ];
    }
    function test_framed_saved_hover_has_unclipped_balanced_padding(data) {
        panel.closed();
        fixture.visible = false;
        if (data.scrolling) {
            backend.snapshot = Object.assign({}, backend.snapshot, {
                entries: backend.snapshot.entries.concat(Array.from({
                    length: 12
                }, (_, index) => ({
                            path: "/device/saved-" + index,
                            adapter: "/adapter/one",
                            name: "Saved device " + index,
                            connected: false,
                            saved: true,
                            trusted: true,
                            blocked: false
                        })))
            });
        }
        const frame = createTemporaryObject(frameComponent, suite, {
            width: data.width,
            animationsEnabled: false
        });
        const menu = frame.menu;
        menu.reset();
        const row = findChild(menu, "wirelessCard-/device/keyboard");
        const saved = findChild(row.parent.parent.parent, "wirelessSection-Saved");
        const inventory = findChild(menu, "bluetoothInventory");
        const name = findChild(menu, "wirelessNameLabel-/device/keyboard");
        const more = findChild(menu, "wirelessMore-/device/keyboard");
        const overflow = findChild(menu, "bluetoothOverflow");
        const caret = findChild(saved, "disclosureChevron");
        verify(waitForRendering(frame));
        if (data.scrolling) {
            verify(inventory.interactive);
            inventory.contentY = saved.mapToItem(inventory.contentItem, 0, 0).y - Style.popupSectionSpacing;
            verify(inventory.contentY > 0);
        }
        mouseMove(suite, 740, 1080);
        suite.forceActiveFocus();
        // Request the frame after waitForRendering starts observing swaps.
        Qt.callLater(() => frame.Window.window.update());
        verify(waitForRendering(frame));
        compare(saved.label.mapToItem(frame, 0, 0).x, name.mapToItem(frame, 0, 0).x);
        compare(saved.label.mapToItem(frame, 0, 0).x, frame.contentPadding);
        compare(overflow.mapToItem(frame, overflow.width - overflow.inkInsetEnd, 0).x, frame.width - frame.contentPadding);
        const center = frame.width - 32;
        compare(more.mapToItem(frame, more.width / 2, 0).x, center);
        compare(caret.mapToItem(frame, caret.width, 0).x, frame.width - frame.contentPadding);
        const indicator = findChild(menu, "bluetoothInventoryScrollbar");
        tryVerify(() => !indicator.visible || indicator.contentItem.opacity === 0, 2 * Style.scrollIndicatorHold);
        const rest = grabImage(frame);
        mouseMove(saved, saved.width / 2, saved.height / 2);
        tryCompare(saved, "hovered", true);
        tryCompare(saved.background, "color", PopupStyle.hoverFill);
        verify(waitForRendering(frame));
        const hover = grabImage(frame);
        const paint = saved.background.mapToItem(frame, 0, 0, saved.background.width, saved.background.height);
        const y = Math.floor(paint.y + paint.height / 2);
        let first = frame.width;
        let last = -1;
        for (let x = 0; x < frame.width; ++x) {
            const before = rest.pixel(x, y);
            const after = hover.pixel(x, y);
            if (Math.max(Math.abs(after.r - before.r), Math.abs(after.g - before.g), Math.abs(after.b - before.b)) > 0.005) {
                first = Math.min(first, x);
                last = Math.max(last, x);
            }
        }
        verify(last >= first, "Hover paints visible feedback");
        compare(first, Math.round(paint.x), "Left padding must survive the inventory clip");
        compare(last + 1, Math.round(paint.x + paint.width));
        compare(first, frame.width - last - 1, "Visible feedback has equal surface margins");
        compare(frame.contentPadding - first, Style.popupQuietPaintInsetX, "Shared disclosure breathing room survives clipping");
        verify(first >= Style.popupFeedbackClearance);
        compare(hover.pixel(first, Math.floor(paint.y)), rest.pixel(first, Math.floor(paint.y)), "Rounded corner stays clear");
        const above = Math.floor(inventory.mapToItem(frame, 0, 0).y) - 1;
        compare(hover.pixel(first + 1, above), rest.pixel(first + 1, above), "Vertical viewport clip is retained");
        verify(menu.actions.savedExpanded);
        compare(backend.calls.length, 0);

        // The painted margin is feedback, not a proxy for any device action.
        mouseClick(frame, first + 1, y);
        verify(menu.actions.savedExpanded);
        compare(backend.calls.length, 0);
        mouseClick(saved, 1, saved.height / 2);
        verify(!menu.actions.savedExpanded);
        verify(!row.visible);
        verify(waitForRendering(frame));
        compare(inventory.contentY, 0, "Collapsing a scrolled inventory clamps its position");
        suite.forceActiveFocus();
        saved.forceActiveFocus(Qt.TabFocusReason);
        tryCompare(saved, "visualFocus", true);
        compare(backend.calls.length, 0);
        keyClick(Qt.Key_Space);
        verify(menu.actions.savedExpanded);
        verify(row.visible);
        compare(backend.calls.length, 0);
        if (data.scrolling) {
            mouseMove(suite, 740, 1080);
            suite.forceActiveFocus();
            verify(waitForRendering(frame));
            inventory.contentY = saved.mapToItem(inventory.contentItem, 0, 0).y + saved.height / 2;
            verify(waitForRendering(frame));
            const clippedRest = grabImage(frame);
            mouseMove(saved, saved.width / 2, saved.height - 3);
            tryCompare(saved, "hovered", true);
            verify(waitForRendering(frame));
            const clippedHover = grabImage(frame);
            const top = Math.round(inventory.mapToItem(frame, 0, 0).y);
            for (let x = 0; x < frame.width; ++x)
                compare(clippedHover.pixel(x, top - 2), clippedRest.pixel(x, top - 2), "Scrolled feedback stays inside the vertical viewport");
            mouseClick(frame, frame.contentPadding + 1, top - 2);
            verify(menu.actions.savedExpanded, "Clipped portion of disclosure cannot receive clicks");
            compare(backend.calls.length, 0);
            suite.forceActiveFocus();
            saved.forceActiveFocus(Qt.TabFocusReason);
            tryVerify(() => saved.mapToItem(inventory, 0, 0).y >= 0);
        }
        menu.closed();
    }
    function test_compact_header_retains_full_switch_pointer_target_data() {
        return [
            {
                tag: "top",
                y: 1
            },
            {
                tag: "bottom",
                y: 43
            }
        ];
    }
    function test_compact_header_retains_full_switch_pointer_target(data) {
        const power = child("wirelessPower");
        mouseClick(power, power.width / 2, data.y);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "power");
    }
    function init() {
        fixture = createTemporaryObject(fixtureComponent, suite);
        verify(fixture);
        panel = fixture.panel;
        backend = fixture.backend;
        actions = panel.actions;
        panel.reset();
        wait(10);
    }
    function cleanup() {
        panel.closed();
    }
    function child(name, parent = panel) {
        // Positioners settle on a rendered frame before pointer hit testing.
        wait(16);
        if (name === "detailsAction") {
            if (!panel.overflow.opened)
                panel.overflow.clicked();
            wait(16);
            const command = findChild(panel.popupHost, name);
            verify(command !== null, name);
            return command;
        }
        let item = findChild(parent, name);
        if (!item && (name.startsWith("wirelessTrust-") || name.startsWith("wirelessForget-"))) {
            const path = name.slice(name.indexOf("-") + 1);
            const more = findChild(panel, "wirelessMore-" + path);
            item = more ? findChild(more.menuContent, name) : null;
        }
        verify(item !== null, name);
        return item;
    }
    function changeAdapter(values) {
        if (values.powered !== undefined && values.powerState === undefined)
            values = Object.assign({
                powerState: values.powered === null ? null : values.powered ? "on" : "off"
            }, values);
        backend.snapshot = Object.assign({}, backend.snapshot, {
            adapters: backend.snapshot.adapters.map(a => Object.assign({}, a, values))
        });
        wait(1);
    }
    function pair(kind = "RequestPinCode") {
        mouseClick(child("bluetoothPair"));
        compare(backend.calls[0].action, "scan");
        backend.discovering = true;
        backend.ack();
        mouseClick(child("bluetoothPrimary-/device/nearby"));
        compare(backend.calls[1].action, "pair");
        backend.prompt = backend.promptFor(kind);
        wait(1);
        tryVerify(() => credential().showing);
    }
    function credential(parent = panel) {
        return child("wirelessCredential-/device/nearby", parent);
    }
    function test_overview_plain_rows_and_explicit_operations() {
        compare(backend.calls.length, 0);
        verify(child("popupHeader").visible);
        compare(child("bluetoothTitle").font.pixelSize, 18);
        verify(!child("bluetoothTitle").font.bold);
        compare(child("bluetoothStatus").text, "");
        compare(child("popupHeader").height, 32);
        for (const path of ["/device/headphones", "/device/keyboard"]) {
            const row = child("wirelessCard-" + path);
            verify(child("wirelessListRow-" + path) instanceof PopupListRow);
            compare(row.background.color.a, 0);
            const name = child("wirelessEntry-" + path);
            verify(name.enabled);
            mouseClick(name);
            compare(backend.calls.length, 0);
        }
        compare(child("wirelessMetadata-/device/headphones").text, "Connected");
        compare(child("wirelessMetadata-/device/keyboard").text, "");
        verify(!child("wirelessMetadata-/device/keyboard").visible);
        const saved = child("wirelessSection-Saved", child("wirelessCard-/device/keyboard").parent.parent.parent);
        verify(saved.visible);
        compare(saved.text, "Saved devices");
        verify(child("bluetoothPrimary-/device/headphones").visible);
        mouseClick(child("bluetoothPrimary-/device/headphones"));
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "disconnect");
        backend.ack();
        compare(backend.calls.length, 1);
        mouseClick(child("bluetoothPrimary-/device/keyboard"));
        compare(backend.calls[1].action, "connect");
    }
    function test_battery_on_connected_line_zero_and_exceptional_status() {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(e => Object.assign({}, e, e.connected ? {
                    battery: 0
                } : {}))
        });
        const name = child("wirelessNameLabel-/device/headphones");
        const battery = child("bluetoothBattery-/device/headphones");
        const prefix = child("bluetoothConnectedPrefix-/device/headphones");
        const primary = child("bluetoothPrimary-/device/headphones");
        compare(battery.percentage, 0);
        compare(prefix.text, "Connected · ");
        verify(battery.visible);
        verify(prefix.mapToItem(panel, 0, 0).y >= name.mapToItem(panel, 0, name.height).y + Style.spaceAttached);
        verify(primary.mapToItem(panel, 0, 0).x >= battery.mapToItem(panel, battery.width, 0).x + 8);
        compare(name.lineCount, 1);
        verify(!name.truncated);
        compare(child("wirelessCard-/device/headphones").height, 44);
        const outline = child("batteryOutline", battery);
        fuzzyCompare(outline.mapToItem(panel, 0, outline.height).y, prefix.mapToItem(panel, 0, prefix.baselineOffset).y, 0.01);
        compare(child("wirelessMetadata-/device/headphones").text, "Connected");
        compare(primary.Accessible.description, "Connected, battery 0%");
        verify(!child("bluetoothBattery-/device/keyboard").visible);
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(e => Object.assign({}, e, e.connected ? {
                    blocked: true
                } : {}))
        });
        compare(child("wirelessMetadata-/device/headphones").text, "Blocked · Unblock with bluetoothctl");
        verify(!primary.enabled);
        backend.ready = false;
        verify(!findChild(panel, "wirelessCard-/device/headphones"));
        verify(!findChild(panel, "bluetoothBattery-/device/headphones"));
        verify(child("bluetoothReading-Observer headphones").visible);
    }
    function test_saved_disclosure_inventory_spacing_and_reset() {
        const saved = child("wirelessSection-Saved", child("wirelessCard-/device/keyboard").parent.parent.parent);
        const row = child("wirelessCard-/device/keyboard");
        const connected = child("wirelessCard-/device/headphones");
        const connectedY = connected.mapToItem(panel, 0, 0).y;
        verify(actions.savedExpanded);
        verify(row.visible);
        compare(row.mapToItem(panel, 0, 0).y - saved.mapToItem(panel, 0, saved.height).y, 12);
        mouseClick(saved);
        verify(!actions.savedExpanded);
        verify(!row.visible);
        compare(connected.mapToItem(panel, 0, 0).y, connectedY);
        compare(panel.dropdownSurface, null);
        compare(backend.calls.length, 0);
        mouseClick(saved);
        verify(row.visible);
        compare(backend.calls.length, 0);
        actions.savedExpanded = false;
        panel.reset();
        verify(actions.savedExpanded);
        verify(row.visible);
        compare(backend.calls.length, 0);
    }
    function test_pair_and_device_pills_own_compact_paint_not_identity() {
        const pair = child("bluetoothPair");
        const primary = child("bluetoothPrimary-/device/headphones");
        for (const command of [pair, primary]) {
            compare(command.height, 32);
            compare(command.background.height, 28);
            verify(command.background.mapToItem(command, 0, 0).y >= 0);
            verify(command.background.mapToItem(command, 0, command.background.height).y <= command.height);
            compare(command.font.pixelSize, 13);
        }
        compare(primary.text, "Disconnect");
        compare(child("bluetoothPrimary-/device/keyboard").text, "Connect");
        compare(child("bluetoothPrimary-/device/keyboard").width, primary.width);
        compare(primary.width, actions.pillWidth);
        compare(pair.tier, "quiet");
        compare(child("wirelessMore-/device/headphones").width, 32);
        compare(pair.parent.objectName, "bluetoothDevicesHeader");
        mouseClick(child("wirelessEntry-/device/headphones"));
        compare(backend.calls.length, 0);
        mouseClick(pair);
        verify(actions.showAvailable);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "scan");
    }
    function test_saved_collapse_preserves_confirmation_and_reorder_identity() {
        const row = child("wirelessCard-/device/keyboard");
        actions.ask("forget", row.entry, null, child("wirelessMore-/device/keyboard"));
        actions.savedExpanded = false;
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.slice().reverse()
        });
        compare(child("wirelessCard-/device/keyboard"), row);
        verify(row.visible);
        compare(actions.confirmation.target, "/device/keyboard");
        compare(backend.calls.length, 0);
    }
    function test_large_inventory_bounded_scroll_and_separate_targets() {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.concat(Array.from({
                length: 12
            }, (_, index) => ({
                        path: "/device/extra-" + index,
                        adapter: "/adapter/one",
                        name: "Device " + index,
                        connected: true,
                        saved: true,
                        trusted: true,
                        blocked: false
                    })))
        });
        const inventory = child("bluetoothInventory");
        verify(inventory.interactive);
        compare(inventory.height, actions.maximumInventoryHeight);
        verify(inventory.contentHeight > inventory.height);
        for (let index = 0; index < 12; ++index) {
            const more = child("wirelessMore-/device/extra-" + index);
            compare(more.mapToItem(panel, more.width, 0).x, panel.width);
        }
        const last = child("bluetoothPrimary-/device/extra-11");
        last.forceActiveFocus(Qt.TabFocusReason);
        wait(40);
        verify(last.mapToItem(inventory, 0, 0).y >= 0);
        verify(last.mapToItem(inventory, 0, last.height).y <= inventory.height);
        compare(backend.calls.length, 0);
        verify(child("detailsAction").visible);
    }
    function test_inventory_edge_fade_tracks_extent_and_preserves_ramp_click() {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.concat(Array.from({
                length: 7
            }, (_, index) => ({
                        path: "/device/fade-" + index,
                        adapter: "/adapter/one",
                        name: "Fade device " + index,
                        connected: true,
                        saved: true,
                        trusted: true,
                        blocked: false
                    })))
        });
        const inventory = child("bluetoothInventory");
        verify(inventory.contentHeight > inventory.height);
        if (inventory.GraphicsInfo.api === GraphicsInfo.Software) {
            skip("Popup edge fade rendering requires the shader backend");
            return;
        }
        const fade = findChild(panel, "popupEdgeFadeEffect");
        verify(fade !== null);
        verify(inventory.layer.enabled);
        verify(!fade.fadeTop);
        verify(fade.fadeBottom);
        inventory.contentY = (inventory.contentHeight - inventory.height) / 2;
        tryVerify(() => fade.fadeTop && fade.fadeBottom);
        inventory.contentY = inventory.contentHeight - inventory.height;
        tryVerify(() => fade.fadeTop && !fade.fadeBottom);
        const primary = child("bluetoothPrimary-/device/fade-0");
        inventory.contentY = 0;
        const primaryY = primary.mapToItem(inventory, 0, primary.height / 2).y;
        inventory.contentY = primaryY - 2;
        tryVerify(() => primary.mapToItem(inventory, 0, primary.height / 2).y < 16);
        const rampPoint = primary.mapToItem(panel, primary.width / 2, primary.height / 2);
        mouseClick(panel, rampPoint.x, rampPoint.y);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "disconnect");
        compare(backend.calls[0].target, "/device/fade-0");
    }
    function test_observed_power_and_unknown() {
        const power = child("wirelessPower");
        compare(power.value, true);
        mouseClick(power);
        compare(backend.calls[0].action, "power");
        compare(backend.calls[0].value, false);
        compare(power.value, false);
        compare(child("bluetoothStatus").text, "Turning off…");
        verify(child("wirelessCard-/device/headphones").visible);
        compare(child("bluetoothPrimary-/device/headphones").Accessible.description, "Waiting: Turning off…");
        backend.ack();
        changeAdapter({
            powered: false
        });
        compare(power.value, false);
        verify(!child("bluetoothPrimary-/device/headphones").enabled);
        changeAdapter({
            powered: null
        });
        compare(power.value, null);
        verify(child("switchUnknown", power).visible);
        verify(!child("switchTrack", power).visible);
        verify(!power.enabled);
        backend.ready = false;
        compare(power.value, null);
        verify(!findChild(panel, "wirelessCard-/device/headphones"));
        compare(child("bluetoothStatus").text, "");
        verify(child("bluetoothReading-Observer headphones").visible);
    }
    function test_two_power_presses_hold_latest_value_and_replay_once() {
        const power = child("wirelessPower");
        mouseClick(power);
        compare(power.value, false);
        verify(power.enabled);
        mouseClick(power);
        compare(power.value, true);
        compare(backend.calls.length, 1);
        compare(child("bluetoothStatus").text, "Turning on…");
        backend.ack();
        compare(backend.calls.length, 2);
        compare(backend.calls[1].value, true);
        compare(power.value, true);
        backend.ack();
        compare(backend.calls.length, 2);
        compare(power.value, true);
        compare(child("bluetoothStatus").text, "");
    }
    function test_three_power_presses_need_no_replay_and_failure_is_under_header() {
        const power = child("wirelessPower");
        mouseClick(power);
        mouseClick(power);
        mouseClick(power);
        compare(power.value, false);
        compare(backend.calls.length, 1);
        backend.ack();
        compare(backend.calls.length, 1);
        compare(power.value, false);
        backend.powerError = "Could not turn Bluetooth on.";
        const error = child("bluetoothPowerError");
        verify(error.visible);
        compare(error.text, backend.powerError);
        verify(error.y >= child("popupHeader").y + child("popupHeader").height);
        if (actions.visible)
            verify(error.y + error.height <= actions.y);
        else
            compare(error.y + error.height, panel.implicitHeight);
    }
    function test_power_press_during_connect_waits_then_sends_once() {
        mouseClick(child("bluetoothPrimary-/device/keyboard"));
        compare(backend.calls[0].action, "connect");
        mouseClick(child("wirelessPower"));
        compare(child("wirelessPower").value, false);
        compare(backend.calls.length, 1);
        verify(child("bluetoothPrimary-/device/headphones").pending);
        backend.ack();
        compare(backend.calls.length, 2);
        compare(backend.calls[1].action, "power");
        compare(backend.calls[1].value, false);
        backend.ack();
        compare(backend.calls.length, 2);
        compare(child("bluetoothStatus").text, "");
        verify(!child("wirelessCard-/device/headphones").visible);
    }
    function test_primary_accessible_names_include_device_and_pending_state() {
        const disconnect = child("bluetoothPrimary-/device/headphones");
        const connect = child("bluetoothPrimary-/device/keyboard");
        compare(disconnect.Accessible.name, "Disconnect " + child("wirelessEntry-/device/headphones").text);
        compare(connect.Accessible.name, "Connect " + child("wirelessEntry-/device/keyboard").text);
        mouseClick(connect);
        compare(connect.text, "Connect");
        wait(Style.pendingDelay + 20);
        compare(connect.label.text, "Connecting…");
        verify(connect.Accessible.name.startsWith("Connect "));
        compare(connect.Accessible.description, "Waiting: Connecting Desk keyboard");
        verify(connect.pending);
        mouseClick(connect);
        compare(backend.calls.length, 1);
    }
    function test_busy_navigation_and_back_modality() {
        backend.busy = true;
        mouseClick(child("bluetoothPair"));
        verify(actions.showAvailable);
        compare(backend.calls.length, 0);
        verify(child("detailsAction").enabled);
        wait(20);
        mouseClick(child("wirelessDiscoveryBack"));
        verify(actions.overview);
        verify(child("bluetoothPair").activeFocus);
        verify(!child("bluetoothPair").visualFocus);
        backend.busy = false;
        mouseClick(child("bluetoothPair"));
        compare(backend.calls.length, 1);
        backend.discovering = true;
        backend.ack();
        wait(30);
        mouseClick(child("wirelessDiscoveryBack"));
        verify(!backend.discovering);
        verify(backend.cancels > 0);
        mouseClick(child("bluetoothPair"));
        backend.ack();
        verify(panel.handleEscape());
        verify(actions.overview);
        tryVerify(() => child("bluetoothPair").visualFocus);
    }
    function test_discovery_reentry_never_sends_stop_and_reads_adapter_search() {
        backend.discovering = true;
        mouseClick(child("bluetoothPair"));
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "scan");
        compare(backend.busy, false);
        compare(child("wirelessSection-Available").text, "Nearby devices");
        changeAdapter({
            scanning: true
        });
        compare(child("wirelessSection-Available").text, "Nearby devices");
        wait(Style.pendingDelay + 20);
        compare(child("bluetoothRefresh").label.text, "Searching…");
        mouseClick(child("wirelessDiscoveryBack"));
        backend.discovering = true;
        mouseClick(child("bluetoothPair"));
        compare(backend.calls.length, 2);
        verify(backend.calls.every(call => call.action === "scan"));
    }
    function test_navigation_search_waits_once_for_readiness_or_write_and_not_after_back() {
        for (const source of ["ready", "busy"]) {
            backend.calls = [];
            backend[source] = source === "busy";
            child("bluetoothPair").clicked();
            compare(backend.calls.length, 0);
            backend[source] = source === "ready";
            tryVerify(() => backend.calls.length === 1);
            compare(backend.calls[0].action, "scan");
            backend.ack();
            wait(0);
            compare(backend.calls.length, 1);
            actions.leaveDiscovery();
            backend.calls = [];
            backend[source] = source === "busy";
            child("bluetoothPair").clicked();
            actions.leaveDiscovery();
            backend[source] = source === "ready";
            wait(0);
            compare(backend.calls.length, 0);
        }
    }
    function test_confirmed_off_is_compact_unknown_is_not_off() {
        const height = panel.implicitHeight;
        changeAdapter({
            powered: false
        });
        verify(!child("wirelessCard-/device/headphones").visible);
        verify(!child("bluetoothPair").visible);
        verify(child("bluetoothOverflow").visible);
        verify(child("detailsAction").visible);
        verify(child("wirelessPower").enabled);
        verify(panel.implicitHeight < height);
        compare(panel.implicitHeight, child("popupHeader").height);
        compare(backend.calls.length, 0);
        backend.ready = false;
        verify(!actions.confirmedOff);
        verify(!findChild(panel, "wirelessCard-/device/headphones"));
        verify(child("bluetoothReading-Observer headphones").visible);
        compare(child("bluetoothStatus").text, "");
        backend.ready = true;
        changeAdapter({
            powered: true
        });
        verify(child("bluetoothPair").visible);
        compare(backend.calls.length, 0);
    }
    function test_power_off_leaves_discovery_and_clears_prompt() {
        pair();
        const field = credential().field;
        field.text = "1234";
        let cleared = false;
        field.textChanged.connect(function () {
            if (field.text === "")
                cleared = true;
        });
        changeAdapter({
            powered: false
        });
        verify(actions.overview);
        verify(cleared);
        compare(backend.prompt, null);
        verify(!backend.discovering);
        tryVerify(() => child("wirelessPower").activeFocus);
        verify(child("detailsAction").visible);
        verify(!child("bluetoothPair").visible);
    }
    function test_pin_identity_refresh_reorder_and_response() {
        pair();
        const row = child("wirelessCard-/device/nearby");
        const field = credential(row).field;
        field.text = "1234";
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.concat([
                {
                    path: "/device/another",
                    adapter: "/adapter/one",
                    name: "Another device",
                    connected: false,
                    saved: false
                }
            ]).reverse()
        });
        wait(1);
        compare(credential(child("wirelessCard-/device/nearby")).field, field);
        verify(!findChild(panel, "wirelessCard-/device/another"), "Arrivals wait while a prompt is open");
        compare(field.text, "1234");
        backend.prompt = backend.promptFor("RequestPinCode", "replacement");
        tryCompare(field, "text", "");
        field.text = "5678";
        mouseClick(credential(row).commitCommand);
        compare(backend.responses, 1);
        compare(backend.lastResponse, "5678");
        compare(field.text, "5678");
        verify(field.readOnly);
    }
    function test_confirmation_accept_and_cancel() {
        pair("RequestConfirmation");
        compare(child("credentialCode", credential()).text, "123456");
        verify(!credential().field.visible);
        mouseClick(credential().commitCommand);
        compare(backend.lastResponse, true);
        backend.prompt = backend.promptFor("RequestConfirmation", "second");
        const cancels = backend.cancels;
        tryVerify(() => credential().showing);
        mouseClick(credential().cancelCommand);
        compare(backend.cancels, cancels + 1);
        compare(backend.prompt, null);
    }
    function test_back_clears_pin_and_advanced_single_clean_handoff() {
        pair();
        credential().field.text = "1234";
        mouseClick(child("wirelessDiscoveryBack"));
        verify(actions.overview);
        compare(backend.prompt, null);
        verify(!backend.discovering);
        verify(!child("bluetoothPair").visualFocus);
        // Start another owned request and leave directly through Advanced.
        mouseClick(child("bluetoothPair"));
        backend.ack();
        mouseClick(child("bluetoothPrimary-/device/nearby"));
        backend.prompt = backend.promptFor("RequestPinCode");
        tryVerify(() => credential().showing);
        const field = credential().field;
        field.text = "9999";
        panel.actionRequested.connect(function () {
            compare(field.text, "");
        });
        mouseClick(child("detailsAction"));
        compare(fixture.handoffs, 1);
        verify(fixture.cleanHandoff);
        compare(backend.releases, 1);
        panel.advanced();
        compare(fixture.handoffs, 1);
    }
    function test_forget_requires_local_confirmation() {
        const row = child("wirelessCard-/device/keyboard");
        mouseClick(child("wirelessMore-/device/keyboard"));
        wait(20);
        mouseClick(child("wirelessForget-/device/keyboard"));
        compare(backend.calls.length, 0);
        compare(child("wirelessConfirmationText", row).text, "Forget Desk keyboard? Pair it again to reconnect.");
        wait(20);
        mouseClick(child("wirelessCancelConfirmation", row));
        compare(backend.calls.length, 0);
        wait(20);
        mouseClick(child("wirelessMore-/device/keyboard"));
        mouseClick(child("wirelessForget-/device/keyboard"));
        wait(20);
        mouseClick(child("wirelessConfirm", row));
        compare(backend.calls[0].action, "forget");
        compare(backend.calls[0].target, "/device/keyboard");
    }
    function test_forget_motion_keeps_confirmation_target_and_cancel_immediate() {
        panel.animationsEnabled = true;
        const row = child("wirelessCard-/device/keyboard");
        const entry = actions.entries.find(entry => entry.path === "/device/keyboard");
        const more = child("wirelessMore-/device/keyboard");
        const motion = findChild(row, "wirelessConfirmationEntrance");
        actions.ask("forget", entry, null, more);
        compare(motion.amount, 0);
        compare(backend.calls.length, 0);
        tryVerify(() => motion.amount > 0 && motion.amount < 1);
        tryCompare(motion, "amount", 1);
        actions.cancelConfirmation();
        compare(actions.confirmation, null);
        verify(!findChild(row, "wirelessConfirm").visible);
        compare(backend.calls.length, 0);
        actions.ask("forget", entry, null, more);
        findChild(row, "wirelessConfirm").clicked();
        compare(backend.calls[0].action, "forget");
        compare(backend.calls[0].target, entry.path);
        panel.animationsEnabled = false;
        compare(motion.amount, 1);
    }
    function test_loss_clears_secrets_data() {
        return [
            {
                tag: "device",
                loss: "device"
            },
            {
                tag: "adapter",
                loss: "adapter"
            },
            {
                tag: "controller",
                loss: "controller"
            },
            {
                tag: "lease",
                loss: "lease"
            },
            {
                tag: "freshness",
                loss: "freshness"
            }
        ];
    }
    function test_loss_clears_secrets(data) {
        pair();
        const field = credential().field;
        field.text = "1234";
        if (data.loss === "device")
            backend.snapshot = Object.assign({}, backend.snapshot, {
                entries: backend.snapshot.entries.filter(e => e.path !== "/device/nearby")
            });
        else if (data.loss === "adapter")
            backend.snapshot = {
                adapters: [],
                entries: []
            };
        else if (data.loss === "controller")
            panel.controller = null;
        else if (data.loss === "lease")
            backend.lease = "other-owner";
        else
            backend.ready = false;
        if (data.loss === "device") {
            verify(actions.prompt !== null);
            compare(field.text, "1234");
        } else
            compare(actions.prompt, null);
        compare(backend.responses, 0);
        if (data.loss === "lease" || data.loss === "freshness")
            compare(field.text, "");
        if (data.loss === "controller")
            compare(backend.lease, "");
    }
    function test_adapter_selection_preserved() {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            adapters: backend.snapshot.adapters.concat([
                {
                    path: "/adapter/two",
                    name: "Second adapter",
                    powered: true
                }
            ])
        });
        panel.reset();
        compare(actions.adapterPath, "/adapter/one");
        backend.snapshot = Object.assign({}, backend.snapshot, {
            adapters: backend.snapshot.adapters.slice().reverse()
        });
        compare(actions.adapterPath, "/adapter/one");
        actions.adapterPath = "";
        panel.reset();
        compare(actions.adapterPath, "");
        verify(child("wirelessAdapters").visible);
        verify(!child("wirelessAdapters").background.visible);
        compare(backend.calls.length, 0);
    }
    function test_geometry_data() {
        return [
            {
                tag: "304",
                width: 304,
                enlarged: false
            },
            {
                tag: "328",
                width: 328,
                enlarged: false
            },
            {
                tag: "304-large",
                width: 304,
                enlarged: true
            },
            {
                tag: "328-large",
                width: 328,
                enlarged: true
            }
        ];
    }
    function test_geometry(data) {
        fixture.width = data.width + 32;
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(e => Object.assign({}, e, {
                    name: "Very long Bluetooth device name with a verylongunbrokendevicenamefortesting"
                }))
        });
        if (data.enlarged) {
            child("wirelessNameLabel-/device/headphones").font.pixelSize = 23;
            child("bluetoothPrimary-/device/headphones").font.pixelSize = 23;
        }
        wait(100);
        compare(panel.width, data.width);
        compare(panel.x, 16);
        const row = child("wirelessCard-/device/headphones");
        const name = child("wirelessNameLabel-/device/headphones");
        const metadata = child("wirelessMetadata-/device/headphones");
        const primary = child("bluetoothPrimary-/device/headphones");
        const namePoint = name.mapToItem(panel, 0, 0);
        compare(namePoint.x, 0);
        verify(namePoint.x + name.width <= panel.width);
        compare(name.lineCount, 1);
        verify(name.truncated);
        compare(child("wirelessEntry-/device/headphones").Accessible.name, name.text);
        if (!data.enlarged)
            compare(row.height, 44);
        verify(name.height >= name.implicitHeight);
        if (metadata.visible)
            verify(metadata.mapToItem(panel, 0, 0).y >= namePoint.y + name.height, "name bottom " + (namePoint.y + name.height) + ", metadata top " + metadata.mapToItem(panel, 0, 0).y);
        const primaryPoint = primary.mapToItem(panel, 0, 0);
        const more = child("wirelessMore-/device/headphones");
        verify(name.width >= row.availableWidth * 0.30);
        verify(primaryPoint.x >= namePoint.x + name.width + 8);
        verify(primaryPoint.x + primary.width <= more.mapToItem(panel, 0, 0).x - 8);
        verify(more.mapToItem(panel, 0, 0).x >= namePoint.x + name.width + 8);
        verify(more.mapToItem(panel, more.width, 0).x <= panel.width);
        verify(primary.height >= 24);
        if (!data.enlarged) {
            compare(primary.font.pixelSize, 13);
            verify(primary.height < 40);
        }
        compare(primary.label.mapToItem(primary, 0, 0).x, Style.popupDetailInset);
        verify(primary.label.height >= primary.label.implicitHeight);
        if (!data.enlarged)
            compare(primary.label.lineCount, 1);
        verify(primary.label.mapToItem(primary, primary.label.width, 0).x <= primary.width - Style.popupDetailInset);
        compare(row.background.color.a, 0);
        compare(panel.popupRadius, Style.popupOuterRadius);
        panel.cornerScale = 0;
        compare(panel.popupRadius, 0);
        compare(primary.background.radius, 0);
    }
    function test_compact_primary_keyboard_data() {
        return [
            {
                tag: "enter",
                key: Qt.Key_Return
            },
            {
                tag: "keypad-enter",
                key: Qt.Key_Enter
            },
            {
                tag: "space",
                key: Qt.Key_Space
            }
        ];
    }
    function test_compact_primary_keyboard(data) {
        compare(backend.calls.length, 0);
        const primary = child("bluetoothPrimary-/device/headphones");
        mouseMove(suite, suite.width - 1, suite.height - 1);
        wait(20);
        verify(primary.background.color.a > 0);
        primary.forceActiveFocus(Qt.TabFocusReason);
        keyClick(data.key);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "disconnect");
        verify(panel.handleEscape());
        wait(30);
        verify(primary.activeFocus);
        verify(primary.visualFocus);
    }
    function test_connected_unsaved_has_inline_disconnect() {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(e => Object.assign({}, e, e.connected ? {
                    saved: false
                } : {}))
        });
        verify(child("bluetoothPrimary-/device/headphones").visible);
        compare(backend.calls.length, 0);
        const primary = child("bluetoothPrimary-/device/headphones");
        compare(primary.text, "Disconnect");
        mouseClick(primary);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].target, "/device/headphones");
        compare(backend.calls[0].action, "disconnect");
    }
    function test_primary_resolves_fresh_state_before_dispatch() {
        const row = child("wirelessCard-/device/keyboard");
        const stale = row.entry;
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(e => e.path === stale.path ? Object.assign({}, e, {
                    connected: true
                }) : e)
        });
        row.entry = stale;
        row.activate();
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "disconnect");
        compare(backend.calls[0].target, stale.path);
        row.activate();
        compare(backend.calls.length, 1);
    }
    function test_unknown_disables_writes_without_stale_status() {
        backend.ready = false;
        compare(child("bluetoothStatus").text, "");
        for (const path of ["/device/headphones", "/device/keyboard"]) {
            verify(!findChild(panel, "wirelessCard-" + path));
        }
        verify(child("bluetoothReading-Observer headphones").visible);
        verify(!child("wirelessPower").enabled);
        mouseClick(child("bluetoothFallbackAction"));
        verify(actions.showAvailable);
        verify(!child("bluetoothRefresh").enabled);
        compare(backend.calls.length, 0);
    }
    function test_unknown_power_blocks_secondary_mutations() {
        changeAdapter({
            powered: null
        });
        mouseClick(child("wirelessMore-/device/keyboard"));
        verify(!child("wirelessTrust-/device/keyboard").enabled);
        verify(!child("wirelessForget-/device/keyboard").enabled);
        mouseClick(child("wirelessTrust-/device/keyboard"));
        compare(actions.confirmation, null);
        compare(backend.calls.length, 0);
    }
    function test_operation_pending_inherits_animation_optout_live() {
        const pending = child("wirelessOperationPending");
        compare(pending.animationsEnabled, false);
        panel.animationsEnabled = true;
        compare(pending.animationsEnabled, true);
        panel.animationsEnabled = false;
        compare(pending.animationsEnabled, false);
    }
    function test_prompt_cancel_restores_visible_inline_pair() {
        pair();
        const field = credential().field;
        field.text = "1234";
        verify(panel.handleEscape());
        wait(40);
        compare(field.text, "");
        const primary = child("bluetoothPrimary-/device/nearby");
        verify(primary.visible);
        const row = child("wirelessCard-/device/nearby");
        verify(row.activeFocus);
    }
    function test_trust_remains_secondary_and_confirmed() {
        mouseClick(child("wirelessMore-/device/keyboard"));
        mouseClick(child("wirelessTrust-/device/keyboard"));
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "trust");
        compare(backend.calls[0].target, "/device/keyboard");
        compare(backend.calls[0].value, false);
        const more = child("wirelessMore-/device/keyboard");
        verify(more.opened);
        wait(Style.pendingDelay + 20);
        compare(child("wirelessTrust-/device/keyboard").label.text, "Removing trust…");
        backend.ack();
        verify(!more.opened);
        verify(more.activeFocus);
    }
    function test_pending_verbs_and_peer_blocking_start_at_distinct_frames() {
        const connect = child("bluetoothPrimary-/device/keyboard");
        const disconnect = child("bluetoothPrimary-/device/headphones");
        const width = connect.width;
        mouseClick(connect);
        compare(connect.label.text, "Connect");
        verify(connect.pending && disconnect.pending);
        compare(disconnect.label.color, PopupStyle.foreground);
        mouseClick(disconnect);
        compare(backend.calls.length, 1);
        wait(Style.pendingDelay + 20);
        compare(connect.label.text, "Connecting…");
        compare(disconnect.label.color, PopupStyle.disabledText);
        compare(disconnect.Accessible.description, "Waiting: Connecting Desk keyboard");
        compare(connect.width, width);
        compare(disconnect.width, width);
        backend.ack();
        mouseClick(disconnect);
        wait(Style.pendingDelay + 20);
        compare(disconnect.label.text, "Disconnecting…");
        compare(disconnect.width, width);
    }
    function test_forget_confirmation_clears_menu_rect_and_keeps_focus_group() {
        const more = child("wirelessMore-/device/keyboard");
        mouseClick(more);
        const menuItem = child("wirelessForget-/device/keyboard");
        const rect = menuItem.mapToItem(null, Qt.rect(0, 0, menuItem.width, menuItem.height));
        mouseClick(menuItem);
        const row = child("wirelessCard-/device/keyboard");
        const confirm = child("wirelessConfirm", row);
        const cancel = child("wirelessCancelConfirmation", row);
        verify(!more.opened);
        verify(cancel.activeFocus);
        compare(cancel.tier, "quiet");
        compare(confirm.tier, "direct");
        const verb = confirm.mapToItem(null, Qt.rect(0, 0, confirm.width, confirm.height));
        verify(verb.y >= rect.y + rect.height || verb.x >= rect.x + rect.width || verb.x + verb.width <= rect.x);
        keyClick(Qt.Key_Right);
        verify(confirm.activeFocus);
        keyClick(Qt.Key_Left);
        verify(cancel.activeFocus);
        keyClick(Qt.Key_Escape);
        if (actions.confirmation)
            verify(panel.handleEscape());
        verify(more.activeFocus);
        compare(actions.confirmation, null);
    }
    function test_open_confirmation_and_menu_verbs_refuse_during_other_writes() {
        const row = child("wirelessCard-/device/headphones");
        actions.ask("forget", row.entry, null, child("wirelessMore-/device/headphones"));
        mouseClick(child("bluetoothPrimary-/device/keyboard"));
        const confirm = child("wirelessConfirm", row);
        verify(confirm.pending);
        mouseClick(confirm);
        verify(actions.confirmation !== null);
        const more = child("wirelessMore-/device/keyboard");
        mouseClick(more);
        const trust = child("wirelessTrust-/device/keyboard");
        mouseClick(trust);
        compare(backend.calls.length, 1);
        wait(Style.pendingDelay + 20);
        compare(confirm.label.color, PopupStyle.disabledText);
        compare(trust.label.color, PopupStyle.disabledText);
        compare(trust.label.text, "Remove trust");
        compare(trust.Accessible.description, "Waiting: Connecting Desk keyboard");
        backend.ack();
        more.closeDropdown();
        mouseClick(confirm);
        compare(backend.calls.length, 2);
        compare(backend.calls[1].action, "forget");
        mouseClick(child("bluetoothPrimary-/device/keyboard"));
        compare(backend.calls.length, 2);
        compare(child("bluetoothPrimary-/device/keyboard").Accessible.description, "Waiting: Forgetting Studio headphones");
    }
    function test_trust_menu_closes_without_cancelling_request_data() {
        return [
            {
                tag: "escape",
                escape: true
            },
            {
                tag: "outside",
                escape: false
            }
        ];
    }
    function test_trust_menu_closes_without_cancelling_request(data) {
        const more = child("wirelessMore-/device/keyboard");
        mouseClick(more);
        mouseClick(child("wirelessTrust-/device/keyboard"));
        const cancels = backend.cancels;
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.slice()
        });
        verify(more.opened);
        if (data.escape)
            verify(panel.handleEscape());
        else
            mouseClick(suite, suite.width - 1, suite.height - 1);
        verify(!more.opened);
        compare(backend.cancels, cancels);
        verify(backend.busy);
        const peer = child("bluetoothPrimary-/device/headphones");
        mouseClick(peer);
        compare(backend.calls.length, 1);
        compare(peer.Accessible.description, "Waiting: Removing trust from Desk keyboard");
        backend.ack();
        verify(!peer.pending);
    }
    function test_failure_line_keeps_identity_and_pill_geometry_data() {
        return [
            {
                tag: "connect",
                action: "connect",
                path: "/device/keyboard",
                text: "Could not connect."
            },
            {
                tag: "disconnect",
                action: "disconnect",
                path: "/device/headphones",
                text: "Could not disconnect."
            },
            {
                tag: "trust",
                action: "trust",
                path: "/device/keyboard",
                text: "Could not change trust."
            }
        ];
    }
    function test_failure_line_keeps_identity_and_pill_geometry(data) {
        const name = child("wirelessNameLabel-" + data.path);
        const pill = child("bluetoothPrimary-" + data.path);
        const nameY = name.mapToItem(panel, 0, 0).y;
        const pillY = pill.mapToItem(panel, 0, 0).y;
        actions.request(data.action, data.path, true);
        backend.errorText = "Synthetic failure";
        backend.ack();
        const error = child("bluetoothRowError-" + data.path);
        verify(error.visible);
        compare(error.text, data.text);
        compare(error.lineCount, 1);
        verify(error.implicitWidth <= error.width);
        compare(error.color, PopupStyle.error);
        compare(name.mapToItem(panel, 0, 0).y, nameY);
        compare(pill.mapToItem(panel, 0, 0).y, pillY);
    }
    function test_empty_main_view_is_current_adapter_only() {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: []
        });
        compare(child("bluetoothDevicesHeading").text, "Devices");
        compare(child("bluetoothDevicesHeading").font.pixelSize, Style.groupHeadingSize);
        compare(child("bluetoothDevicesHeading").font.weight, Style.groupHeadingWeight);
        const empty = child("bluetoothEmptyDevices");
        verify(empty.visible);
        compare(empty.text, "No paired devices");
        compare(empty.color, PopupStyle.secondary);
        verify(!empty.activeFocusOnTab);
        verify(!child("bluetoothInventoryDivider").visible);
        verify(child("bluetoothPair").enabled);
        backend.ready = false;
        verify(!empty.visible);
        backend.ready = true;
        backend.snapshot = {
            adapters: [],
            entries: []
        };
        verify(!empty.visible);
        verify(!child("bluetoothDevicesHeader").visible);
    }
    function test_long_forget_failure_stays_in_name_column_with_full_accessible_text() {
        actions.request("forget", "/device/keyboard", null);
        const message = "Synthetic forget failure with a very long explanation that cannot fit the name column";
        backend.errorText = message;
        backend.ack();
        const error = child("bluetoothRowError-/device/keyboard");
        verify(error.visible);
        verify(error.truncated);
        compare(error.elide, Text.ElideRight);
        compare(error.lineCount, 1);
        compare(error.text, message);
        compare(error.Accessible.name, message);
        compare(error.width, child("wirelessNameLabel-/device/keyboard").width);
    }
    function test_regroup_blocks_second_pointer_click_until_platform_interval() {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(item => Object.assign({}, item, {
                    connected: item.path !== "/device/nearby"
                }))
        });
        const first = child("bluetoothPrimary-/device/headphones");
        const point = first.mapToItem(panel, first.width / 2, first.height / 2);
        mouseClick(panel, point.x, point.y);
        compare(backend.calls.length, 1);
        verify(actions.lastPointerAt > 0, "Inventory records the pointer press");
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(item => item.path === "/device/headphones" ? Object.assign({}, item, {
                    connected: false
                }) : item)
        });
        backend.ack();
        wait(20);
        verify(child("bluetoothRegroupGuard").running, "Regroup arms the platform-interval guard");
        mouseClick(panel, point.x, point.y);
        compare(backend.calls.length, 1);
        wait(actions.platformHints.mouseDoubleClickInterval + 20);
        mouseClick(panel, point.x, point.y);
        compare(backend.calls.length, 2);
        compare(backend.calls[1].target, "/device/keyboard");
    }
    function test_discovery_refresh_attaches_to_list_and_back_restores_pair() {
        mouseClick(child("bluetoothPair"));
        backend.ack();
        wait(actions.platformHints.mouseDoubleClickInterval + 20);
        const refresh = child("bluetoothRefresh");
        const row = child("wirelessCard-/device/nearby");
        verify(refresh.mapToItem(panel, 0, refresh.height).y <= row.mapToItem(panel, 0, 0).y);
        mouseClick(refresh);
        compare(backend.calls.length, 2);
        compare(backend.calls[1].action, "scan");
        mouseClick(child("wirelessDiscoveryBack"));
        verify(child("bluetoothPair").activeFocus);
        verify(!child("bluetoothPair").visualFocus);
    }
    function test_footer_grouping_data() {
        return test_geometry_data();
    }
    function test_footer_grouping(data) {
        fixture.width = data.width + 32;
        const pair = child("bluetoothPair");
        const advanced = child("detailsAction");
        if (data.enlarged) {
            pair.font.pixelSize = 20;
            advanced.font.pixelSize = 18;
        }
        wait(60);
        verify(panel.dropdownSurface !== null);
        compare(pair.mapToItem(panel, pair.width, 0).x, panel.width);
        verify(pair.mapToItem(panel, 0, pair.height).y <= child("wirelessCard-/device/headphones").mapToItem(panel, 0, 0).y);
        verify(advanced.width > 0);
        compare(pair.text, "Pair device");
        compare(advanced.text, "Bluetooth settings");
        verify(pair.width < panel.width);
        verify(pair.height >= 32);
        compare(pair.label.lineCount, 1);
        compare(pair.label.mapToItem(pair, 0, 0).x, 0);
        if (!data.enlarged)
            compare(pair.font.pixelSize, 13);
        mouseMove(suite, suite.width - 1, suite.height - 1);
        wait(20);
        compare(pair.background.color.a, 0);
        compare(advanced.background.color.a, 0);
        verify(advanced.height >= Style.popupCommandHeight);
        panel.cornerScale = 0;
        compare(pair.background.radius, 0);
        compare(advanced.background.radius, 0);
    }
    function test_pair_command_keyboard_data() {
        return [
            {
                tag: "return",
                key: Qt.Key_Return
            },
            {
                tag: "enter",
                key: Qt.Key_Enter
            },
            {
                tag: "space",
                key: Qt.Key_Space
            }
        ];
    }
    function test_pair_command_keyboard(data) {
        const pair = child("bluetoothPair");
        pair.forceActiveFocus(Qt.TabFocusReason);
        keyClick(data.key);
        verify(actions.showAvailable);
        compare(backend.calls.length, 1);
        compare(backend.calls[0].action, "scan");
        compare(backend.calls[0].target, "/adapter/one");
        tryVerify(() => child("wirelessCard-/device/nearby").visualFocus);
    }
    function test_controller_null_advanced_fallback() {
        panel.controller = null;
        const advanced = child("detailsAction");
        verify(advanced.visible);
        verify(panel.dropdownSurface !== null);
        mouseClick(advanced);
        compare(fixture.handoffs, 1);
    }
    function test_pairing_preserves_full_width_inline_prompt() {
        pair();
        const row = child("wirelessCard-/device/nearby");
        const name = child("wirelessNameLabel-/device/nearby");
        const field = credential(row).field;
        verify(!child("bluetoothPrimary-/device/nearby").visible);
        compare(field.mapToItem(row, 0, 0).x, 0);
        compare(field.width, row.width);
        verify(field.mapToItem(row, 0, 0).y > name.mapToItem(row, 0, name.height).y);
    }
}
