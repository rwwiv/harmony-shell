import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property color color: "#e0e0e0"
    readonly property rect layoutBounds: Qt.rect(0, 0, 18, 18)
    readonly property rect headerOpticalBounds: Qt.rect(1.25, 0.75, 15.5, 16.5)
    implicitWidth: 18
    implicitHeight: 18
    Accessible.ignored: true
    Shape {
        objectName: "sessionArtwork"
        anchors.centerIn: parent
        width: 18
        height: 18
        preferredRendererType: Shape.CurveRenderer
        scale: Math.min(root.width, root.height) / 18
        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.5
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            startX: 9
            startY: 1.5
            PathLine {
                x: 9
                y: 8
            }
        }
        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.5
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            startX: 4.5
            startY: 4
            PathArc {
                x: 13.5
                y: 4
                radiusX: 7
                radiusY: 7
                useLargeArc: true
                direction: PathArc.Counterclockwise
            }
        }
    }
}
