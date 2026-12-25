import "PanelStyle.js" as Style
import QtQuick
import QtQuick.Controls.Basic as Controls

Controls.Control {
    id: root
    property var adwaita: null

    property string label: ""
    property string value: ""
    property bool monospace: false
    property real labelColumnWidth: Math.min(92, availableWidth * 0.35)
    property bool stacked: availableWidth < 240
    property alias labelItem: labelText
    property alias valueItem: valueText

    padding: 0
    horizontalPadding: Style.innerInset
    implicitHeight: Math.max(20, stacked ? labelText.implicitHeight + Style.spaceAttached + valueText.implicitHeight : Math.max(labelText.implicitHeight, valueText.implicitHeight)) + topPadding + bottomPadding

    contentItem: Item {
        SelectableLabel {
            id: labelText

            objectName: "propertyLabel"
            width: root.stacked ? parent.width : root.labelColumnWidth
            text: root.label
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: root.adwaita?.secondary ?? PopupStyle.secondary
            wrapMode: Text.Wrap
        }

        SelectableLabel {
            id: valueText

            objectName: "propertyValue"
            x: root.stacked ? 0 : root.labelColumnWidth + Style.compactSpacing
            y: root.stacked ? labelText.implicitHeight + Style.spaceAttached : 0
            width: Math.max(0, parent.width - x)
            text: root.value
            textFormat: Text.PlainText
            font.family: root.monospace ? PopupStyle.monospaceFontFamily : root.font.family
            font.pixelSize: Style.contentSize
            color: root.adwaita?.foreground ?? PopupStyle.foreground
            horizontalAlignment: Text.AlignRight
            wrapMode: Text.Wrap
        }
    }
}
