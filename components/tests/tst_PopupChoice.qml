pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style

TestCase {
    id: tests
    name: "PopupChoice"
    when: windowShown
    visible: true
    width: 400
    height: 360

    Component {
        id: choiceComponent
        Shared.PopupChoice {
            x: 20
            y: 20
            width: 220
            popupHost: tests
            animationsEnabled: false
            model: ["One", "Two", "Three", "Four"]
        }
    }
    SignalSpy {
        id: activated
        signalName: "activated"
    }
    function init() {
        failOnWarning(/.*/);
        activated.clear();
    }
    function choice(properties) {
        const item = createTemporaryObject(choiceComponent, tests, properties || {});
        verify(item);
        activated.target = item;
        return item;
    }

    function test_long_choice_list_peeks_half_of_the_next_row_and_draws_no_ramp() {
        const item = choice({
            model: ["One", "Two", "Three", "Four", "Five"]
        });
        const list = open(item);
        tryVerify(() => list.itemAtIndex(3) !== null);
        const fourth = list.itemAtIndex(3);
        compare(list.height, Style.popupChoiceVisibleRows * Style.popupChoiceRowHeight);
        compare(fourth.y, 3 * Style.popupChoiceRowHeight);
        compare(list.height - fourth.y, fourth.height / 2);
        compare(list.layer.enabled, false);
        compare(list.layer.effect, null);
        compare(findChild(list.parent, "popupEdgeFadeEffect"), null);
    }
    function test_down_arrow_reveals_the_fourth_row_whole_with_no_inset() {
        const item = choice({
            model: ["One", "Two", "Three", "Four", "Five"]
        });
        item.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        tryCompare(item.popup, "opened", true);
        const list = item.popup.list;
        for (let i = 0; i < 3; ++i)
            keyClick(Qt.Key_Down);
        compare(item.highlightedIndex, 3);
        tryVerify(() => list.itemAtIndex(3) !== null);
        const fourth = list.itemAtIndex(3);
        tryCompare(list, "contentY", 4 * Style.popupChoiceRowHeight - list.height);
        compare(fourth.mapToItem(list, 0, fourth.height).y, list.height);
        compare(list.layer.enabled, false);
    }
    function open(item) {
        item.popup.open();
        tryCompare(item.popup, "opened", true);
        tryVerify(() => item.popup.list.itemAtIndex(0) !== null);
        return item.popup.list;
    }
    function test_pointer_selects_once_and_preserves_closed_geometry() {
        const item = choice({
            flat: true,
            horizontalAlignment: Text.AlignRight
        });
        const before = [item.x, item.y, item.width, item.height, item.contentItem.x, item.contentItem.width, item.indicator.x];
        mouseClick(item);
        tryCompare(item.popup, "opened", true);
        const list = item.popup.list;
        tryVerify(() => list.itemAtIndex(1) !== null);
        const row = list.itemAtIndex(1);
        compare(row.height, 36);
        compare(row.width, list.width);
        compare(row.background.color.a, 0);
        mouseMove(row);
        verify(row.background.color.a > 0);
        verify(!row.selectionMarked);
        verify(list.itemAtIndex(0).selectionMarked);
        mouseClick(row);
        tryCompare(item.popup, "visible", false);
        compare(item.currentIndex, 1);
        compare(activated.count, 1);
        compare(activated.signalArguments[0][0], 1);
        verify(item.activeFocus);
        compare([item.x, item.y, item.width, item.height, item.contentItem.x, item.contentItem.width, item.indicator.x], before);
    }
    function test_keyboard_navigation_does_not_move_selection() {
        const item = choice();
        item.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        tryCompare(item.popup, "opened", true);
        const list = item.popup.list;
        keyClick(Qt.Key_Down);
        compare(item.highlightedIndex, 1);
        compare(item.currentIndex, 0);
        compare(activated.count, 0);
        const row = list.itemAtIndex(1);
        verify(!row.Accessible.checked);
        verify(list.itemAtIndex(0).Accessible.checked);
        const ring = findChild(row, "popupFocusRing");
        verify(ring.visible);
        compare(ring.inset, true);
        compare(ring.x, 1);
        compare(row.background.border.width, 0);
        compare(row.background.color, Shared.PopupStyle.buttonFocus);
        mouseMove(row);
        verify(!ring.visible);
        compare(row.background.border.width, 0);
        compare(row.background.color, Shared.PopupStyle.hoverFill);
        keyClick(Qt.Key_Up);
        compare(item.highlightedIndex, 0);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        tryCompare(item.popup, "visible", false);
        compare(item.currentIndex, 1);
        compare(activated.count, 1);
        verify(item.activeFocus);
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Escape);
        tryCompare(item.popup, "visible", false);
        compare(item.currentIndex, 1);
        compare(activated.count, 1);
    }
    function test_role_model_and_selection_readback() {
        const item = choice({
            model: [
                {
                    name: "First"
                },
                {
                    name: "Second"
                }
            ],
            textRole: "name",
            currentIndex: 1
        });
        const list = open(item);
        compare(list.itemAtIndex(0).label.text, "First");
        compare(list.itemAtIndex(1).Accessible.name, "Second");
        verify(list.itemAtIndex(1).selectionMarked);
        item.currentIndex = 0;
        verify(list.itemAtIndex(0).selectionMarked);
        verify(!list.itemAtIndex(1).selectionMarked);
        compare(activated.count, 0);
        item.popup.close();
    }
    function test_native_delegate_uses_clamped_list_width_data() {
        return [
            {
                tag: "120",
                width: 120
            },
            {
                tag: "210",
                width: 210
            },
            {
                tag: "328",
                width: 328
            },
            {
                tag: "narrow-host",
                width: 500
            }
        ];
    }
    function test_native_delegate_uses_clamped_list_width(data) {
        const item = choice({
            width: data.width
        });
        const list = open(item);
        compare(item.popup.width, Math.min(item.width, tests.width - 16));
        compare(list.width, item.popup.width);
        const row = list.itemAtIndex(0);
        compare(row.width, list.width);
        compare(row.label.x, 0);
        compare(row.label.mapToItem(row, 0, 0).x, 12);
        verify(row.Accessible.checkable && row.Accessible.checked);
        verify(row.selectionIndicator && row.selectionIndicatorTrailing);
        const mark = findChild(row, "selectionMark");
        verify(mark.visible);
        compare(mark.opacity, 1);
        verify(mark.x >= row.label.x + row.label.width);
        compare(mark.x + mark.width, row.contentItem.width);
        compare(row.background.color, Shared.PopupStyle.selectedFill);
        verify(!Qt.colorEqual(row.background.color, Shared.PopupStyle.hoverFill));
        compare(row.label.color, list.itemAtIndex(1).label.color);
        item.width = 120;
        tryCompare(row, "width", 120);
        item.popup.close();
        compare(activated.count, 0);
        verify(item.activeFocus);
    }
    function test_narrow_long_list_scrolls_within_host() {
        const item = choice({
            width: 130,
            x: 320,
            y: 260,
            model: ["An extremely long option label", "Two", "Three", "Four", "Five", "Six"]
        });
        item.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        tryCompare(item.popup, "opened", true);
        const list = item.popup.list;
        compare(list.height, Style.popupChoiceVisibleRows * Style.popupChoiceRowHeight);
        compare(item.popup.height, list.height + 2 * Style.compactSpacing);
        compare(list.itemAtIndex(0).label.elide, Text.ElideRight);
        verify(list.itemAtIndex(0).label.truncated);
        const point = item.popup.background.mapToItem(tests, 0, 0);
        verify(point.x >= 0 && point.x + item.popup.width <= tests.width);
        verify(point.y >= 0 && point.y + item.popup.height <= item.y);
        for (let i = 0; i < 5; ++i)
            keyClick(Qt.Key_Down);
        compare(item.highlightedIndex, 5);
        tryVerify(() => list.contentY > 0);
        keyClick(Qt.Key_Enter);
        compare(item.currentIndex, 5);
        compare(activated.count, 1);
        verify(!item.popup.visible);
    }
}
