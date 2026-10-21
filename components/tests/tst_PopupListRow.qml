import QtQuick
import QtTest
import ".."
import "../PanelStyle.js" as Style

Item {
    id: fixture
    width: 420
    height: 600
    Rectangle {
        anchors.fill: parent
        color: Style.surface
    }
    Component {
        id: rowComponent
        PopupListRow {
            x: 24
            y: 24
            width: 328
            text: "Network name"
            statusText: "Password required"
            animationsEnabled: false
        }
    }
    Component {
        id: spyComponent
        SignalSpy {
            signalName: "activated"
        }
    }
    TextInput {
        id: promptField
        x: 24
        y: 350
        width: 200
        height: 32
    }
    TestCase {
        id: tests
        name: "PopupListRow"
        when: windowShown
        function row(properties) {
            return createTemporaryObject(rowComponent, fixture, properties || {});
        }
        function actions() {
            return [
                {
                    text: "Forget network",
                    action: function () {}
                }
            ];
        }
        function test_option_slots_keep_name_width_with_and_without_menu() {
            const item = row();
            const width = item.nameLabel.width;
            compare(item.readingWidth, 16);
            compare(item.laneWidth, 32);
            item.actions = actions();
            compare(item.nameLabel.width, width);
            compare(item.menu.x + item.menu.width, item.width);
            compare(item.Accessible.name, item.text);
            item.current = true;
            verify(item.Accessible.checkable && item.Accessible.checked);
            verify(item.menu.Accessible.ignored);
            compare(item.menu.text, "⋮");
        }
        function test_overflow_never_chooses_and_escape_returns_pointer_modality() {
            const item = row({
                actions: actions()
            });
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: item
            });
            mouseClick(item.menu);
            tryCompare(item.menu, "opened", true);
            compare(spy.count, 0);
            keyClick(Qt.Key_Escape);
            tryCompare(item.menu, "opened", false);
            tryCompare(item, "activeFocus", true);
            verify(!item.visualFocus);
            compare(spy.count, 0);
        }
        function test_context_inputs_open_one_menu_and_restore_keyboard_focus() {
            const item = row({
                actions: actions()
            });
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: item
            });
            for (const key of [Qt.Key_Menu, Qt.Key_F10]) {
                item.forceActiveFocus(Qt.TabFocusReason);
                keyClick(key, key === Qt.Key_F10 ? Qt.ShiftModifier : Qt.NoModifier);
                tryCompare(item.menu, "opened", true);
                keyClick(Qt.Key_Escape);
                tryCompare(item, "activeFocus", true);
                verify(item.visualFocus);
            }
            mouseClick(item, 4, 20, Qt.RightButton);
            tryCompare(item.menu, "opened", true);
            keyClick(Qt.Key_Escape);
            tryCompare(item, "activeFocus", true);
            compare(spy.count, 0);
        }
        function test_menu_action_keeps_focus_in_the_prompt_it_opens() {
            const item = row({
                actions: [
                    {
                        text: "Open prompt",
                        action: () => promptField.forceActiveFocus(Qt.OtherFocusReason)
                    }
                ]
            });
            item.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Menu);
            tryCompare(item.menu, "opened", true);
            mouseClick(findChild(item.menu.menuContent, "overflowAction"));
            tryCompare(item.menu, "opened", false);
            wait(20);
            verify(promptField.activeFocus);
            verify(!item.activeFocus);
        }
        function test_fresh_keys_choose_once_and_inert_options_remain_focusable() {
            const item = row();
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: item
            });
            item.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Return);
            compare(spy.count, 1);
            keyClick(Qt.Key_Space);
            compare(spy.count, 2);
            for (const key of [Qt.Key_Return, Qt.Key_Space])
                item.handleKey({
                    key: key,
                    modifiers: Qt.NoModifier,
                    isAutoRepeat: true,
                    accepted: false
                });
            compare(spy.count, 2);
            item.inert = true;
            item.forceActiveFocus(Qt.TabFocusReason);
            verify(item.activeFocus);
            keyClick(Qt.Key_Return);
            mouseClick(item, 4, 20);
            compare(spy.count, 2);
            compare(item.opacity, 1);
        }
        function test_pending_delay_keeps_name_and_confirmed_mark_and_refuses_repeat() {
            const item = row({
                current: true,
                pendingText: "Joining…"
            });
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: item
            });
            item.pending = true;
            compare(item.statusLabel.text, "Password required");
            wait(80);
            item.pending = false;
            wait(150);
            compare(item.statusLabel.text, "Password required");
            item.pending = true;
            wait(150);
            compare(item.statusLabel.text, "Password required");
            tryCompare(item.statusLabel, "text", "Joining…");
            compare(item.nameLabel.text, item.text);
            verify(item.Accessible.checked);
            verify(item.Accessible.description.includes("Pending"));
            compare(item.nameLabel.opacity, 1);
            mouseClick(item, 4, 20);
            item.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Return);
            compare(spy.count, 0);
            wait(400);
            compare(item.statusLabel.text, "Joining…");
            item.pending = false;
            compare(item.statusLabel.text, "Password required");
            keyClick(Qt.Key_Return);
            compare(spy.count, 1);
        }
        function test_failure_replaces_option_line_and_reading_is_not_repeated() {
            const item = row({
                statusText: "Password required · strong signal",
                readingText: "strong signal"
            });
            compare(item.Accessible.description, item.statusText);
            item.errorText = "Could not connect.";
            compare(item.statusLabel.text, item.errorText);
            compare(item.statusLabel.color, PopupStyle.error);
            compare(item.statusLabel.wrapMode, Text.NoWrap);
            compare(item.Accessible.description, "Could not connect. · strong signal");
        }
        function test_elision_tooltip_and_inset_ring() {
            const item = row();
            verify(!item.nameLabel.truncated);
            verify(item.tooltip.suppressed);
            item.text = "A very long network name ".repeat(8);
            verify(item.nameLabel.truncated);
            verify(!item.tooltip.suppressed);
            compare(item.tooltip.text, item.text);
            item.forceActiveFocus(Qt.TabFocusReason);
            const ring = findChild(item.background, "popupFocusRing");
            verify(ring.visible);
            compare(ring.border.width, Style.focusRingWidth);
            compare(ring.x, Style.focusRingInset);
            compare(ring.y, Style.focusRingInset);
        }
        function test_rest_hover_press_brighten_and_menu_hover_leaves_row_at_rest() {
            const item = row({
                actions: actions()
            });
            fixture.forceActiveFocus(Qt.OtherFocusReason);
            mouseMove(fixture, 410, 590);
            verify(waitForRendering(fixture));
            function light() {
                const image = grabImage(fixture);
                return image.red(item.x + 4, item.y + item.height - 3);
            }
            const rest = light();
            mouseMove(item, 4, item.height - 3);
            verify(waitForRendering(fixture));
            const hover = light();
            mousePress(item, 4, item.height - 3);
            verify(waitForRendering(fixture));
            const press = light();
            mouseRelease(item, 4, item.height - 3);
            verify(rest < hover && hover < press);
            mouseMove(item.menu, 16, 16);
            compare(item.pointerMotion.hoverAmount, 0);
            compare(item.pointerMotion.pressAmount, 0);
        }
        function test_action_lanes_end_at_content_edge_and_lone_row_runs_command() {
            const item = row({
                variant: "action",
                commandText: "Connect",
                commandWidth: 90,
                actions: actions()
            });
            compare(item.command.x + item.command.width + Style.spaceRelated, item.menu.x);
            compare(item.menu.x + item.menu.width, item.width);
            item.lane = "command";
            compare(item.command.x + item.command.width, item.width);
            compare(item.laneWidth, 0);
            verify(!item.menu.visible);
            verify(!item.command.activeFocusOnTab);
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: item
            });
            item.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Return);
            compare(spy.count, 1);
            verify(findChild(item.command.background, "loneCommandFocusRing").visible);
        }
        function test_action_reserves_progressive_width_at_rest_and_waits_for_dispatch() {
            const item = row({
                variant: "action",
                lane: "command",
                commandText: "Connect",
                commandPendingText: "Connecting…",
                inFlight: false
            });
            const width = item.command.width;
            const nameWidth = item.nameLabel.width;
            item.pending = true;
            wait(250);
            compare(item.command.label.text, "Connect");
            compare(item.command.width, width);
            compare(item.nameLabel.width, nameWidth);
            item.inFlight = true;
            tryCompare(item.command.label, "text", "Connecting…");
            compare(item.command.width, width);
            compare(item.nameLabel.width, nameWidth);
            item.pending = false;
            compare(item.command.label.text, "Connect");
            compare(item.command.width, width);
        }
        function test_action_feedback_grows_down_without_moving_name_or_command_data() {
            return [
                {
                    tag: "single",
                    statusText: ""
                },
                {
                    tag: "connected",
                    statusText: "Connected"
                }
            ];
        }
        function test_action_feedback_grows_down_without_moving_name_or_command(data) {
            const item = row({
                variant: "action",
                statusText: data.statusText,
                commandText: "Connect",
                commandWidth: 90
            });
            const nameY = item.nameLabel.mapToItem(item, 0, 0).y;
            const commandY = item.command.y;
            const height = item.height;
            item.errorText = "Could not connect.";
            compare(item.nameLabel.mapToItem(item, 0, 0).y, nameY);
            compare(item.command.y, commandY);
            compare(item.height, height + item.errorLabel.implicitHeight);
            compare(item.errorLabel.wrapMode, Text.NoWrap);
        }
        function test_action_disambiguator_keeps_single_line_rest_geometry() {
            const item = row({
                variant: "action",
                statusText: "",
                commandText: "Connect"
            });
            const y = item.nameLabel.mapToItem(item, 0, 0).y;
            const commandY = item.command.y;
            const height = item.height;
            item.statusText = "Device address";
            compare(item.nameLabel.mapToItem(item, 0, 0).y, y);
            compare(item.command.y, commandY);
            compare(item.height, height + item.statusLabel.implicitHeight);
        }
        function test_observed_status_uses_its_current_rest_form_without_feedback_growth() {
            const item = row({
                variant: "action",
                statusSource: "observation",
                statusText: "",
                commandText: "Connect"
            });
            const height = item.height;
            const singleY = item.nameLabel.mapToItem(item, 0, 0).y;
            item.statusText = "Unknown";
            verify(item.nameLabel.mapToItem(item, 0, 0).y < singleY);
            compare(item.height, height);
            item.statusText = "";
            compare(item.nameLabel.mapToItem(item, 0, 0).y, singleY);
            compare(item.height, height);
            item.errorText = "Could not connect.";
            compare(item.nameLabel.mapToItem(item, 0, 0).y, singleY);
            compare(item.height, height + item.errorLabel.implicitHeight);
        }
        function test_unknown_variant_warns_and_draws_nothing() {
            ignoreWarning("PopupListRow: unknown variant invalid");
            const item = row({
                variant: "invalid"
            });
            verify(!item.visible);
            compare(item.implicitHeight, 0);
        }
    }
}
