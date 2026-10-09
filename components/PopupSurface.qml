import QtQuick
import QtQuick.Effects
import "PanelStyle.js" as Style

// Paint-only surface. Hosts reserve clearance; input masks use this rectangle.
Rectangle {
    id: root
    color: PopupStyle.popupSurface
    radius: Style.popupOuterRadius * PopupStyle.cornerScale
    border.width: 1
    border.color: PopupStyle.popupEdge

    RectangularShadow {
        objectName: "popupShadow"
        anchors.fill: parent
        z: -1
        radius: root.radius
        blur: Style.popupShadowPadding
        spread: 0
        offset.x: 0
        offset.y: 0
        color: PopupStyle.popupShadow
    }
}
