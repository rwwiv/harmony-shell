pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "components"
import "components/PanelStyle.js" as Style
import "components/Squircle.js" as Squircle

Shape {
    id: root
    readonly property real inset: Style.trayFramePadding
    readonly property real radius: Style.trayPopoverRadius - inset
    readonly property string fillPath: Squircle.path(inset, inset, width - 2 * inset, height - 2 * inset, radius)
    readonly property string edgePath: Squircle.path(inset + 0.5, inset + 0.5, width - 2 * inset - 1, height - 2 * inset - 1, radius - 0.5)
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        objectName: "trayWellFill"
        strokeColor: "transparent"
        fillColor: PopupStyle.osdSolid
        PathSvg {
            path: root.fillPath
        }
    }
    ShapePath {
        objectName: "trayWellEdge"
        strokeColor: PopupStyle.osdEdge
        strokeWidth: 1
        fillColor: "transparent"
        PathSvg {
            path: root.edgePath
        }
    }
}
