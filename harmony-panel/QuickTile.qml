pragma ComponentBehavior: Bound
import QtQuick
import "components"
import "components/PanelStyle.js" as Style

// A Controls toggle tile: name, glyph and tooltip, two to a row.
ControlsTile {
    id: tile
    // The Controls menu supplies sizing, popup host and motion.
    required property var menu
    property real rowWidth: 0
    property real rowSpacing: 0
    property int glyph: 0
    property string tip: ""
    verticalPadding: 16
    implicitHeight: Math.max(tile.menu.controlButtonHeight, contentItem.implicitHeight + topPadding + bottomPadding)
    width: (tile.rowWidth - tile.rowSpacing) / 2
    cornerRadius: Style.popupButtonRadius * tile.menu.cornerScale
    accentEnabled: true
    textSize: Style.primarySize
    iconSize: 20
    iconSpacing: Style.spaceRelated + Style.spaceAttached
    horizontalPadding: tile.menu.controlButtonHorizontalPadding
    animationsEnabled: tile.menu.animationsEnabled
    Accessible.description: tip
    PopupTooltip {
        target: tile.contentItem
        anchorItem: tile
        host: tile.menu.popupHost
        hovered: tile.hovered
        pressed: tile.down
        keyboardFocus: tile.visualFocus
        text: tile.tip
        suppressed: !tile.tip
        animationsEnabled: tile.menu.animationsEnabled
    }
    iconComponent: Text {
        text: String.fromCodePoint(tile.glyph)
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 20
        color: tile.foregroundColor
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
}
