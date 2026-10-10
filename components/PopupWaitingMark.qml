pragma ComponentBehavior: Bound
import QtQuick
import "PanelStyle.js" as Style

Item {
    id: root

    required property color color
    property real dotSize: Style.waitingDotSize
    property real gap: Style.waitingDotGap

    implicitWidth: dots.implicitWidth
    implicitHeight: dotSize

    Row {
        id: dots

        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        spacing: root.gap

        Repeater {
            model: 3

            Rectangle {
                objectName: "waitingDot"
                width: root.dotSize
                height: root.dotSize
                radius: root.dotSize / 2
                color: root.color
            }
        }
    }
}
