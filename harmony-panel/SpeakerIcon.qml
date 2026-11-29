import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property real volume: 0
    property bool muted: false
    property color color: "#e0e0e0"
    // Two waves: the second arrives past 40%. Three: 35% / 70%.
    property bool thirdWaveEnabled: false
    readonly property int waves: muted || !Number.isFinite(volume) || volume <= 0 ? 0 : volume <= (thirdWaveEnabled ? 0.35 : 0.4) ? 1 : thirdWaveEnabled && volume > 0.7 ? 3 : 2
    implicitWidth: 22
    implicitHeight: 22
    Accessible.ignored: true

    Shape {
        anchors.centerIn: parent
        width: 22
        height: 22
        scale: Math.min(root.width, root.height) / 22
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            strokeWidth: 0
            fillColor: root.color
            PathSvg {
                // Leave real transparent clearance around the mute slash.
                path: root.muted ? "M 8.839,6.839 L 11.75,3.75 V 9.75 Z M 3.5,8 H 6 L 11.75,13.75 V 18.25 L 7.75,14 H 3.5 Z" : "M 3.5,8 H 7.75 L 11.75,3.75 V 18.25 L 7.75,14 H 3.5 Z"
            }
        }
        ShapePath {
            strokeColor: root.waves >= 1 ? root.color : "transparent"
            strokeWidth: 1.25
            capStyle: ShapePath.FlatCap
            fillColor: "transparent"
            PathSvg {
                // Wave heights 6 / 10 / 14 (previously 4 / 8 / 12).
                path: "M 14,8 V 14"
            }
        }
        ShapePath {
            strokeColor: root.waves >= 2 ? root.color : "transparent"
            strokeWidth: 1.25
            capStyle: ShapePath.FlatCap
            fillColor: "transparent"
            PathSvg {
                path: "M 17,6 V 16"
            }
        }
        ShapePath {
            strokeColor: root.waves >= 3 ? root.color : "transparent"
            strokeWidth: 1.25
            capStyle: ShapePath.FlatCap
            fillColor: "transparent"
            PathSvg {
                path: "M 20,4 V 18"
            }
        }
        ShapePath {
            strokeColor: root.muted ? root.color : "transparent"
            strokeWidth: 1.25
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            startX: 4.5
            startY: 4.5
            PathLine {
                x: 17.5
                y: 17.5
            }
        }
    }
}
