pragma ComponentBehavior: Bound
import QtQuick

// Indeterminate activity, shared by verification and startup.
Item {
    id: root
    required property var style
    property string variant: "pulse"
    readonly property real dotSize: variant === "pending" ? style.px(3)
        : variant === "inline" ? style.inlineDotSize : style.activityDotSize
    implicitWidth: dots.implicitWidth
    implicitHeight: dotSize
    baselineOffset: height
    Accessible.ignored: true

    Row {
        id: dots
        spacing: root.variant === "pending" ? root.style.px(4)
            : root.variant === "inline" ? root.style.inlineDotGap : root.style.activityDotGap
        Repeater {
            model: 3
            Rectangle {
                id: dot
                required property int index
                property real phaseOpacity: 0.35
                width: root.dotSize
                height: root.dotSize
                radius: width / 2
                color: root.style.secondary
                opacity: root.style.motionEnabled ? phaseOpacity : index === 1 ? 1 : 0.45
                SequentialAnimation on phaseOpacity {
                    running: root.visible && root.style.motionEnabled
                    loops: Animation.Infinite
                    PauseAnimation {
                        duration: dot.index * root.style.activityStagger
                    }
                    NumberAnimation {
                        to: 1
                        duration: root.style.activityFadeDuration
                        easing.type: Easing.Linear
                    }
                    NumberAnimation {
                        to: 0.35
                        duration: root.style.activityFadeDuration
                        easing.type: Easing.Linear
                    }
                    PauseAnimation {
                        duration: (2 - dot.index) * root.style.activityStagger + 2 * root.style.activityStagger
                    }
                }
            }
        }
    }
}
