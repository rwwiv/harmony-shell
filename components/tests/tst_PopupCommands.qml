import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".." as Shared
import "../PopupPalette.js" as Palette

Controls.Control {
    id: fixture
    width: 400
    height: 240
    Component {
        id: commandComponent
        Shared.PopupCommand {
            width: 328
            text: "Details"
            disclosure: true
            animationsEnabled: false
            trailingComponent: Rectangle {
                implicitWidth: 12
                implicitHeight: 12
            }
        }
    }
    TestCase {
        name: "PopupCommands"
        when: windowShown
        property var command
        SignalSpy {
            id: activated
            signalName: "clicked"
        }
        function init() {
            failOnWarning(/TypeError|Binding loop/);
            command = createTemporaryObject(commandComponent, fixture);
            verify(command !== null);
            verify(waitForRendering(command));
            activated.target = command;
            activated.clear();
            fixture.forceActiveFocus();
            mouseMove(fixture, 390, 230);
        }
        function cleanup() {
            Shared.PopupStyle.palette = Palette.defaults();
        }
        function test_flat_keeps_target_but_aligns_content_without_filled_inset() {
            const geometry = Qt.size(command.width, command.height);
            compare(command.flat, false);
            compare(command.background.color, Shared.PopupStyle.buttonFill);
            command.flat = true;
            compare(command.background.color.a, 0);
            compare(Qt.size(command.width, command.height), geometry);
            compare(command.leftPadding, 0);
            compare(command.rightPadding, 0);
            command.horizontalAlignment = Text.AlignLeft;
            verify(waitForRendering(command));
            compare(command.label.mapToItem(command, 0, 0).x, 0);
            compare(command.height, 40);
            command.expanded = true;
            verify(command.Accessible.checked);
            compare(command.background.color.a, 0);
            compare(activated.count, 0);
        }
        function test_flat_and_filled_keep_keyboard_and_pointer_feedback_data() {
            return [
                {
                    tag: "flat",
                    flat: true
                },
                {
                    tag: "filled",
                    flat: false
                }
            ];
        }
        function test_flat_and_filled_keep_keyboard_and_pointer_feedback(data) {
            command.flat = data.flat;
            command.forceActiveFocus(Qt.TabFocusReason);
            compare(command.background.color, data.flat ? Shared.PopupStyle.quietFocus : Shared.PopupStyle.buttonColor(true, false, true, false, 1));
            keyClick(Qt.Key_Return);
            compare(activated.count, 1);
            mouseClick(command, command.width / 2, command.height / 2);
            compare(activated.count, 2);
            verify(!command.visualFocus);
            mouseMove(fixture, 390, 230);
            compare(command.background.color, data.flat ? Qt.color("transparent") : Shared.PopupStyle.buttonFill);
            mouseMove(command, 4, 4);
            compare(command.background.color, data.flat ? Shared.PopupStyle.hoverFill : Shared.PopupStyle.buttonHover);
            if (data.flat)
                compare(command.textColor, Shared.PopupStyle.quietHoverText);
            command.enabled = false;
            compare(command.background.color, data.flat ? Qt.color("transparent") : Shared.PopupStyle.disabledFill);
            mouseClick(command, command.width / 2, command.height / 2);
            compare(activated.count, 2);
        }
        function test_flat_live_palette_has_neutral_visible_focus() {
            command.flat = true;
            const palette = JSON.parse(JSON.stringify(Palette.defaults()));
            palette.button.focus = "#554433";
            palette.button.opacity = 0.2;
            Shared.PopupStyle.palette = palette;
            compare(command.background.color.a, 0);
            command.forceActiveFocus(Qt.TabFocusReason);
            compare(command.background.color, Shared.PopupStyle.quietFocus);
            fuzzyCompare(command.background.color.a, 0.03, 0.001);
        }
        function test_flat_wrapped_label_and_icon_center_together() {
            command.flat = true;
            command.width = 190;
            command.text = "Long information disclosure";
            verify(waitForRendering(command));
            const label = command.label;
            const trailing = findChild(command, "commandTrailing");
            const left = label.mapToItem(command, 0, 0).x;
            const right = trailing.mapToItem(command, trailing.width, 0).x;
            fuzzyCompare((left + right) / 2, command.width / 2, 0.5);
            fuzzyCompare(label.mapToItem(command, 0, label.height / 2).y, command.height / 2, 0.5);
            fuzzyCompare(trailing.mapToItem(command, 0, trailing.height / 2).y, command.height / 2, 0.5);
            verify(left >= 0);
            verify(right <= command.width);
        }

        function test_tier_defaults_and_explicit_override() {
            compare(command.tier, "direct");
            command.flat = true;
            compare(command.tier, "quiet");
            command.tier = "direct";
            compare(command.leftPadding, 12);
            compare(command.rightPadding, 12);
            compare(command.background.color, Shared.PopupStyle.buttonFill);
            command.flat = false;
            command.tier = "quiet";
            compare(command.leftPadding, 0);
            compare(command.rightPadding, 0);
            compare(command.background.color.a, 0);
        }

        function test_priority_uses_its_roles_with_accent_on_and_off_data() {
            return [
                {
                    tag: "accent",
                    accent: true
                },
                {
                    tag: "neutral",
                    accent: false
                }
            ];
        }

        function test_priority_uses_its_roles_with_accent_on_and_off(data) {
            const palette = Palette.defaults();
            palette.accent.enabled = data.accent;
            Shared.PopupStyle.palette = palette;
            command.tier = "priority";
            compare(command.background.color, Shared.PopupStyle.priorityFill);
            verify(command.background.color !== Shared.PopupStyle.activeBackground);
            mouseMove(command, command.width / 2, command.height / 2);
            compare(command.background.color, Shared.PopupStyle.priorityHover);
            mousePress(command, command.width / 2, command.height / 2);
            compare(command.background.color, Shared.PopupStyle.priorityPressed);
            mouseRelease(command, command.width / 2, command.height / 2);
            compare(activated.count, 1);
        }

        function test_pending_refuses_pointer_and_keys_without_disabling_data() {
            return [
                {
                    tag: "direct",
                    tier: "direct"
                },
                {
                    tag: "quiet",
                    tier: "quiet"
                },
                {
                    tag: "priority",
                    tier: "priority"
                }
            ];
        }

        function test_pending_refuses_pointer_and_keys_without_disabling(data) {
            command.tier = data.tier;
            command.text = "Connect";
            command.pendingText = "Connecting…";
            const rest = command.background.color;
            const width = command.implicitWidth;
            const contentWidth = command.contentItem.implicitWidth;
            command.pending = true;
            verify(command.enabled);
            compare(command.Accessible.description, "Connecting…");
            compare(command.label.text, "Connect");
            mouseClick(command, command.width / 2, command.height / 2);
            mouseClick(command, command.width / 2, command.height / 2, Qt.RightButton);
            command.forceActiveFocus(Qt.TabFocusReason);
            verify(command.visualFocus);
            for (const key of [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter])
                keyClick(key);
            compare(activated.count, 0);
            compare(command.background.color, rest);
            compare(command.textColor, Shared.PopupStyle.foreground);
            verify(!command.down);
            wait(150);
            compare(command.label.text, "Connect");
            tryCompare(command.label, "text", "Connecting…", 100);
            compare(command.implicitWidth, width);
            compare(command.contentItem.implicitWidth, contentWidth);
            command.pending = false;
            compare(command.label.text, "Connect");
            compare(command.Accessible.description, "");
            keyClick(Qt.Key_Return);
            compare(activated.count, 1);
        }

        function test_pending_tab_stop_fast_settle_and_queued_delay() {
            command.text = "Connect";
            command.pendingText = "Connecting…";
            command.pending = true;
            keyClick(Qt.Key_Tab);
            verify(command.activeFocus);
            wait(80);
            command.pending = false;
            compare(command.label.text, "Connect");
            command.inFlight = false;
            command.pending = true;
            wait(300);
            compare(command.label.text, "Connect");
            command.inFlight = true;
            tryCompare(command.label, "text", "Connecting…", 300);
            command.pendingText = "";
            compare(command.Accessible.description, "Pending");
            compare(command.label.text, "Connect");
        }

        function test_pending_arriving_during_press_keeps_activation_data() {
            return [
                {
                    tag: "pointer",
                    pointer: true
                },
                {
                    tag: "space",
                    pointer: false
                }
            ];
        }

        function test_pending_arriving_during_press_keeps_activation(data) {
            command.forceActiveFocus(Qt.TabFocusReason);
            if (data.pointer)
                mousePress(command);
            else
                keyPress(Qt.Key_Space);
            verify(command.down);
            command.pending = true;
            if (data.pointer)
                mouseRelease(command);
            else
                keyRelease(Qt.Key_Space);
            compare(activated.count, 1);
            verify(!command.down);
        }

        function test_press_beginning_pending_is_refused_data() {
            return test_pending_arriving_during_press_keeps_activation_data();
        }

        function test_press_beginning_pending_is_refused(data) {
            command.forceActiveFocus(Qt.TabFocusReason);
            command.pending = true;
            if (data.pointer)
                mousePress(command);
            else
                keyPress(Qt.Key_Space);
            verify(!command.down);
            if (data.pointer)
                mouseRelease(command);
            else
                keyRelease(Qt.Key_Space);
            compare(activated.count, 0);
            verify(!command.down);
        }

        function test_refused_key_release_stays_refused_after_pending_settles() {
            command.forceActiveFocus(Qt.TabFocusReason);
            for (const key of [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter]) {
                command.pending = true;
                keyPress(key);
                command.pending = false;
                keyRelease(key);
                compare(activated.count, 0);
                verify(!command.down);
                verify(!command.refusedKeys.has(key));
            }
            keyClick(Qt.Key_Space);
            compare(activated.count, 1);
        }
    }
}
