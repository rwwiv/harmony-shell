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
    width: parent.width + (adwaita ? 0 : inkInsetEnd)
    implicitHeight: adwaita ? Math.max(48, caption.implicitHeight + 12) : Style.popupSwitchTarget
    leftPadding: Math.max(0, width - trackWidth - rightPadding)
    Accessible.description: [known ? (checked ? "On" : "Off") : "Unknown", description].filter(Boolean).join(". ")

    Loader {
        id: icon
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: root.iconComponent
    }
    Column {
        id: caption
        anchors.verticalCenter: parent.verticalCenter
        x: icon.width + Style.innerInset
        width: Math.max(0, root.leftPadding - x - Style.innerInset)
        spacing: 2
        Text {
            objectName: "toggleLabel"
            width: parent.width
            text: root.text
            font.family: root.font.family
            textFormat: Text.PlainText
            font.pixelSize: Style.primarySize
            color: root.textColor
            elide: Text.ElideRight
            Accessible.ignored: true
        }
        Text {
            visible: !!root.adwaita && root.description.length > 0
            width: parent.width
            text: root.description
            font.family: root.font.family
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: root.adwaita?.secondary ?? PopupStyle.secondary
            wrapMode: Text.Wrap
            Accessible.ignored: true
        }
    }
}
