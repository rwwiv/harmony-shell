pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "assets/icons/HeavyArtwork.js" as Artwork

Item {
    id: root
    objectName: "heavyIcon"
    required property string kind
    property real level: 0
    property color color: "#e0e0e0"
    property color fillColor: color
    property color dimColor: "#55514d"
    readonly property bool battery: kind.startsWith("battery-")
    readonly property var contours: Artwork.contours(kind, level)
    implicitWidth: battery ? 26 : 22
    implicitHeight: battery ? 18 : 22
    Accessible.ignored: true

    Repeater {
        model: root.contours
        Shape {
            id: contour
            required property var modelData
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: contour.modelData.dim ? root.dimColor : contour.modelData.level ? root.fillColor : root.color
                fillRule: ShapePath.OddEvenFill
                PathSvg {
                    path: contour.modelData.d
                }
            }
        }
    }
}
