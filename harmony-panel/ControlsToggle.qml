pragma ComponentBehavior: Bound
import QtQuick
import "components"
import "components/PanelStyle.js" as Style

// The label and track share a pointer target and a single keyboard stop.
PopupSwitch {
    id: root
    required property Component iconComponent
    property string description: ""
    size: "compact"
    width: parent.width + inkInsetEnd
    leftPadding: Math.max(0, width - trackWidth - rightPadding)
    Accessible.description: [known ? (checked ? "On" : "Off") : "Unknown", description].filter(Boolean).join(". ")

    Loader {
        id: icon
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: root.iconComponent
    }
    Text {
        objectName: "toggleLabel"
        anchors.verticalCenter: parent.verticalCenter
        x: icon.width + Style.innerInset
        width: Math.max(0, root.leftPadding - x - Style.innerInset)
        text: root.text
        textFormat: Text.PlainText
        font.pixelSize: Style.primarySize
        color: root.textColor
        elide: Text.ElideRight
        Accessible.ignored: true
    }
}
