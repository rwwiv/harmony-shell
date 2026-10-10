import QtQuick
import QtTest
import ".."

TestCase {
    id: tests
    name: "WorkspaceFocus"
    when: windowShown
    width: 200
    height: 80
    visible: true

    Component {
        id: buttonFactory
        WorkspaceButton {
            animationsEnabled: false
        }
    }

    function test_nonkeyboard_focus_does_not_leave_outline_data() {
        const rows = [];
        for (const id of [1, 2, 10, 30]) {
            for (const reason of [Qt.MouseFocusReason, Qt.ActiveWindowFocusReason, Qt.OtherFocusReason])
                rows.push({
                    tag: id + "-" + reason,
                    workspaceId: id,
                    reason: reason
                });
        }
        return rows;
    }

    function test_nonkeyboard_focus_does_not_leave_outline(data) {
        const button = createTemporaryObject(buttonFactory, tests, {
            workspaceId: data.workspaceId,
            current: true
        });
        button.forceActiveFocus(data.reason);
        verify(button.activeFocus);
        button.current = false;
        verify(button.activeFocus);
        compare(button.background.border.width, 0);
    }

    function test_keyboard_outline_and_urgency_remain() {
        const button = createTemporaryObject(buttonFactory, tests, {
            workspaceId: 1
        });
        for (const reason of [Qt.TabFocusReason, Qt.BacktabFocusReason, Qt.ShortcutFocusReason]) {
            tests.forceActiveFocus(Qt.OtherFocusReason);
            button.forceActiveFocus(reason);
            compare(button.background.border.width, 1);
            tests.forceActiveFocus(Qt.OtherFocusReason);
            compare(button.background.border.width, 0);
            mouseClick(button);
            compare(button.background.border.width, 0);
        }
        button.urgent = true;
        compare(button.background.border.width, 1);
        compare(button.background.border.color, "#e4c49e");
        button.urgent = false;
        compare(button.background.border.width, 0);
    }
    function test_accessible_name_tracks_current_and_urgent_without_changing_amber() {
        const button = createTemporaryObject(buttonFactory, tests, {
            workspaceId: 3
        });
        compare(button.Accessible.name, "Workspace 3");
        button.urgent = true;
        compare(button.Accessible.name, "Workspace 3, needs attention");
        compare(button.background.border.color, "#e4c49e");
        button.current = true;
        compare(button.Accessible.name, "Workspace 3, current, needs attention");
        compare(button.background.border.color, "#e4c49e");
        button.urgent = false;
        compare(button.Accessible.name, "Workspace 3, current");
        button.current = false;
        compare(button.Accessible.name, "Workspace 3");
    }
}
