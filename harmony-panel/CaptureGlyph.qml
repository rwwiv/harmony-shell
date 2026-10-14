import QtQuick
import QtQuick.Shapes
import "CaptureGlyphs.js" as Glyphs

Shape {
    id: root
    property string kind: "corners"
    property real size: 16
    property color color: "#e0e0e0"
    readonly property var paths: Glyphs.paths[kind] || []
    readonly property real geometryScale: size / 22
    width: 22
    height: 22
    implicitWidth: size
    implicitHeight: size
    scale: geometryScale
    transformOrigin: Item.TopLeft
    preferredRendererType: Shape.CurveRenderer
    Accessible.ignored: true
    ShapePath {
        objectName: "captureGlyphPath"
        strokeColor: root.color
        strokeWidth: root.geometryScale > 0 ? 1.5 / root.geometryScale : 0
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin
        fillColor: "transparent"
        PathSvg {
            path: root.paths.join(" ")
        }
    }
}
