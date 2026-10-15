import QtQuick
import "components"
import "components/PanelStyle.js" as Style

PopupCommand {
    id: root
    property string actionId: ""
    property bool blocked: false
    property bool refusesPresses: false
    readonly property string glyphKind: actionId === "session.suspend" ? "sleep" : actionId === "session.shutdown" ? "power" : actionId.slice(8)
    paintRadius: Style.popupPrimaryRadius
    activeFocusOnTab: true
    horizontalAlignment: actionId ? Text.AlignLeft : Text.AlignHCenter
    leftPadding: Style.innerInset + (actionId ? 24 : 0)
    label.color: blocked ? PopupStyle.disabledText : textColor
    Accessible.name: text
    onKeyboardActivated: root.focusReason = Qt.TabFocusReason
    background: Rectangle {
        radius: root.paintRadius * root.cornerScale
        border.width: 0
        border.color: Qt.tint(color, Style.buttonEdge)
        color: root.blocked || !root.enabled ? PopupStyle.buttonColor(false, false, false, false, 1) : root.pending ? PopupStyle.buttonColor(true, false, false, false, 1) : root.visualFocus ? PopupStyle.buttonColor(true, root.down, true, root.hovered, 1) : root.pointerMotion.mix(PopupStyle.buttonColor(true, false, false, false, 1), PopupStyle.buttonColor(true, false, false, true, 1), PopupStyle.buttonColor(true, true, false, false, 1))
        PopupFocusRing {
            active: root.enabled && root.visualFocus
            targetRadius: root.paintRadius * root.cornerScale
        }
    }
    CustomIcon {
        objectName: root.glyphKind === "power" ? "sessionPowerGlyph" : "sessionActionGlyph"
        parent: root.contentItem
        visible: !!root.actionId
        x: -24
        y: (parent.height - height) / 2
        width: 16
        height: 16
        kind: root.glyphKind
        strokeWidth: 1.25
        color: root.label.color
    }
    MouseArea {
        anchors.fill: parent
        enabled: root.refusesPresses || pressed
        acceptedButtons: Qt.AllButtons
    }
}
