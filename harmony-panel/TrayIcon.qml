pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root
    property color color: "#e0e0e0"
    readonly property rect layoutBounds: Qt.rect(0, 0, 16, 16)
    readonly property rect opticalBounds: Qt.rect(0, 0, 15, 16)
    implicitWidth: 16
    implicitHeight: 16
    Row {
        anchors.centerIn: parent
        spacing: 3 * Math.min(root.width, root.height) / 16
        Repeater {
            model: 3
            Rectangle {
                width: 3 * Math.min(root.width, root.height) / 16
                height: width
                radius: width / 2
                color: root.color
            }
        }
    }
}
