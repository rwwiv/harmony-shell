pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

// Label geometry and inherited fonts, with native selection/copy shortcuts.
Controls.TextArea {
    id: root
    property bool animationsEnabled: true
    property var standaloneContextMenu: null
    // Qt 6.11's default TextArea menu may create a separate native window.
    // Handle the platform context request (mouse or keyboard) inside our host.
    Controls.ContextMenu.menu: null
    function contextHost(item: var): var {
        if (!item)
            return null;
        if (typeof item.openTextContextMenu === "function")
            return item;
        return contextHost(item.parent);
    }
    Controls.ContextMenu.onRequested: position => root.openContextMenu(position)
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
            root.openContextMenu(Qt.point(root.cursorRectangle.x, root.cursorRectangle.y + root.cursorRectangle.height));
            event.accepted = true;
        }
    }
    function openContextMenu(position) {
        const host = root.contextHost(root.parent);
        if (host) {
            host.openTextContextMenu(root, position);
            return;
        }
        if (!standaloneContextMenu)
            standaloneContextMenu = contextFactory.createObject(root);
        standaloneContextMenu.openFor(root, position, Controls.Overlay.overlay);
    }
    Component {
        id: contextFactory
        TextContextMenu {
            animationsEnabled: root.animationsEnabled
        }
    }
    readOnly: true
    selectByMouse: true
    selectByKeyboard: true
    textFormat: TextEdit.PlainText
    wrapMode: TextEdit.Wrap
    padding: 0
    // Basic TextArea otherwise adds 4px on the left, even when padding is zero.
    leftPadding: padding
    background: null
    color: PopupStyle.foreground
    selectionColor: PopupStyle.buttonFocus
    selectedTextColor: PopupStyle.foreground
    font.pixelSize: Style.secondarySize
    // Pointer focus enables Shift+arrows/Ctrl+C without adding every datum to Tab.
    activeFocusOnTab: false
    Accessible.role: Accessible.StaticText
    Accessible.name: text
}
