import QtQuick
import "components"
import "components/PanelStyle.js" as Style

PopupCommand {
    id: root
    property string actionId: ""
    property bool blocked: false
    property bool refusesPresses: false
    // Rest actions are tiles: the glyph above a centred label.
    property bool tile: false
    // Destructive fill for the most consequential action.
    property bool destructive: false
    readonly property string glyphKind: actionId === "session.suspend" ? "sleep" : actionId === "session.shutdown" ? "shutdown" : actionId.slice(8)
    readonly property bool destructivePaint: destructive && !blocked && enabled
    paintRadius: Style.popupButtonRadius
    activeFocusOnTab: true
    horizontalAlignment: actionId && !tile ? Text.AlignLeft : Text.AlignHCenter
    leftPadding: tile ? Style.sessionTileInset / 2 : Style.innerInset + (actionId ? 24 : 0)
    rightPadding: tile ? Style.sessionTileInset / 2 : Style.innerInset
    topPadding: tile ? Style.sessionTileInset + Style.sessionTileGlyph + Style.sessionTileGlyphGap : Style.popupButtonVerticalInset
    bottomPadding: tile ? Style.sessionTileInset : Style.popupButtonVerticalInset
    // Tiles keep one width; long labels wrap and the row grows taller.
    implicitWidth: tile ? Style.sessionTileWidth : 100
    minimumTargetHeight: tile ? Style.sessionTileHeight : Style.popupButtonHeight
    label.color: blocked ? adwaita?.disabled ?? PopupStyle.disabledText : destructivePaint ? (adwaita ? "#ffffff" : PopupStyle.palette.surface.color) : textColor
    Accessible.name: text
    onKeyboardActivated: root.focusReason = Qt.TabFocusReason
    background: Rectangle {
        readonly property color destructiveFill: root.pointerMotion.mix(PopupStyle.error, PopupStyle.emphasize(PopupStyle.error, 1.08), PopupStyle.emphasize(PopupStyle.error, 1.16))
        radius: root.adwaita ? (root.actionId ? root.adwaita.controlRadius : 12) : root.paintRadius * root.cornerScale
        border.width: root.adwaita ? 0 : 1
        border.color: Qt.tint(color, PopupStyle.buttonEdge)
        color: root.adwaita ? (root.blocked && root.quiet ? "transparent" : root.destructivePaint
                ? root.pointerMotion.mix(root.adwaita.destructive, Qt.tint(root.adwaita.destructive, "#1affffff"), Qt.tint(root.adwaita.destructive, "#33000006"))
                : root.adwaitaButtonFill)
            : root.blocked || !root.enabled ? PopupStyle.buttonColor(false, false, false, false, 1) : root.destructivePaint ? (root.visualFocus ? PopupStyle.emphasize(PopupStyle.error, 1.08) : destructiveFill) : root.pending ? PopupStyle.buttonColor(true, false, false, false, 1) : root.visualFocus ? PopupStyle.buttonColor(true, root.down, true, root.hovered, 1) : root.pointerMotion.mix(PopupStyle.buttonColor(true, false, false, false, 1), PopupStyle.buttonColor(true, false, false, true, 1), PopupStyle.buttonColor(true, true, false, false, 1))
        PopupFocusRing {
            active: root.enabled && root.visualFocus
            targetRadius: parent.radius
            inset: root.ringInset
            ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
        }
    }
    CustomIcon {
        objectName: root.glyphKind === "shutdown" ? "sessionPowerGlyph" : "sessionActionGlyph"
        parent: root.tile ? root : root.contentItem
        visible: !!root.actionId
        x: root.tile ? (root.width - width) / 2 : -24
        y: root.tile ? Style.sessionTileInset : (parent.height - height) / 2
        width: root.tile ? Style.sessionTileGlyph : 16
        height: width
        kind: root.glyphKind
        // CustomIcon scales the stroke with the glyph, keeping its proportions.
        strokeWidth: 1.25
        color: root.label.color
    }
    MouseArea {
        anchors.fill: parent
        enabled: root.refusesPresses || pressed
        acceptedButtons: Qt.AllButtons
    }
}
