import QtQuick
import QtTest
import ".." as Shared

TestCase {
    id: fixture
    name: "PopupActionRows"
    when: windowShown
    visible: true
    width: 240
    height: 100

    Component {
        id: rowComponent
        Shared.PopupActionRow {
            text: "Details"
            compact: true
            animationsEnabled: false
        }
    }
    SignalSpy {
        id: activation
        signalName: "clicked"
    }
    function test_keyboard_activation_is_single_and_disabled_is_inert_data() {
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
    function test_keyboard_activation_is_single_and_disabled_is_inert(data) {
        const row = createTemporaryObject(rowComponent, fixture);
        activation.target = row;
        activation.clear();
        row.forceActiveFocus(Qt.TabFocusReason);
        keyClick(data.key);
        compare(activation.count, 1);
        row.enabled = false;
        keyClick(data.key);
        compare(activation.count, 1);
    }
    function test_pointer_clears_existing_keyboard_cue_without_double_activation() {
        const row = createTemporaryObject(rowComponent, fixture);
        activation.target = row;
        activation.clear();
        row.forceActiveFocus(Qt.TabFocusReason);
        verify(row.visualFocus);
        mouseClick(row);
        compare(activation.count, 1);
        verify(row.activeFocus);
        verify(!row.visualFocus);
        mouseMove(fixture, 230, 90);
        compare(row.background.color.a, 0);
    }
}
