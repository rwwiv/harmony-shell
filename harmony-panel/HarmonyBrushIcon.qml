import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property color color: "#e0e0e0"
    implicitWidth: 72
    implicitHeight: 72
    Accessible.ignored: true

    // Hand-traced fastfetch brush study, in its original 72px coordinate system.
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            fillRule: ShapePath.OddEvenFill
            PathSvg {
                path: "M 22,8 C 25,8 28,10 29,13 C 28,16 25,18 22,20 C 18,24 12,27 7,29 C 12,24 17,19 19,14 C 20,11 20,9 22,8 Z"
            }
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            PathSvg {
                path: "M 20,19 C 23,19 27,21 28,23 C 27,31 27,42 27,51 L 27,64 C 23,64 20,63 19,61 C 21,49 20,34 20,19 Z"
            }
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            PathSvg {
                path: "M 4,34 C 13,33 20,29 27,28 C 31,27 34,26 37,28 C 36,31 32,32 28,33 C 20,35 12,39 8,39 C 6,38 4,37 4,34 Z"
            }
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            PathSvg {
                path: "M 21,33 C 24,32 27,34 27,37 C 22,44 18,48 14,51 C 10,54 7,55 4,56 C 11,50 16,42 21,33 Z"
            }
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            PathSvg {
                path: "M 27,34 C 31,35 35,36 37,39 C 38,40 38,42 37,43 C 33,43 30,40 27,38 Z"
            }
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            fillRule: ShapePath.OddEvenFill
            PathSvg {
                path: "M 39,28 C 43,29 52,27 61,26 C 65,25 67,26 68,29 C 65,31 64,33 63,36 C 61,40 60,44 59,48 C 54,48 48,49 44,51 C 41,50 39,48 39,47 C 41,41 39,34 39,28 Z M 46,33 C 46,37 47,41 47,44 C 50,44 53,43 55,43 C 57,39 58,35 59,32 C 55,32 50,33 46,33 Z"
            }
        }
    }
}
