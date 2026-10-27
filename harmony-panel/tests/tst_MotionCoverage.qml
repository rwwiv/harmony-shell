import QtQuick
import QtTest
import ".."
import "../components" as Shared

TestCase {
    id: testCase
    name: "MotionCoverage"
    when: windowShown
    visible: true
    width: 800
    height: 650
    Component {
        id: calendarFactory
        CalendarMenu {
            now: new Date(2026, 8, 30)
            width: 328
            height: implicitHeight
        }
    }
    Component {
        id: tileFactory
        ControlsTile {
            width: 150
            text: "Toggle"
            modeEnabled: false
        }
    }
    Component {
        id: barFactory
        ControlsButton {}
    }
    Component {
        id: captureFactory
        CaptureActionRow {
            width: 180
            text: "Capture"
            interaction: QtObject {
                property bool pointerActive: true
                property int activeCandidate: -1
                property var actionDropdown: ({
                        visible: false
                    })
                function usePointer(index) {
                    pointerActive = true;
                }
            }
        }
    }
    function init() {
        mouseMove(testCase, 790, 640);
    }
    Component {
        id: frameFactory
        Shared.PanelPopupFrame {
            width: 360
            height: implicitHeight
            contentComponent: Component {
                Item {
                    property bool animationsEnabled: true
                    property int revision: 0
                    readonly property int contentTransitionKey: revision
                    implicitHeight: 160
                    signal viewChanged
                    function changeTask() {
                        revision++;
                        viewChanged();
                    }
                }
            }
        }
    }
    function test_task_replacement_fades_new_content_only_and_optout_settles() {
        const frame = createTemporaryObject(frameFactory, testCase);
        const motion = findChild(frame, "taskEntrance");
        compare(motion.amount, 1);
        frame.menu.viewChanged();
        compare(motion.amount, 1);
        frame.menu.changeTask();
        compare(frame.menu.revision, 1);
        compare(motion.amount, 0);
        const geometry = [frame.width, frame.height, frame.loadedContent.x, frame.loadedContent.y];
        tryVerify(() => motion.amount > 0 && motion.amount < 1);
        frame.menu.changeTask();
        compare(frame.menu.revision, 2);
        compare(motion.amount, 0);
        tryCompare(motion, "amount", 1);
        compare([frame.width, frame.height, frame.loadedContent.x, frame.loadedContent.y], geometry);
        frame.menu.changeTask();
        frame.animationsEnabled = false;
        compare(motion.amount, 1);
        verify(!motion.running);
        frame.menu.changeTask();
        compare(motion.amount, 1);
        frame.animationsEnabled = true;
        frame.contentMotionEnabled = false;
        frame.menu.changeTask();
        compare(motion.amount, 1);
        frame.contentMotionEnabled = true;
        compare(motion.amount, 1);
        frame.menu.changeTask();
        frame.enabled = false;
        compare(motion.amount, 1);
        verify(!motion.running);
    }
    function test_calendar_month_navigation_comparison_data() {
        return [
            {
                tag: "together",
                together: true
            },
            {
                tag: "opaque",
                together: false
            }
        ];
    }
    function test_calendar_month_navigation_comparison(data) {
        const state = Qt.createQmlObject('import QtQuick; QtObject { property var snapshot: ({first: "2026-08-01", last: "2027-01-01", status: "ready", events: []}); function requestRange(date) {} }', testCase);
        const calendar = createTemporaryObject(calendarFactory, testCase, {
            calendarState: state,
            monthFadeTogether: data.together
        });
        calendar.reset();
        const month = findChild(calendar, "calendarMonthEntrance");
        const agenda = findChild(calendar, "calendarAgendaEntrance");
        const group = findChild(calendar, "calendarAgendaGroup");
        compare(month.amount, 1);
        calendar.select(new Date(2026, 9, 5), true);
        compare(calendar.selectedDate.getMonth(), 9);
        compare(month.amount, 0);
        compare(agenda.amount, 1);
        compare(group.opacity, data.together ? 0 : 1);
        calendar.select(new Date(2026, 9, 6), true);
        compare(month.amount, 1);
        compare(agenda.amount, 0);
        compare(group.opacity, 0);
        calendar.select(new Date(2026, 10, 6), true);
        compare(month.amount, 0);
        compare(agenda.amount, 1);
        tryVerify(() => month.amount > 0 && month.amount < 1);
        tryCompare(month, "amount", 1);
        calendar.select(new Date(2026, 10, 7), true);
        compare(month.amount, 1);
        compare(agenda.amount, 0);
        compare(group.opacity, 0);
        calendar.select(new Date(2026, 11, 7), true);
        compare(month.amount, 0);
        compare(agenda.amount, 1);
        calendar.animationsEnabled = false;
        compare(agenda.amount, 1);
        compare(group.opacity, 1);
        calendar.select(new Date(2026, 11, 7), true);
        compare(month.amount, 1);
        compare(agenda.amount, 1);
        calendar.animationsEnabled = true;
        calendar.select(new Date(2026, 11, 6), true, true);
        compare(month.amount, 1);
        compare(agenda.amount, 1);
        state.destroy();
    }
    function test_capture_custom_background_fades_pointer_and_keyboard_is_immediate() {
        const button = createTemporaryObject(captureFactory, testCase);
        verify(waitForRendering(button));
        const resting = button.background.color;
        mouseMove(button, 20, 15);
        verify(button.hovered);
        verify(button.background.color !== Shared.PopupStyle.buttonFocus);
        tryCompare(button.background, "color", Shared.PopupStyle.buttonFocus);
        button.animationsEnabled = false;
        mouseMove(testCase, 790, 640);
        compare(button.background.color, resting);
        button.interaction.pointerActive = false;
        button.forceActiveFocus(Qt.TabFocusReason);
        compare(button.background.color, Shared.PopupStyle.buttonFocus);
    }
    function test_calendar_selection_and_pointer_keep_geometry_and_focus() {
        const calendar = createTemporaryObject(calendarFactory, testCase);
        calendar.reset();
        verify(waitForRendering(calendar));
        let day;
        for (let i = 0; i < 42; i++) {
            const candidate = findChild(calendar, "calendarDay" + i);
            if (!candidate.selected && candidate.date.getMonth() === 8) {
                day = candidate;
                break;
            }
        }
        const height = calendar.height;
        const x = day.x;
        const chip = findChild(day, "calendarChip");
        mouseMove(day, 10, 10);
        verify(chip.color !== Shared.PopupStyle.buttonHover);
        tryCompare(chip, "color", Shared.PopupStyle.buttonHover);
        calendar.select(day.date, false);
        verify(day.Accessible.checked);
        tryVerify(() => day.selectionAmount > 0 && day.selectionAmount < 1);
        day.forceActiveFocus(Qt.TabFocusReason);
        const ring = findChild(day, "popupFocusRing");
        verify(ring.visible);
        verify(!ring.inset);
        compare(ring.border.width, 2);
        compare(ring.border.color, Qt.rgba(238 / 255, 241 / 255, 238 / 255, 0.78));
        calendar.animationsEnabled = false;
        compare(day.selectionAmount, 1);
        compare(day.x, x);
        compare(calendar.height, height);
    }
    function test_toggle_disable_and_unknown_finish_in_flight_state_and_pointer() {
        const tile = createTemporaryObject(tileFactory, testCase);
        verify(waitForRendering(tile));
        tile.ownChange = true;
        tile.modeEnabled = true;
        tile.ownChange = false;
        tryVerify(() => tile.stateAmount > 0 && tile.stateAmount < 1);
        tile.busy = true;
        verify(tile.enabled);
        verify(tile.stateAmount > 0 && tile.stateAmount < 1);
        tile.modeEnabled = null;
        compare(tile.stateAmount, 0);
        tile.busy = false;
        tile.modeEnabled = false;
        mouseMove(tile, 10, 10);
        tile.animationsEnabled = false;
        compare(tile.pointerMotion.hoverAmount, 1);
        compare(tile.background.color, Shared.PopupStyle.buttonHover);
    }
    function test_bar_hover_fades_without_changing_approved_envelope() {
        const button = createTemporaryObject(barFactory, testCase, {
            centerPitch: 38
        });
        verify(waitForRendering(button));
        compare(button.width, 38);
        const bounds = button.layoutBounds;
        mouseMove(button, 10, 10);
        verify(button.foregroundColor !== Qt.color("#ffffff"));
        tryCompare(button, "foregroundColor", Qt.color("#ffffff"));
        mouseMove(testCase, 790, 640);
        button.animationsEnabled = false;
        compare(button.foregroundColor, Qt.color("#e0e0e0"));
        compare(button.layoutBounds, bounds);
        compare(button.width, 38);
    }
}
