import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".."
import "../PanelStyle.js" as Style

Item {
    id: fixture
    width: 400
    height: 500
    Component {
        id: rowComponent
        PropertyRow {
            width: 328
            horizontalPadding: 0
            label: "IPv6"
            value: "fd7a:115c:a1e0::1"
        }
    }
    Component {
        id: frameComponent
        PanelPopupFrame {
            width: 360
            height: implicitHeight
            animationsEnabled: false
            contentComponent: PropertyRow {
                horizontalPadding: 0
                label: "Address"
                value: "100.64.0.1"
            }
        }
    }
    Component {
        id: listComponent
        PropertyList {
            width: 328
            rows: [
                {
                    label: "Signal",
                    value: "Unknown"
                },
                {
                    label: "IPv4",
                    value: "None"
                }
            ]
        }
    }
    Controls.TextArea {
        id: clipboardProbe
        visible: false
    }
    TestCase {
        name: "PropertyRow"
        when: windowShown
        function test_quiet_label_content_value_and_two_distinguishing_signals() {
            const row = createTemporaryObject(rowComponent, fixture);
            compare(row.labelItem.font.pixelSize, Style.quietSize);
            compare(row.valueItem.font.pixelSize, Style.contentSize);
            compare(row.labelItem.color, PopupStyle.secondary);
            compare(row.valueItem.color, PopupStyle.foreground);
            const signals = Number(row.labelItem.font.pixelSize !== row.valueItem.font.pixelSize) + Number(row.labelItem.font.weight !== row.valueItem.font.weight) + Number(row.labelItem.color !== row.valueItem.color);
            verify(signals >= 2);
            for (const text of [row.labelItem, row.valueItem]) {
                verify(!text.activeFocusOnTab);
                verify(text.readOnly && text.selectByMouse && text.selectByKeyboard);
                compare(text.textFormat, TextEdit.PlainText);
            }
            compare(row.valueItem.horizontalAlignment, Text.AlignRight);
            compare(row.valueItem.x + row.valueItem.width, row.availableWidth);
        }
        function test_missing_values_are_the_callers_words_without_an_invented_placeholder() {
            const row = createTemporaryObject(rowComponent, fixture);
            for (const value of ["Unknown", "None", ""]) {
                row.value = value;
                compare(row.valueItem.text, value);
            }
        }
        function test_stack_threshold_and_attached_list_spacing() {
            const row = createTemporaryObject(rowComponent, fixture);
            row.width = 239;
            verify(row.stacked);
            compare(row.valueItem.x, 0);
            compare(row.valueItem.y, row.labelItem.implicitHeight + Style.spaceAttached);
            compare(row.valueItem.width, row.availableWidth);
            row.width = 240;
            verify(!row.stacked);
            compare(row.valueItem.y, row.labelItem.y);
            compare(row.valueItem.x, row.labelColumnWidth + Style.compactSpacing);
            const list = createTemporaryObject(listComponent, fixture);
            compare(list.contentItem.spacing, Style.spaceAttached);
        }
        function test_copy_by_pointer_and_shift_f10_and_escape_restore_focus() {
            const frame = createTemporaryObject(frameComponent, fixture);
            const value = frame.loadedContent.valueItem;
            const menu = findChild(frame, "textContextMenu");
            value.forceActiveFocus(Qt.MouseFocusReason);
            value.selectAll();
            mouseClick(value, value.width / 2, value.height / 2, Qt.RightButton);
            tryCompare(menu, "visible", true);
            const copy = findChild(menu.contentItem, "copyTextAction");
            verify(copy.enabled);
            mouseClick(copy);
            tryCompare(menu, "visible", false);
            clipboardProbe.clear();
            clipboardProbe.paste();
            compare(clipboardProbe.text, value.text);
            verify(value.activeFocus);
            value.selectAll();
            keyClick(Qt.Key_F10, Qt.ShiftModifier);
            tryCompare(menu, "visible", true);
            verify(copy.enabled);
            mouseClick(copy);
            clipboardProbe.clear();
            clipboardProbe.paste();
            compare(clipboardProbe.text, value.text);
            keyClick(Qt.Key_Menu);
            tryCompare(menu, "visible", true);
            keyClick(Qt.Key_Escape);
            tryCompare(menu, "visible", false);
            verify(value.activeFocus);
            compare(value.text, "100.64.0.1");
        }
    }
}
