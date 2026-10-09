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
    }
}
