import QtQuick
import QtQuick.Effects
import "components"
import "components/PanelStyle.js" as Style

// Application menus are opaque, elevated sheets, not panel cards.
Rectangle {
    id: root
    property real cornerScale: PopupStyle.cornerScale
    color: PopupStyle.translucent(Qt.lighter(PopupStyle.palette.surface.color, 1.12), 1)
    radius: 6 * cornerScale
    border.width: 1
    border.color: PopupStyle.translucent(PopupStyle.palette.edge.color, 0.22)

    RectangularShadow {
        anchors.fill: parent
        z: -1
        radius: root.radius
        blur: Style.popupShadowPadding
        offset.y: 2
        color: PopupStyle.translucent(PopupStyle.palette.shadow.color, 0.28)
    }
}
