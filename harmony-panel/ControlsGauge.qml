pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "components"
import "components/PanelStyle.js" as Style

// One system reading in Controls: a ring gauge with the value inside and the
// label below. Warning tones follow the battery: orange past 85%, red past 95%.
Column {
    id: root
    property string label: ""
    property string value: ""
    property real fraction: NaN
    property real diameter: 52
    property real stroke: 4
    readonly property real clamped: fraction >= 0 ? Math.min(1, fraction) : 0
    // Zenbones red and orange, in the light variant on light palettes.
    readonly property color meterColor: fraction > 0.95 ? (PopupStyle.light ? "#A8334C" : "#DE6E7C") : fraction > 0.85 ? (PopupStyle.light ? "#944927" : "#D68C67") : PopupStyle.foreground
    spacing: Style.spaceRelated
    Accessible.role: Accessible.Indicator
    Accessible.name: label + " " + value

    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.diameter
        height: root.diameter
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: PopupStyle.controlTrackColor(false, false, false)
                strokeWidth: root.stroke
                fillColor: "transparent"
                PathAngleArc {
                    centerX: root.diameter / 2
                    centerY: root.diameter / 2
                    radiusX: (root.diameter - root.stroke) / 2
                    radiusY: radiusX
                    startAngle: 0
                    sweepAngle: 360
                }
            }
            ShapePath {
                strokeColor: root.meterColor
                strokeWidth: root.clamped > 0 ? root.stroke : 0
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: root.diameter / 2
                    centerY: root.diameter / 2
                    radiusX: (root.diameter - root.stroke) / 2
                    radiusY: radiusX
                    startAngle: -90
                    sweepAngle: 360 * root.clamped
                }
            }
        }
        Text {
            anchors.centerIn: parent
            text: root.value
            font.pixelSize: Style.secondarySize
            font.features: {"tnum": 1}
            color: PopupStyle.foreground
        }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.label
        font.pixelSize: Style.secondarySize
        color: PopupStyle.secondary
    }
}
