import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects

Control {
    id: root
    property var adwaita: null
    property color outline: "transparent"
    default property alias rows: column.data
    width: parent.width
    padding: adwaita ? 12 : 0
    implicitHeight: (contentItem?.implicitHeight ?? 0) + topPadding + bottomPadding
    focusPolicy: Qt.NoFocus
    Accessible.ignored: true
    background: Rectangle {
        id: card
        visible: !!root.adwaita
        radius: root.adwaita?.groupRadius ?? 0
        color: root.adwaita?.group ?? "transparent"
        border.width: root.outline.a > 0 ? 1 : 0
        border.color: root.outline
        RectangularShadow {
            anchors.fill: parent
            z: -1
            radius: card.radius
            blur: 3
            offset.y: 1
            color: "#16000006"
        }
    }
    contentItem: Column {
        id: column
        spacing: root.spacing
    }
}
