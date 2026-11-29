import QtQuick
import "components" as Shared
import "components/PanelStyle.js" as Style

Row {
    id: root
    property var controller: null
    readonly property string label: controller ? controller.feedback : ""
    readonly property bool recording: controller && ["recording", "streaming"].includes(controller.snapshot.state)
    spacing: 6
    visible: label.length > 0
    height: 28
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 5
        height: 5
        radius: root.recording ? 2.5 : 0
        color: root.recording ? "#de6e7c" : Shared.PopupStyle.barForeground
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        textFormat: Text.PlainText
        font.pixelSize: Style.secondarySize
        color: Shared.PopupStyle.barForeground
    }
}
