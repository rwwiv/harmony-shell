pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "components"
import "components/PanelStyle.js" as Style
import "components/Squircle.js" as Squircle

Item {
    id: root
    property bool hovered: false
    property bool pressed: false
    property bool menuOpen: false
    property bool visualFocus: false
    property bool missingArt: false
    property bool animationsEnabled: true
    readonly property real inset: Style.trayTileMargin
    readonly property real size: Style.trayTileSize
    readonly property real radius: size / 2 - inset
    readonly property string fillPath: Squircle.path(inset, inset, size, size, radius)
    readonly property string edgePath: Squircle.path(inset + 0.5, inset + 0.5, size - 1, size - 1, radius - 0.5)
    readonly property color fillColor: motion.mix("transparent", "transparent", PopupStyle.osdCmdFill)
    readonly property color strokeColor: motion.mix(missingArt ? PopupStyle.osdEdge : "transparent", PopupStyle.osdCmdFillHi, PopupStyle.osdCmdFillHi)
    implicitWidth: Style.trayCellPitch
    implicitHeight: Style.trayCellPitch

    // Shared color policy: ease interaction amounts, never external palette edits.
    PointerMotion {
        id: motion
        animationsEnabled: root.animationsEnabled
        hovered: root.hovered || root.menuOpen
        pressed: root.pressed
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            objectName: "trayStationFill"
            strokeColor: "transparent"
            fillColor: root.fillColor
            PathSvg {
                path: root.fillPath
            }
        }
        ShapePath {
            objectName: "trayStationEdge"
            strokeColor: root.strokeColor
            strokeWidth: 1
            fillColor: "transparent"
            PathSvg {
                path: root.edgePath
            }
        }
    }
    Shape {
        objectName: "trayStationRing"
        anchors.fill: parent
        visible: root.visualFocus
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            objectName: "trayStationRingPath"
            strokeColor: PopupStyle.focusRingColor
            strokeWidth: Style.focusRingWidth
            fillColor: "transparent"
            PathSvg {
                path: root.fillPath
            }
        }
    }
}
