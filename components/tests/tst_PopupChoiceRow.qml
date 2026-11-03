pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style

TestCase {
    id: tests
    name: "PopupChoiceRow"
    when: windowShown
    visible: true
    width: 400
    height: 360

    Component {
        id: rowComponent
        Shared.PopupChoiceRow {
            x: 20
            y: 20
            width: 220
            text: "First"
            animationsEnabled: false
        }
    }
    SignalSpy {
        id: clicked
        signalName: "clicked"
    }
    function init() {
        failOnWarning(/.*/);
        clicked.clear();
        mouseMove(tests, 390, 350);
    }
    function row(properties) {
        const item = createTemporaryObject(rowComponent, tests, properties || {});
        verify(item);
        clicked.target = item;
        return item;
    }
    function test_pointer_activates_once_without_changing_selection_or_geometry() {
        const item = row();
        const before = [item.x, item.y, item.width, item.height, item.label.x, item.label.width];
        compare(item.height, Style.popupChoiceRowHeight);
        compare(item.background.color.a, 0);
        mouseMove(item);
        verify(item.background.color.a > 0);
        verify(!item.selectionMarked);
        mouseClick(item);
        compare(clicked.count, 1);
        verify(!item.selectionMarked);
        compare([item.x, item.y, item.width, item.height, item.label.x, item.label.width], before);
    }
    function test_keyboard_highlight_and_hover_do_not_change_selection() {
        const selected = row({
            selectionMarked: true,
            y: 80
        });
        const item = row({
            keyboardHighlighted: true
        });
        verify(!item.Accessible.checked);
        verify(selected.Accessible.checked);
        const ring = findChild(item, "popupFocusRing");
        verify(ring.visible);
        compare(ring.inset, true);
        compare(ring.x, 1);
        compare(item.background.border.width, 0);
        compare(item.background.color, Shared.PopupStyle.buttonFocus);
        item.keyboardHighlighted = false;
        mouseMove(item);
        verify(!ring.visible);
        compare(item.background.border.width, 0);
        compare(item.background.color, Shared.PopupStyle.hoverFill);
        verify(!item.Accessible.checked);
        verify(selected.Accessible.checked);
        compare(clicked.count, 0);
    }
    function test_selection_readback_updates_accessibility_without_activation() {
        const first = row();
        const second = row({
            text: "Second",
            selectionMarked: true,
            y: 80
        });
        compare(first.label.text, "First");
        compare(second.Accessible.name, "Second");
        verify(second.Accessible.checked);
        first.selectionMarked = true;
        second.selectionMarked = false;
        verify(first.Accessible.checked);
        verify(!second.Accessible.checked);
        compare(clicked.count, 0);
    }
    function test_row_uses_available_width_data() {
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
                tag: "clamped-host",
                width: tests.width - 16
            }
        ];
    }
    function test_row_uses_available_width(data) {
        const item = row({
            width: data.width,
            selectionMarked: true
        });
        const unselected = row({
            y: 80
        });
        compare(item.width, data.width);
        compare(item.label.x, 0);
        compare(item.label.mapToItem(item, 0, 0).x, 12);
        verify(item.Accessible.checkable && item.Accessible.checked);
        verify(item.selectionIndicator && item.selectionIndicatorTrailing);
        const mark = findChild(item, "selectionMark");
        verify(mark.visible);
        compare(mark.opacity, 1);
        verify(mark.x >= item.label.x + item.label.width);
        compare(mark.x + mark.width, item.contentItem.width);
        compare(item.background.color, Shared.PopupStyle.selectedFill);
        verify(!Qt.colorEqual(item.background.color, Shared.PopupStyle.hoverFill));
        compare(item.label.color, unselected.label.color);
        item.width = 120;
        compare(item.width, 120);
        compare(mark.x + mark.width, item.contentItem.width);
        compare(clicked.count, 0);
    }
    function test_long_label_elides_without_losing_accessible_name() {
        const text = "An extremely long option label";
        const item = row({
            width: 130,
            text: text
        });
        compare(item.label.elide, Text.ElideRight);
        verify(item.label.truncated);
        compare(item.Accessible.name, text);
    }
}
