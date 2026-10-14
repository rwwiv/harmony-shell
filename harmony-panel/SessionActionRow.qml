import QtQuick
import QtQuick.Shapes
import "components"
import "components/PanelStyle.js" as Style

PopupActionRow {
    id: root
    property string actionId: ""
    property bool stackedIcon: false
    implicitHeight: Math.max(actionId ? (stackedIcon ? Style.sessionPrimaryCommandHeight : Style.sessionCommandHeight) : 36, label.implicitHeight + topPadding + bottomPadding + (actionId && stackedIcon ? 28 : 0))
    fillOpacity: 1
    borderWidth: 0
    cornerRadius: Style.popupPrimaryRadius * PopupStyle.cornerScale
    background: Rectangle {
        radius: root.cornerRadius
        border.width: 0
        border.color: Qt.tint(color, Style.buttonEdge)
        color: !root.enabled || root.keyboardFocus ? PopupStyle.buttonColor(root.enabled, root.down, root.keyboardFocus, root.hovered, 1) : root.pointerMotion.mix(PopupStyle.buttonColor(true, false, false, false, 1), PopupStyle.buttonColor(true, false, false, true, 1), PopupStyle.buttonColor(true, true, false, false, 1))
    }
    label.horizontalAlignment: Text.AlignHCenter
    label.anchors.verticalCenterOffset: actionId && stackedIcon ? 12 : 0
    label.x: actionId && !stackedIcon ? 24 : 0
    label.width: contentItem.width - (actionId && !stackedIcon ? 24 : 0)

    Shape {
        id: actionGlyph
        parent: root.contentItem
        visible: !!root.actionId && ["session.lock", "session.suspend", "session.logout", "session.restart"].includes(root.actionId)
        width: 16
        height: 16
        x: root.stackedIcon ? (parent.width - width) / 2 : (parent.width - Math.min(root.label.implicitWidth, root.label.width) - 24) / 2
        y: (parent.height - height) / 2 - (root.stackedIcon ? 10 : 0)
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.textColor
            strokeWidth: 1.25
            fillColor: root.actionId === "session.suspend" ? root.textColor : "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: root.actionId === "session.lock" ? "M5 7 V4 A3 3 0 0 1 11 4 V7 M4 7 H12 V15 H4 Z" : root.actionId === "session.suspend" ? "M12 13 A6 6 0 0 1 5 2 A6 6 0 1 0 12 13 Z" : root.actionId === "session.logout" ? "M7 2 H2 V14 H7 M5 8 H14 M11 5 L14 8 L11 11" : root.actionId === "session.restart" ? "M2 7 A6 6 0 0 1 13 4 M2 2 V7 H7 M14 9 A6 6 0 0 1 3 12 M14 14 V9 H9" : ""
            }
        }
    }
    CustomIcon {
        objectName: "sessionPowerGlyph"
        parent: root.contentItem
        visible: !!root.actionId && !actionGlyph.visible
        x: actionGlyph.x
        y: actionGlyph.y
        kind: "power"
        strokeWidth: 1.25
        color: root.textColor
    }
}
