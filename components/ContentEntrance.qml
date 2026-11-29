import QtQuick
import "PanelStyle.js" as Style

// Incoming content only. Callers replace/hide old content synchronously and
// retain ownership of focus, geometry, secrets and actions.
Item {
    id: root
    property bool animationsEnabled: true
    property bool active: true
    property var revision: null
    property string direction: "replace"
    property string runningDirection: "replace"
    property int duration: runningDirection === "replace" ? Style.contentMotionDuration : Style.popupMotionDuration
    property int easingType: Easing.OutCubic
    readonly property real offsetX: runningDirection === "replace" ? 0 : (1 - amount) * Style.popupMotionOffset * (runningDirection === "deeper" ? 1 : -1) * (LayoutMirroring.enabled ? -1 : 1)
    property real amount: 1
    property bool ready: false
    readonly property bool running: fade.running

    function settle() {
        fade.stop();
        amount = 1;
    }
    function restart() {
        fade.stop();
        runningDirection = direction;
        if (!ready || !active || !animationsEnabled) {
            amount = 1;
            return;
        }
        amount = 0;
        fade.start();
    }
    onRevisionChanged: restart()
    onActiveChanged: if (!active)
        settle()
    onAnimationsEnabledChanged: if (!animationsEnabled)
        settle()
    Component.onCompleted: ready = true
    NumberAnimation {
        id: fade
        target: root
        property: "amount"
        to: 1
        duration: root.duration
        easing.type: root.easingType
    }
}
