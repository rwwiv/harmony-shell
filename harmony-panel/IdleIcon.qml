pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property color color: "#e0e0e0"

    implicitWidth: 18
    implicitHeight: 18

    Shape {
        anchors.centerIn: parent
        width: 18
        height: 18
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.5
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            fillColor: "transparent"

            PathSvg {
                // The cup names the mode; the switch carries its state.
                path: "M1 3.5 H13 V11 Q13 15 9 15 H5 Q1 15 1 11 Z M13 5 H14 A3 3 0 0 1 14 11 H13"
            }
        }
    }
}
