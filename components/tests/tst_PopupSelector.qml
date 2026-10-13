pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style

Item {
    id: fixture

    width: 400
    height: 500

    Component {
        id: selectorComponent

        Shared.PopupSelector {
            x: 16
            y: 16
            width: 328
            label: "Output device"
            model: ["One", "Two", "Three", "Four"]
            popupHost: fixture
            animationsEnabled: false
        }
    }
    SignalSpy {
        id: chosenSpy

        signalName: "chosen"
    }

    TestCase {
        name: "PopupSelector"
        when: windowShown

        function init() {
            chosenSpy.clear();
            failOnWarning(/.*/);
        }

        function makeSelector(properties) {
            const selector = createTemporaryObject(selectorComponent, fixture, properties || {});
            verify(selector !== null);
            verify(waitForRendering(selector));
            chosenSpy.target = selector;
            mouseMove(fixture, 390, 490);
            return selector;
        }

        function openSelector(selector, key) {
            selector.field.forceActiveFocus(Qt.TabFocusReason);
            keyClick(key || Qt.Key_Down);
            verify(selector.dropdown.visible);
            verify(selector.choiceList.activeFocus);
            compare(chosenSpy.count, 0);
        }

        function test_motion_policy_reaches_pending_helper() {
            const selector = makeSelector({
                pending: true
            });
            const helpers = Array.from(selector.resources).filter(item => item instanceof Shared.PopupPending);
            compare(helpers.length, 2);
            verify(helpers.every(helper => !helper.animationsEnabled));
            selector.animationsEnabled = true;
            verify(helpers.every(helper => helper.animationsEnabled));
            selector.animationsEnabled = false;
            verify(helpers.every(helper => !helper.animationsEnabled));
            tryCompare(selector.waitingMark, "visible", true, Style.pendingDelay * 2);
        }
        function test_blocked_refuses_immediately_dims_after_delay_and_stays_tab_stop() {
            const selector = makeSelector();
            compare(selector.blocked, false);
            compare(selector.ready, true);
            compare(selector.reading, false);
            const color = selector.valueLabel.color;
            selector.blockedReason = "Restarting dictation…";
            selector.blocked = true;
            compare(selector.field.Accessible.description, "Restarting dictation…");
            compare(selector.valueLabel.color, color);
            verify(selector.field.enabled);
            verify(selector.field.activeFocusOnTab);
            selector.field.forceActiveFocus(Qt.TabFocusReason);
            for (const key of [Qt.Key_Return, Qt.Key_Down, Qt.Key_Space]) {
                keyClick(key);
                verify(!selector.dropdown.visible);
            }
            mouseClick(selector.field);
            verify(!selector.dropdown.visible);
            selector.choose(1);
            compare(chosenSpy.count, 0);
            tryCompare(selector.valueLabel, "color", Shared.PopupStyle.disabledText, 400);
            selector.blocked = false;
            compare(selector.valueLabel.color, color);
            openSelector(selector);
        }
        function test_unknown_and_reading_refuse_without_geometry_or_paint_change() {
            const selector = makeSelector();
            const origin = selector.field.mapToItem(fixture, 0, 0);
            const height = selector.height;
            const color = selector.valueLabel.color;
            openSelector(selector);
            selector.ready = false;
            verify(!selector.dropdown.visible);
            compare(selector.valueLabel.color, color);
            selector.field.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Return);
            mouseClick(selector.field);
            selector.choose(1);
            verify(!selector.dropdown.visible);
            compare(chosenSpy.count, 0);
            selector.ready = true;
            selector.reading = true;
            compare(selector.field.Accessible.role, Accessible.StaticText);
            for (const key of [Qt.Key_Return, Qt.Key_Down, Qt.Key_Space])
                keyClick(key);
            mouseClick(selector.field);
            selector.choose(1);
            verify(!selector.dropdown.visible);
            compare(chosenSpy.count, 0);
            verify(waitForRendering(selector));
            compare(selector.field.mapToItem(fixture, 0, 0), origin);
            compare(selector.height, height);
            compare(selector.valueLabel.color, color);
            selector.reading = false;
            compare(selector.field.Accessible.role, Accessible.ComboBox);
            openSelector(selector);
        }

        function test_refused_space_press_cannot_activate_after_state_recovers_data() {
            return [
                {
                    tag: "blocked",
                    property: "blocked",
                    refused: true,
                    recovered: false
                },
                {
                    tag: "unknown",
                    property: "ready",
                    refused: false,
                    recovered: true
                },
                {
                    tag: "reading",
                    property: "reading",
                    refused: true,
                    recovered: false
                }
            ];
        }

        function test_refused_space_press_cannot_activate_after_state_recovers(data) {
            const selector = makeSelector();
            selector.field.forceActiveFocus(Qt.TabFocusReason);
            selector[data.property] = data.refused;
            keyPress(Qt.Key_Space);
            verify(!selector.dropdown.visible);
            selector[data.property] = data.recovered;
            keyRelease(Qt.Key_Space);
            verify(!selector.dropdown.visible, "A refused press cannot become a new request on release");
            compare(chosenSpy.count, 0);
            keyClick(Qt.Key_Space);
            verify(selector.dropdown.visible, "A later fresh press can open the recovered field");
            selector.closeDropdown();
            keyPress(Qt.Key_Space);
            selector[data.property] = data.refused;
            selector[data.property] = data.recovered;
            keyRelease(Qt.Key_Space);
            verify(!selector.dropdown.visible, "Refusal cancels an activation armed before it began");
            compare(chosenSpy.count, 0);
            keyClick(Qt.Key_Space);
            verify(selector.dropdown.visible);
        }

        function test_draft_and_request_keep_highlight_separate_data() {
            return [
                {
                    tag: "draft",
                    commit: "draft",
                    selected: 1
                },
                {
                    tag: "request",
                    commit: "request",
                    selected: 0
                }
            ];
        }

        function test_draft_and_request_keep_highlight_separate(data) {
            const selector = makeSelector({
                commit: data.commit
            });
            openSelector(selector);
            keyClick(Qt.Key_Down);
            compare(selector.choiceList.currentIndex, 1);
            compare(selector.currentIndex, 0);
            compare(selector.displayText, "One");
            keyClick(Qt.Key_Return);
            compare(chosenSpy.count, 1);
            compare(chosenSpy.signalArguments[0][0], 1);
            compare(selector.currentIndex, data.selected);
            verify(!selector.dropdown.visible);
            verify(selector.field.activeFocus);
            tryCompare(selector.field, "visualFocus", true);
            if (data.commit === "request") {
                selector.currentIndex = 1;
                compare(selector.displayText, "Two");
            }
        }

        function test_space_opens_on_release_without_committing() {
            const selector = makeSelector();
            selector.field.forceActiveFocus(Qt.TabFocusReason);
            keyPress(Qt.Key_Space);
            verify(!selector.dropdown.visible);
            keyRelease(Qt.Key_Space);
            verify(selector.dropdown.visible);
            compare(chosenSpy.count, 0);
            keyRelease(Qt.Key_Space);
            compare(chosenSpy.count, 0);
            verify(selector.dropdown.visible);
            keyPress(Qt.Key_Space);
            compare(chosenSpy.count, 0);
            keyRelease(Qt.Key_Space);
            compare(chosenSpy.count, 1);
            verify(!selector.dropdown.visible);
        }

        function test_press_open_keys_and_autorepeat_data() {
            return [
                {
                    tag: "Down",
                    key: Qt.Key_Down
                },
                {
                    tag: "Return",
                    key: Qt.Key_Return
                },
                {
                    tag: "Enter",
                    key: Qt.Key_Enter
                }
            ];
        }

        function test_press_open_keys_and_autorepeat(data) {
            const selector = makeSelector();
            selector.field.forceActiveFocus(Qt.TabFocusReason);
            keyPress(data.key);
            verify(selector.dropdown.visible);
            const repeated = {
                key: Qt.Key_Return,
                isAutoRepeat: true,
                modifiers: Qt.NoModifier,
                accepted: false
            };
            selector.handleKeyPress(repeated);
            compare(chosenSpy.count, 0);
            verify(selector.dropdown.visible);
            keyRelease(data.key);
            compare(chosenSpy.count, 0);
        }

        function test_list_space_requires_fresh_press_and_ignores_repeat() {
            const selector = makeSelector();
            openSelector(selector);
            selector.handleKeyPress({
                key: Qt.Key_Space,
                isAutoRepeat: true,
                accepted: false
            });
            keyRelease(Qt.Key_Space);
            compare(chosenSpy.count, 0);
            verify(selector.dropdown.visible);
            keyPress(Qt.Key_Space);
            selector.handleKeyRelease({
                key: Qt.Key_Space,
                isAutoRepeat: true,
                accepted: false
            });
            compare(chosenSpy.count, 0);
            keyRelease(Qt.Key_Space);
            compare(chosenSpy.count, 0);
            keyClick(Qt.Key_Space);
            compare(chosenSpy.count, 1);
        }

        function test_no_wrap_home_end_tab_and_escape() {
            const selector = makeSelector();
            openSelector(selector);
            keyClick(Qt.Key_Up);
            compare(selector.choiceList.currentIndex, 0);
            keyClick(Qt.Key_End);
            compare(selector.choiceList.currentIndex, 3);
            keyClick(Qt.Key_Down);
            compare(selector.choiceList.currentIndex, 3);
            keyClick(Qt.Key_Tab);
            compare(selector.choiceList.currentIndex, 3);
            keyClick(Qt.Key_Tab, Qt.ShiftModifier);
            compare(selector.choiceList.currentIndex, 2);
            keyClick(Qt.Key_Home);
            compare(selector.choiceList.currentIndex, 0);
            keyClick(Qt.Key_Tab);
            compare(selector.choiceList.currentIndex, 1);
            keyClick(Qt.Key_Backtab);
            compare(selector.choiceList.currentIndex, 0);
            keyClick(Qt.Key_Escape);
            verify(!selector.dropdown.visible);
            verify(selector.field.activeFocus);
            tryCompare(selector.field, "visualFocus", true);
            compare(chosenSpy.count, 0);
        }

        function test_long_list_peeks_half_a_row_and_arrow_keys_contain_the_focused_row() {
            const selector = makeSelector({
                model: ["One", "Two", "Three", "Four", "Five"]
            });
            openSelector(selector);
            const list = selector.choiceList;
            const rowHeight = Style.popupChoiceRowHeight;
            compare(list.height, Style.popupChoiceVisibleRows * rowHeight);
            compare(list.height - 3 * rowHeight, rowHeight / 2);
            compare(list.layer.enabled, false);
            compare(list.layer.effect, null);
            for (let i = 0; i < 3; ++i)
                keyClick(Qt.Key_Down);
            compare(list.currentIndex, 3);
            const fourth = list.itemAtIndex(3);
            tryCompare(list, "contentY", 4 * rowHeight - list.height);
            compare(fourth.mapToItem(list, 0, fourth.height).y, list.height);
            keyClick(Qt.Key_Home);
            tryCompare(list, "contentY", 0);
            keyClick(Qt.Key_End);
            tryCompare(list, "contentY", 5 * rowHeight - list.height);
            compare(list.layer.enabled, false);
        }

        function test_pending_keeps_value_full_paint_and_accessible_text() {
            const selector = makeSelector({
                commit: "request"
            });
            selector.pending = true;
            selector.pendingText = "Switching";
            compare(selector.field.Accessible.description, "Switching");
            compare(selector.displayText, "One");
            compare(selector.field.background.color, Shared.PopupStyle.buttonFill);
            verify(selector.field.enabled);
            verify(!selector.waitingMark.visible);
            mouseClick(selector.field);
            selector.field.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Return);
            keyClick(Qt.Key_Space);
            verify(!selector.dropdown.visible);
            compare(chosenSpy.count, 0);
            wait(150);
            verify(!selector.waitingMark.visible);
            tryCompare(selector.waitingMark, "visible", true, 100);
            wait(400);
            compare(selector.displayText, "One");
            selector.pending = false;
            verify(!selector.waitingMark.visible);
            compare(selector.field.Accessible.description, "");
        }

        function test_fast_and_queued_requests() {
            const selector = makeSelector({
                commit: "request"
            });
            selector.pending = true;
            wait(80);
            selector.pending = false;
            verify(!selector.waitingMark.visible);
            selector.inFlight = false;
            selector.pending = true;
            wait(300);
            verify(!selector.waitingMark.visible);
            selector.inFlight = true;
            wait(150);
            verify(!selector.waitingMark.visible);
            tryCompare(selector.waitingMark, "visible", true, 100);
            selector.pending = false;
            verify(!selector.waitingMark.visible);
        }

        function test_geometry_elision_and_reserved_caret() {
            const selector = makeSelector();
            compare(selector.field.height, 40);
            compare(selector.field.y - (selector.labelItem.y + selector.labelItem.height), Style.spaceAttached);
            compare(selector.labelItem.font.pixelSize, 13);
            compare(selector.labelItem.color, Shared.PopupStyle.secondary);
            compare(selector.labelItem.elide, Text.ElideNone);
            compare(selector.field.background.radius, 6 * selector.cornerScale);
            const origin = selector.valueLabel.mapToItem(selector.field, 0, 0);
            compare(origin.x, 12);
            const slot = selector.caretSlot.mapToItem(selector.field, 0, 0);
            compare(selector.field.width - slot.x - selector.caretSlot.width, 10);
            compare(selector.caretSlot.width, 16);
            fuzzyCompare(slot.y + selector.caretSlot.height / 2, selector.field.height / 2, 0.001);
            selector.displayText = "A very long output device name that will be elided before the caret slot";
            verify(waitForRendering(selector));
            verify(selector.valueLabel.truncated);
            compare(selector.valueLabel.elide, Text.ElideRight);
            verify(selector.valueLabel.mapToItem(selector.field, selector.valueLabel.width, 0).x <= slot.x - Style.compactSpacing);
            selector.pending = true;
            tryCompare(selector.waitingMark, "visible", true, 300);
            compare(selector.caretSlot.mapToItem(selector.field, 0, 0), slot);
        }
    }
}
