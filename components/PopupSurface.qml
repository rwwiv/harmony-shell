pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "PanelStyle.js" as Style
import "Squircle.js" as Squircle

// Paint-only surface. Hosts reserve clearance; input masks use this rectangle.
Rectangle {
    id: root
    property string variant: "popup"
    color: variant === "osd" ? "transparent" : PopupStyle.popupSurface
    radius: variant === "osd" ? 0 : Style.popupOuterRadius * PopupStyle.cornerScale
    border.width: variant === "osd" ? 0 : 1
    border.color: PopupStyle.popupEdge

    Loader {
        objectName: "surfaceShadowLoader"
        active: root.variant !== "osd"
        anchors.fill: parent
        z: -1
        sourceComponent: RectangularShadow {
            objectName: "popupShadow"
            radius: root.radius
            blur: Style.popupShadowPadding
            spread: 0
            offset.x: 0
            offset.y: 0
            color: PopupStyle.popupShadow
        }
    }
    Loader {
        active: root.variant === "osd"
        anchors.fill: parent
        z: -1
        sourceComponent: Shape {
            objectName: "osdFrameShape"
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                objectName: "osdFramePath"
                fillColor: PopupStyle.osdSurface
                strokeColor: PopupStyle.osdEdge
                strokeWidth: 1
                PathSvg {
                    path: Squircle.path(0.5, 0.5, root.width - 1, root.height - 1, Style.trayPopoverRadius - 0.5)
                }
            }
        }
    }
}
