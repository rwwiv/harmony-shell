import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".."

Item {
    id: fixture
    width: 400
    height: 500
    Component {
        id: frameComponent
        PanelPopupFrame {
            width: 360
            height: implicitHeight
            contentComponent: SelectableLabel {
                text: "Selectable notification status"
            }
        }
    }
    Controls.TextArea {
        id: clipboardProbe
        visible: false
    }
    TestCase {
        name: "TextContextMenu"
        when: windowShown
        function test_selection_copy_select_all_and_escape_in_surface() {
            const frame = createTemporaryObject(frameComponent, fixture);
            const label = frame.loadedContent;
            const menu = findChild(frame, "textContextMenu");
            label.forceActiveFocus();
            label.select(0, 10);
            label.Controls.ContextMenu.requested(Qt.point(20, 10));
            tryCompare(menu, "visible", true);
            compare(menu.popupType, Controls.Popup.Item);
            compare(frame.textMenuSurface, menu.surface);
            compare(label.selectedText, "Selectable");
            const copy = findChild(menu.contentItem, "copyTextAction");
            verify(copy.enabled);
            mouseClick(copy);
            tryCompare(menu, "visible", false);
            // Offscreen platform has an isolated clipboard, not the live Wayland clipboard.
            clipboardProbe.paste();
            compare(clipboardProbe.text, "Selectable");
            label.deselect();
            frame.openTextContextMenu(label, Qt.point(300, 10));
            tryCompare(menu, "visible", true);
            verify(!copy.enabled);
            mouseClick(findChild(menu.contentItem, "selectAllTextAction"));
            compare(label.selectedText, label.text);
            frame.openTextContextMenu(label, Qt.point(20, 10));
            tryCompare(menu, "visible", true);
            keyClick(Qt.Key_Escape);
            tryCompare(menu, "visible", false);
            compare(frame.textMenuSurface, null);
            verify(label.activeFocus);
            keyClick(Qt.Key_Menu);
            tryCompare(menu, "visible", true);
            keyClick(Qt.Key_Escape);
            tryCompare(menu, "visible", false);
        }
        function test_outside_click_and_frame_reset_close_menu() {
            const frame = createTemporaryObject(frameComponent, fixture);
            const menu = findChild(frame, "textContextMenu");
            frame.openTextContextMenu(frame.loadedContent, Qt.point(20, 10));
            tryCompare(menu, "visible", true);
            mouseClick(fixture, 390, 400);
            tryCompare(menu, "visible", false);
            frame.openTextContextMenu(frame.loadedContent, Qt.point(20, 10));
            tryCompare(menu, "visible", true);
            frame.resetScroll();
            tryCompare(menu, "visible", false);
        }
    }
}
