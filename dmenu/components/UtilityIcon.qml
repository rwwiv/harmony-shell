import QtQuick

Item {
    id: root
    property string kind: "down"
    property color color: "#e0e0e0"
    implicitWidth: 16
    implicitHeight: 16
    Accessible.ignored: true

    CustomIcon {
        objectName: "utilityVector"
        anchors.fill: parent
        kind: root.kind
        color: root.color
    }
}
