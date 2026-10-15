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
        menu.width = 360;
        menu.animationsEnabled = true;
        fake.calls = [];
        fake.busy = false;
        fake.currentAction = "";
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
        menu.durationSelector.choiceList.model = menu.durations;
    }

    function test_durations_content_sized_and_host_clamped_without_layer() {
        keyClick(Qt.Key_Return);
        tryCompare(menu.durationDropdown, "visible", true);
        const choices = menu.durationSelector.choiceList;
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
        const choices = menu.durationSelector.choiceList;
        choices.model = menu.durations.slice(0, data.count);
        keyClick(Qt.Key_Return);
        tryCompare(menu.durationDropdown, "visible", true);
        tryCompare(choices, "count", data.count);
        tryCompare(choices, "height", data.count * Style.popupChoiceRowHeight);
        verify(!choices.layer.enabled);
    }

    function test_open_and_cancel_never_execute() {
        compare(menu.popupRadius, 8);
        compare((menu.durationButton.background as Rectangle).radius, Style.popupPrimaryRadius * menu.cornerScale);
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
        mouseClick(findChild(menu, "reminderOverflow"));
        mouseClick(findChild(menu.overflow.menuContent, "clearReminders"));
        compare(findChild(menu, "reminderClearQuestion").text, "Clear all pending reminders?");
        compare(findChild(menu, "reminderClearQuestion").textFormat, Text.PlainText);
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

    function test_shared_header_selector_and_action_row_bounds_data() {
        return [Style.contentWidth, 360].map(width => ({
                    tag: String(width),
                    width: width
                }));
    }

    function test_shared_header_selector_and_action_row_bounds(data) {
        menu.width = data.width;
        waitForRendering(menu);
        const header = findChild(menu, "reminderHeader");
        const commit = findChild(menu, "setReminder");
        const show = findChild(menu, "showReminders");
        compare(header.title, "Reminder");
        verify(!header.titleLabel.font.bold);
        compare(header.titleLabel.font.pixelSize, Style.popupCompactHeaderTextSize);
        compare(menu.overflow.Accessible.name, "More actions");
        compare(menu.durationSelector.label, "Remind me in");
        compare(menu.durationSelector.commit, "draft");
        compare(menu.durationSelector.currentIndex, 0);
        compare(menu.durationSelector.displayText, "5 minutes");
        compare(menu.durationButton.Accessible.role, Accessible.ComboBox);
        compare(menu.durationButton.mapToItem(menu, 0, 0).x, 0);
        compare(menu.durationSelector.labelItem.mapToItem(menu, 0, menu.durationSelector.labelItem.height).y + Style.spaceAttached, menu.durationButton.mapToItem(menu, 0, 0).y);
        compare(menu.messageInput.mapToItem(menu, 0, 0).x, 0);
        compare(menu.messageInput.width, menu.width);
        compare(commit.tier, "priority");
        compare(show.tier, "quiet");
        compare(commit.mapToItem(menu, 0, 0).x, 0);
        compare(show.mapToItem(menu, show.width, 0).x, menu.width);
        compare(commit.mapToItem(menu, 0, 0).y, show.mapToItem(menu, 0, 0).y);
        verify(commit.mapToItem(menu, commit.width, 0).x + Style.spaceRelated <= show.mapToItem(menu, 0, 0).x);
        compare(commit.mapToItem(menu, 0, 0).y - menu.messageInput.mapToItem(menu, 0, menu.messageInput.height).y, Style.spaceGroup);
    }

    function test_confirmation_clearance_reserved_region_tab_arrows_and_escape() {
        const height = menu.height;
        const commit = findChild(menu, "setReminder");
        mouseClick(menu.overflow);
        tryCompare(menu.overflow, "opened", true);
        const entry = findChild(menu.overflow.menuContent, "clearReminders");
        const entryBottom = entry.mapToItem(menu, 0, entry.height).y;
        mouseClick(entry);
        tryVerify(() => menu.confirming && menu.cancelButton.activeFocus);
        waitForRendering(menu);
        const confirm = findChild(menu, "confirmClearReminders");
        compare(confirm.text, "Clear all");
        compare(menu.cancelButton.tier, "quiet");
        compare(confirm.tier, "direct");
        verify(!commit.visible);
        compare(menu.height, height);
        verify(confirm.mapToItem(menu, 0, 0).y >= entryBottom + Style.spaceRelated, confirm.mapToItem(menu, 0, 0).y + " < " + entryBottom + " + " + Style.spaceRelated);
        for (const key of [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down]) {
            keyClick(key);
            verify(confirm.activeFocus);
            keyClick(key);
            verify(menu.cancelButton.activeFocus);
        }
        keyClick(Qt.Key_Tab);
        verify(confirm.activeFocus);
        keyClick(Qt.Key_Backtab);
        verify(menu.cancelButton.activeFocus);
        keyClick(Qt.Key_Escape);
        verify(!menu.confirming);
        verify(menu.overflow.activeFocus);
        compare(dismissed.count, 0);
        compare(fake.calls.length, 0);
    }

    function test_only_commit_pending_delayed_reserved_width_and_never_replays() {
        const commit = findChild(menu, "setReminder");
        const show = findChild(menu, "showReminders");
        const width = commit.width;
        const showX = show.mapToItem(menu, 0, 0).x;
        mouseClick(commit);
        compare(fake.calls, [["reminder.create", "5", "", false]]);
        fake.busy = true;
        verify(commit.pending && commit.enabled);
        compare(commit.label.text, "Set reminder");
        verify(menu.durationButton.enabled && menu.messageInput.enabled && show.enabled);
        verify(!show.pending && !menu.durationSelector.pending);
        mouseClick(commit);
        mouseClick(show);
        compare(fake.calls.length, 1);
        tryCompare(commit.label, "text", "Setting…", Style.pendingDelay + 500);
        compare(commit.width, width);
        compare(show.mapToItem(menu, 0, 0).x, showX);
        commit.forceActiveFocus(Qt.TabFocusReason);
        keyPress(Qt.Key_Space);
        fake.busy = false;
        keyRelease(Qt.Key_Space);
        compare(fake.calls.length, 1);
        compare(commit.label.text, "Set reminder");
        keyClick(Qt.Key_Return);
        compare(fake.calls.length, 2);
    }

    function test_confirmation_cancellation_keeps_custom_draft_and_validation_beside_field() {
        chooseDuration(5);
        menu.minutesInput.text = "bad";
        menu.messageInput.text = "<b>literal</b> $(never)";
        menu.create();
        waitForRendering(menu);
        const validation = menu.minutesInput.parent.children.find(child => child.text === menu.validationError);
        verify(validation !== undefined);
        compare(validation.textFormat, Text.PlainText);
        compare(validation.mapToItem(menu, 0, 0).y, menu.minutesInput.mapToItem(menu, 0, menu.minutesInput.height).y + Style.spaceAttached);
        menu.requestClear();
        keyClick(Qt.Key_Escape);
        compare(menu.selectedDuration, 5);
        compare(menu.minutesInput.text, "bad");
        compare(menu.messageInput.text, "<b>literal</b> $(never)");
        verify(menu.validationError.length > 0);
        compare(fake.calls.length, 0);
    }

    function test_selector_fresh_space_release_and_autorepeat_never_submit() {
        keyClick(Qt.Key_Return);
        const selector = menu.durationSelector;
        keyClick(Qt.Key_End);
        selector.handleKeyPress({
            key: Qt.Key_Return,
            isAutoRepeat: true,
            accepted: false
        });
        verify(selector.dropdown.visible);
        compare(menu.selectedDuration, 0);
        selector.handleKeyPress({
            key: Qt.Key_Space,
            isAutoRepeat: true,
            accepted: false
        });
        keyRelease(Qt.Key_Space);
        verify(selector.dropdown.visible);
        keyPress(Qt.Key_Space);
        compare(menu.selectedDuration, 0);
        keyRelease(Qt.Key_Space);
        compare(menu.selectedDuration, 5);
        verify(menu.minutesInput.activeFocus);
        compare(fake.calls.length, 0);
    }

    function test_escape_from_input_and_confirmation_never_executes() {
        menu.selectedDuration = 5;
        menu.minutesInput.forceActiveFocus();
        keyClick(Qt.Key_Escape);
        compare(dismissed.count, 1);
        menu.requestClear();
        keyClick(Qt.Key_Escape);
        compare(dismissed.count, 1);
        verify(!menu.confirming);
        verify(findChild(menu, "reminderOverflow").activeFocus);
        compare(fake.calls.length, 0);
        menu.reset();
        verify(!menu.confirming);
    }

    function chooseDuration(index, key = Qt.Key_Return) {
        menu.durationButton.forceActiveFocus();
        keyClick(Qt.Key_Down);
        tryCompare(menu.durationDropdown, "visible", true);
        const choices = menu.durationSelector.choiceList;
        tryCompare(choices, "activeFocus", true);
        keyClick(Qt.Key_Home);
        for (let step = 0; step < index; ++step)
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
        compare(menu.durationSelector.displayText, "Custom");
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
        const choices = menu.durationSelector.choiceList;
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
        property string currentAction: ""
        property string errorText: ""
        property string successText: ""
        property var calls: []

        function activate(id, minutes, message, confirmed = false) {
            currentAction = id;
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
