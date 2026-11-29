pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root
    property color strokeColor: "#ffffff"
    visible: width > 0 && height > 0

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 1
        border.color: root.strokeColor
    }
}
