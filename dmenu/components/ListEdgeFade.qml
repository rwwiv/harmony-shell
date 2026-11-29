import QtQuick
import QtQuick.Effects

MultiEffect {
    id: root
    property bool fadeTop: false
    property bool fadeBottom: false
    property real fadeSize: 20
    // Keep an opaque center even when the viewport is shorter than both fades.
    readonly property real fadeFraction: Math.min(Math.max(0, (height - 2) / 2), Math.max(0, fadeSize)) / Math.max(1, height)

    autoPaddingEnabled: false
    maskEnabled: true
    // Map the full gradient alpha range to a smooth transparent-to-opaque ramp.
    maskThresholdMin: 0.5
    maskSpreadAtMin: 1.0
    maskSource: Rectangle {
        // Inline effect sources need a visual parent to attach their layer to the window.
        parent: root
        width: root.width
        height: root.height
        visible: false
        layer.enabled: true
        gradient: Gradient {
            GradientStop {
                position: 0
                color: root.fadeTop ? "transparent" : "white"
            }
            GradientStop {
                position: root.fadeFraction
                color: "white"
            }
            GradientStop {
                position: 1 - root.fadeFraction
                color: "white"
            }
            GradientStop {
                position: 1
                color: root.fadeBottom ? "transparent" : "white"
            }
        }
    }
}
