pragma ComponentBehavior: Bound
import QtQuick

// Indeterminate activity, shared by verification and startup.
Item {
    id: root
    required property var style
    property string variant: "pulse"
    readonly property bool pulsing: variant !== "line"
    readonly property real dotSize: variant === "pending" ? style.px(3)
        : variant === "inline" ? style.inlineDotSize : style.activityDotSize
    implicitWidth: variant === "line" ? style.activityLineWidth : dots.implicitWidth
    implicitHeight: variant === "line" ? style.activityLineHeight : dotSize
    baselineOffset: height
    Accessible.ignored: true

    Row {
        id: dots
        visible: root.variant !== "line"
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
                opacity: root.pulsing && root.style.motionEnabled ? phaseOpacity : index === 1 ? 1 : 0.45
                SequentialAnimation on phaseOpacity {
                    running: root.visible && root.pulsing && root.style.motionEnabled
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
    Rectangle {
        id: rail
        visible: root.variant === "line"
        anchors.fill: parent
        color: root.style.field
        radius: height / 2
        clip: true
        Rectangle {
            id: segment
            property real travel: -width
            width: root.style.activitySegmentWidth
            height: parent.height
            radius: height / 2
            color: root.style.secondary
            opacity: 0.8
            x: root.style.motionEnabled ? travel : (rail.width - width) / 2
            NumberAnimation on travel {
                running: root.visible && root.variant === "line" && root.style.motionEnabled
                from: -segment.width
                to: rail.width
                duration: root.style.activityLineDuration
                easing.type: Easing.Linear
                loops: Animation.Infinite
            }
        }
    }
}
