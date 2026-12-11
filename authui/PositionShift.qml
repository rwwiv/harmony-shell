pragma ComponentBehavior: Bound
import QtQuick

// Animate paint independently of the settled layout used for centering.
Translate {
    id: root
    required property var style
    property real targetY: 0
    property bool animate: false
    property real shownY: targetY
    y: shownY - targetY

    function settle() {
        motion.complete();
        shownY = Qt.binding(() => root.targetY);
    }

    Behavior on shownY {
        enabled: root.animate && root.style.motionEnabled
        onEnabledChanged: if (!enabled)
            root.settle()
        NumberAnimation {
            id: motion
            duration: root.style.shiftDuration
            easing.type: Easing.OutCubic
        }
    }
}
