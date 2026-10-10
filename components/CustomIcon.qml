import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property string kind: "microphone"
    property bool muted: false
    property color color: "#e0e0e0"
    implicitWidth: 16
    implicitHeight: 16
    Accessible.ignored: true

    Shape {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.kind === "microphone" ? 1 : 0
        width: 16
        height: 16
        scale: Math.min(root.width, root.height) / 16
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            strokeWidth: 0
            fillColor: root.kind === "microphone" ? root.color : "transparent"
            PathSvg {
                // Split the filled capsule around the slash instead of painting
                // a background-colored stripe over it.
                path: root.muted ? "M 5.5,2.5 A 2.5,2 0 0 1 10.5,2.5 V 8 A 2.5,2 0 0 1 10.258,8.858 L 5.5,4.1 Z M 5.5,6.5 V 8 A 2.5,2 0 0 0 8,10 A 2.5,2 0 0 0 8.874,9.874 Z" : "M 5.5,8 V 2.5 A 2.5,2 0 0 1 10.5,2.5 V 8 A 2.5,2 0 0 1 5.5,8 Z"
            }
        }
        ShapePath {
            strokeColor: root.color
            strokeWidth: root.kind === "microphone" ? 1.25 : 1.5
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            fillColor: "transparent"
            PathSvg {
                path: root.kind === "microphone" ? "M 4,8.5 A 4,3.5 0 0 0 12,8.5 M 8,12 V 14 M 6,14 H 10" : root.kind === "up" ? "M 3.5,10 L 8,5.5 L 12.5,10" : root.kind === "down" ? "M 3.5,6 L 8,10.5 L 12.5,6" : root.kind === "left" ? "M 10,3.5 L 5.5,8 L 10,12.5" : root.kind === "right" ? "M 6,3.5 L 10.5,8 L 6,12.5" : root.kind === "check" ? "M 3,8 L 6.5,11.5 L 13,5" : root.kind === "search" ? "M 1.7,7.3 A 5.6,5.6 0 1 1 12.9,7.3 A 5.6,5.6 0 1 1 1.7,7.3 Z M 14.3,14.3 L 11.262,11.262" : ""
            }
        }
        ShapePath {
            strokeColor: root.kind === "microphone" && root.muted ? root.color : "transparent"
            strokeWidth: 1.25
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            startX: 2
            startY: 2
            PathLine {
                x: 14
                y: 14
            }
        }
    }
}
