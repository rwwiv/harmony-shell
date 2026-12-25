import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

Controls.ScrollBar {
    id: root
    required property Flickable view
    property var adwaita: null
    property bool held: false
    readonly property bool shown: size < 1 && (held || hovered || pressed)
    parent: view.parent
    anchors.top: view.top
    anchors.bottom: view.bottom
    x: view.x + view.width - width
    implicitWidth: Style.scrollBarWidth
    padding: 2
    minimumSize: 0.1
    hoverEnabled: true
    policy: Controls.ScrollBar.AsNeeded
    visible: size < 1

    function activity() {
        held = size < 1;
        if (held)
            hold.restart();
        else
            hold.stop();
    }
    onHoveredChanged: activity()
    onPressedChanged: activity()
    onSizeChanged: if (size >= 1) {
        held = false;
        hold.stop();
    }
    Connections {
        target: root.view
        function onContentYChanged() {
            root.activity();
        }
    }
    Timer {
        id: hold
        interval: Style.scrollIndicatorHold
        onTriggered: if (!root.hovered && !root.pressed)
            root.held = false
    }
    contentItem: Rectangle {
        implicitWidth: 4
        implicitHeight: 40
        radius: root.adwaita ? width / 2 : Style.radius
        border.width: Style.borderWidth
        color: root.adwaita ? root.adwaita.ink(root.pressed ? 0.70 : root.hovered ? 0.40 : 0.20)
            : root.pressed ? PopupStyle.foreground : PopupStyle.secondary
        opacity: root.shown ? 1 : 0
    }
}
