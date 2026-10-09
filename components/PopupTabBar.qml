import QtQuick
import QtQuick.Controls.Basic as Controls

Controls.TabBar {
    id: root
    property real cornerScale: PopupStyle.cornerScale
    property bool animationsEnabled: true
    padding: 0
    spacing: 0
    clip: true
    Accessible.role: Accessible.PageTabList
    background: Item {
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: PopupStyle.popupEdge
        }
    }
}
