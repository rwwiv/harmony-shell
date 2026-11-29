pragma ComponentBehavior: Bound
import QtQuick
import "components"
import "components/PanelStyle.js" as Style

// A round mode toggle with its label underneath. The circle carries the
// ControlsTile state machinery (fade, pointer fills, accent, unknown state).
Column {
    id: root
    property string text: ""
    property alias modeEnabled: tile.modeEnabled
    property alias busy: tile.busy
    property alias ownChange: tile.ownChange
    property alias iconComponent: tile.iconComponent
    property alias animationsEnabled: tile.animationsEnabled
    readonly property alias tile: tile
    readonly property alias foregroundColor: tile.foregroundColor
    property real diameter: 48
    property bool labelVisible: true
    signal clicked
    spacing: Style.spaceRelated

    ControlsTile {
        id: tile
        objectName: root.objectName ? root.objectName + "Tile" : ""
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.diameter
        implicitHeight: root.diameter
        cornerRadius: root.diameter / 2
        accentEnabled: true
        iconSize: 22
        iconSpacing: 0
        horizontalPadding: (root.diameter - iconSize) / 2
        verticalPadding: 0
        // The label below names the control; the circle shows only the icon.
        text: ""
        Accessible.name: root.text
        onClicked: root.clicked()
    }
    Text {
        objectName: root.objectName ? root.objectName + "Label" : ""
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.labelVisible
        width: root.width
        horizontalAlignment: Text.AlignHCenter
        text: root.text
        font.pixelSize: Style.secondarySize
        color: tile.enabled ? PopupStyle.foreground : PopupStyle.disabledText
        elide: Text.ElideRight
        TapHandler {
            enabled: tile.enabled
            onTapped: tile.clicked()
        }
    }
}
