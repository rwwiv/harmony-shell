import ".."
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import "../components/PanelStyle.js" as Style

TestCase {
    id: test

    function init() {
        test.width = 400;
        test.height = 600;
        menu.animationsEnabled = true;
        fake.calls = [];
        fake.busy = false;
        dismissed.clear();
        menu.selectedDuration = 0;
        menu.minutesInput.text = "";
        menu.messageInput.text = "";
        menu.reset();
        wait(20);
    }

    function cleanup() {
        menu.closeDropdown();
        menu.popupHost = test;
        (menu.durationDropdown.contentItem as ListView).model = menu.durations;
    }

    function test_durations_content_sized_and_host_clamped_without_layer() {
        keyClick(Qt.Key_Return);
        tryCompare(menu.durationDropdown, "visible", true);
        const choices = menu.durationDropdown.contentItem as ListView;
        const rowHeight = Style.popupChoiceRowHeight;
        tryCompare(choices, "height", menu.durations.length * rowHeight);
        verify(choices.clip);
        verify(!choices.layer.enabled);
        choices.forceActiveFocus();
        for (let index = 0; index < choices.count; ++index) {
            compare(choices.currentIndex, index);
            const row = choices.itemAtIndex(index);
            verify(row !== null);
            verify(row.mapToItem(choices, 0, 0).y >= 0);
            verify(row.mapToItem(choices, 0, row.height).y <= choices.height);
            if (index + 1 < choices.count)
                keyClick(Qt.Key_Down);
        }
        menu.closeDropdown();
        menu.reset();
        const trigger = menu.durationButton;
        const position = trigger.mapToItem(test, 0, 0);
        const available = 2 * rowHeight + 2 * Style.compactSpacing;
        const clearance = Style.smallSpacing + Style.popupShadowPadding;
        const host = createTemporaryObject(shortHost, test, {
            y: position.y - available - clearance,
            height: trigger.height + 2 * (available + clearance)
        });
        menu.popupHost = host;
        keyClick(Qt.Key_Return);
        tryCompare(menu.durationDropdown, "visible", true);
        tryCompare(choices, "height", 2 * rowHeight);
        verify(choices.contentHeight > choices.height);
        choices.positionViewAtBeginning();
        tryCompare(choices, "contentY", choices.originY);
        waitForRendering(choices);
        verify(!choices.layer.enabled);
        const indicator = choices.Controls.ScrollBar.vertical;
        verify(indicator !== null);
        choices.contentY = (choices.contentHeight - choices.height) / 2;
        waitForRendering(choices);
        verify(!choices.layer.enabled);
        verify(indicator.shown);
        choices.positionViewAtEnd();
        waitForRendering(choices);
        verify(!choices.layer.enabled);
        const last = choices.itemAtIndex(choices.count - 1);
        verify(last !== null);
        compare(last.mapToItem(choices, 0, last.height).y, choices.height);
        choices.currentIndex = 0;
        choices.positionViewAtBeginning();
        choices.forceActiveFocus();
        for (let index = 1; index < choices.count; ++index) {
            keyClick(Qt.Key_Down);
            const row = choices.itemAtIndex(index);
            verify(row !== null);
            tryVerify(() => row.mapToItem(choices, 0, 0).y >= 0 && row.mapToItem(choices, 0, row.height).y <= choices.height);
            verify(!choices.layer.enabled);
        }
        compare(choices.currentIndex, choices.count - 1);
        tryVerify(() => last.mapToItem(choices, 0, 0).y >= 0 && last.mapToItem(choices, 0, last.height).y <= choices.height);
        compare(last.mapToItem(choices, 0, last.height).y, choices.height);
    }

    function test_few_durations_fit_exactly_data() {
        return [1, menu.durations.length - 1].map(count => ({
                    tag: String(count),
                    count: count
                }));
    }

    function test_few_durations_fit_exactly(data) {
        const choices = menu.durationDropdown.contentItem as ListView;
        choices.model = menu.durations.slice(0, data.count);
        keyClick(Qt.Key_Return);
        tryCompare(menu.durationDropdown, "visible", true);
        tryCompare(choices, "count", data.count);
        tryCompare(choices, "height", data.count * Style.popupChoiceRowHeight);
        verify(!choices.layer.enabled);
    }

    function test_open_and_cancel_never_execute() {
        compare(menu.popupRadius, 8);
        compare(menu.durationButton.cornerRadius, 4);
        compare(menu.messageInput.leftPadding, 12);
        compare(fake.calls.length, 0);
        verify(menu.durationButton.activeFocus);
        verify(!menu.minutesInput.visible);
        menu.requestClear();
        verify(menu.cancelButton.activeFocus);
        keyClick(Qt.Key_Space);
        verify(!menu.confirming);
        compare(fake.calls.length, 0);
        menu.confirmClear();
        compare(fake.calls.length, 0);
    }

    function test_clear_requires_explicit_confirmation() {
        mouseClick(findChild(menu, "clearReminders"));
        compare(menu.cancelButton.parent.children.filter(child => child.text === "Clear all pending reminders?").length, 1);
        compare(fake.calls.length, 0);
        verify(menu.cancelButton.activeFocus);
        mouseClick(findChild(menu, "confirmClearReminders"));
        compare(fake.calls, [["reminder.clear", "", "", true]]);
    }
    function test_task_and_custom_motion_preserve_immediate_semantics() {
        const task = findChild(menu, "reminderTaskEntrance");
        const custom = findChild(menu, "reminderCustomEntrance");
        menu.requestClear();
        verify(menu.confirming && menu.cancelButton.activeFocus);
        compare(task.amount, 0);
        tryVerify(() => task.amount > 0 && task.amount < 1);
        menu.cancelConfirmation();
        verify(!menu.confirming);
        compare(fake.calls.length, 0);
        tryCompare(task, "amount", 1);
        menu.selectedDuration = 5;
        verify(menu.minutesInput.visible);
        compare(custom.amount, 0);
        tryVerify(() => custom.amount > 0 && custom.amount < 1);
        menu.animationsEnabled = false;
        compare(custom.amount, 1);
        menu.requestClear();
        compare(task.amount, 1);
        menu.confirmClear();
        compare(fake.calls, [["reminder.clear", "", "", true]]);
    }

    function test_invalid_minutes_never_execute() {
        menu.selectedDuration = 5;
        for (const value of ["", "0", "000", "-1", "1.5", "1e3", " 5", "2;touch x", "9999999999999999999999999"]) {
            menu.minutesInput.text = value;
            menu.create();
            verify(menu.validationError.length > 0, value);
            compare(fake.calls.length, 0);
        }
    }

    function test_literal_message_and_decimal_minutes() {
        menu.selectedDuration = 5;
        const message = "-u critical $(touch /never) ' \" <b>literal</b>";
        menu.minutesInput.text = "0009";
        menu.messageInput.text = message;
        menu.create();
        compare(fake.calls, [["reminder.create", "9", message, false]]);
    }

    function test_busy_blocks_create_and_clear() {
        fake.busy = true;
        menu.minutesInput.text = "5";
        menu.create();
        menu.requestClear();
        verify(!menu.confirming);
        compare(fake.calls.length, 0);
    }
    function test_busy_keeps_draft_editing_available_without_dispatch() {
        fake.busy = true;
        verify(menu.durationButton.enabled);
        chooseDuration(5);
        verify(menu.minutesInput.enabled);
        verify(menu.messageInput.enabled);
        menu.minutesInput.forceActiveFocus();
        keyClick(Qt.Key_5);
        compare(menu.minutesInput.text, "5");
        menu.messageInput.forceActiveFocus();
        keyClick(Qt.Key_A);
        compare(menu.messageInput.text, "a");
        keyClick(Qt.Key_Return);
        compare(fake.calls.length, 0);
        fake.busy = false;
        compare(menu.minutesInput.text, "5");
        compare(menu.messageInput.text, "a");
    }

    function test_show_is_explicit() {
        mouseClick(findChild(menu, "showReminders"));
        compare(fake.calls, [["reminder.list", "", "", false]]);
    }

    function test_escape_from_input_and_confirmation_never_executes() {
        menu.selectedDuration = 5;
        menu.minutesInput.forceActiveFocus();
        keyClick(Qt.Key_Escape);
        compare(dismissed.count, 1);
        menu.requestClear();
        keyClick(Qt.Key_Escape);
        compare(dismissed.count, 2);
        compare(fake.calls.length, 0);
        menu.reset();
        verify(!menu.confirming);
    }

    function chooseDuration(index, key = Qt.Key_Return) {
        menu.durationButton.forceActiveFocus();
        keyClick(Qt.Key_Down);
        tryCompare(menu.durationDropdown, "visible", true);
        const choices = findChild(menu, "reminder.durations");
        tryCompare(choices, "activeFocus", true);
        while (choices.currentIndex !== index)
            keyClick(Qt.Key_Down);
        keyClick(key);
        tryCompare(menu.durationDropdown, "visible", false);
        compare(menu.selectedDuration, index);
    }

    function test_presets_exact_minutes_data() {
        return [
            {
                tag: "5 minutes",
                index: 0,
                minutes: "5"
            },
            {
                tag: "10 minutes",
                index: 1,
                minutes: "10"
            },
            {
                tag: "15 minutes",
                index: 2,
                minutes: "15"
            },
            {
                tag: "30 minutes",
                index: 3,
                minutes: "30"
            },
            {
                tag: "1 hour",
                index: 4,
                minutes: "60"
            }
        ];
    }

    function test_presets_exact_minutes(data) {
        chooseDuration(data.index);
        verify(!menu.minutesInput.visible);
        compare(fake.calls.length, 0);
        menu.messageInput.forceActiveFocus();
        keyClick(Qt.Key_Return);
        compare(fake.calls, [["reminder.create", data.minutes, "", false]]);
    }

    function test_custom_visibility_validation_and_switch_back() {
        chooseDuration(5, Qt.Key_Enter);
        compare(menu.durationButton.text, "Custom");
        verify(menu.minutesInput.visible);
        verify(menu.minutesInput.activeFocus);
        compare(fake.calls.length, 0);
        menu.minutesInput.text = "invalid";
        keyClick(Qt.Key_Return);
        verify(menu.validationError.length > 0);
        compare(fake.calls.length, 0);
        chooseDuration(1);
        verify(!menu.minutesInput.visible);
        compare(menu.validationError, "");
        compare(fake.calls.length, 0);
        menu.create();
        compare(fake.calls, [["reminder.create", "10", "", false]]);
    }

    function test_dropdown_enter_escape_and_reset_are_safe() {
        keyClick(Qt.Key_Return);
        tryCompare(menu.durationDropdown, "visible", true);
        verify(menu.dropdownSurface !== null);
        menu.create();
        compare(fake.calls.length, 0);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Escape);
        tryCompare(menu.durationDropdown, "visible", false);
        compare(menu.selectedDuration, 0);
        compare(dismissed.count, 0);
        verify(menu.durationButton.activeFocus);
        keyClick(Qt.Key_Escape);
        compare(dismissed.count, 1);
        keyClick(Qt.Key_Down);
        tryCompare(menu.durationDropdown, "visible", true);
        menu.reset();
        tryCompare(menu.durationDropdown, "visible", false);
        compare(fake.calls.length, 0);
    }

    function test_duration_short_host_clips_without_fade() {
        const trigger = menu.durationButton;
        const position = trigger.mapToItem(test, 0, 0);
        const available = 2 * Style.popupChoiceRowHeight + 2 * Style.compactSpacing;
        const clearance = Style.smallSpacing + Style.popupShadowPadding;
        const host = createTemporaryObject(shortHost, test, {
            y: position.y - available - clearance,
            height: trigger.height + 2 * (available + clearance)
        });
        menu.popupHost = host;
        keyClick(Qt.Key_Return);
        tryCompare(menu.durationDropdown, "visible", true);
        const choices = findChild(menu, "reminder.durations");
        verify(choices.contentHeight > choices.height);
        tryCompare(choices, "height", 2 * Style.popupChoiceRowHeight);
        verify(!choices.layer.enabled);
        verify(findChild(choices.parent, "popupEdgeFadeEffect") === null);
        menu.closeDropdown();
        menu.popupHost = test;
    }

    Component {
        id: shortHost
        Item {
            width: parent.width
        }
    }

    name: "Reminder"
    visible: true
    when: windowShown
    width: 400
    height: 600

    QtObject {
        id: fake

        property bool busy: false
        property string errorText: ""
        property string successText: ""
        property var calls: []

        function activate(id, minutes, message, confirmed = false) {
            calls = calls.concat([[id, minutes, message, confirmed]]);
            return true;
        }
    }

    ReminderMenu {
        id: menu

        width: 360
        height: implicitHeight
        controller: fake
        popupHost: test
    }
    SignalSpy {
        id: dismissed
        target: menu
        signalName: "dismissed"
    }
}
