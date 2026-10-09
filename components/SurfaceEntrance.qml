import QtQuick
import "PanelStyle.js" as Style

// Independent action surfaces release their native host immediately on close.
// Fade paint only, after mapping; this object never owns input or native lifetime.
Item {
    id: root
    property var targetWindow: null
    property bool opened: false
    property bool mappingEnabled: true
    property bool animationsEnabled: true
    property real amount: 0
    property bool pending: false

    function reset() {
        fade.stop();
        pending = opened && mappingEnabled && animationsEnabled;
        amount = opened && !pending ? 1 : 0;
    }
    function frameSubmitted() {
        if (pending && opened && mappingEnabled) {
            pending = false;
            fade.start();
        }
    }
    onOpenedChanged: reset()
    onMappingEnabledChanged: reset()
    onAnimationsEnabledChanged: {
        if (!animationsEnabled) {
            pending = false;
            fade.stop();
            amount = opened ? 1 : 0;
        }
    }
    Connections {
        target: root.targetWindow
        function onFrameSwapped() {
            root.frameSubmitted();
        }
    }
    NumberAnimation {
        id: fade
        target: root
        property: "amount"
        to: 1
        duration: Style.popupMotionDuration
        easing.type: Easing.OutCubic
    }
}
