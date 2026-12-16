pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "../components/assets/symbols/HarmonyOutlines.js" as Outlines

Item {
    id: root
    objectName: "harmonySymbolIcon"
    property string symbol: "mochiy"
    property color color: "#e0e0e0"
    readonly property var outline: symbol === "dela" ? Outlines.dela : Outlines.mochiy
    readonly property real inkScale: Math.min(width / outline.width, height / outline.height)
    readonly property rect inkBounds: Qt.rect((width - outline.width * inkScale) / 2, (height - outline.height * inkScale) / 2, outline.width * inkScale, outline.height * inkScale)
    readonly property rect headerOpticalBounds: inkBounds
    readonly property bool curveRendererActive: shape.rendererType === Shape.CurveRenderer
    implicitWidth: 23
    implicitHeight: 18
    Accessible.ignored: true

    Shape {
        id: shape
        x: root.inkBounds.x
        y: root.inkBounds.y
        width: root.outline.width
        height: root.outline.height
        scale: root.inkScale
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            fillRule: ShapePath.WindingFill
            PathSvg {
                path: root.outline.path
            }
        }
    }
}
