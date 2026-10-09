import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property color color: "#e0e0e0"
    implicitWidth: 26
    implicitHeight: 18
    Accessible.ignored: true

    Shape {
        anchors.centerIn: parent
        width: 26
        height: 18
        scale: Math.min(1, root.width / 26, root.height / 18)
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.5
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            fillColor: root.color
            PathSvg {
                // Compact body with rounded rear shoulders, not a stretched block.
                path: "M 17,2.5 V 15.5 H 12 C 10,15.5 9,13.5 9,11 V 7 C 9,4.5 10,2.5 12,2.5 Z"
            }
        }
        ShapePath {
            strokeColor: root.color
            strokeWidth: 2
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathSvg {
                path: "M 17,5.5 H 22 M 17,12.5 H 22 M 4,9 H 9"
            }
        }
    }
}
