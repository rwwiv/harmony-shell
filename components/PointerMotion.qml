import QtQuick
import "PanelStyle.js" as Style
import "ColorMix.js" as Colors

// Animate interaction amounts, not palette colors: live palette edits stay live.
Item {
    id: root
    property bool animationsEnabled: true
    property bool interactive: true
    property bool visualFocus: false
    property bool hovered: false
    property bool pressed: false
    property bool ready: false
    readonly property bool runningEnabled: ready && animationsEnabled && interactive && !visualFocus
    property real hoverAmount: hovered ? 1 : 0
    property real pressAmount: pressed ? 1 : 0
    Component.onCompleted: ready = true

    function mix(normal, hover, down) {
        return Colors.mix(Colors.mix(normal, hover, hoverAmount), down, pressAmount);
    }
    Behavior on hoverAmount {
        enabled: root.runningEnabled
        onEnabledChanged: if (!enabled) {
            hoverFade.complete();
            root.hoverAmount = Qt.binding(() => root.hovered ? 1 : 0);
        }
        NumberAnimation {
            id: hoverFade
            duration: Style.hoverMotionDuration
            easing.type: Easing.OutCubic
        }
    }
    Behavior on pressAmount {
        enabled: root.runningEnabled
        onEnabledChanged: if (!enabled) {
            pressFade.complete();
            root.pressAmount = Qt.binding(() => root.pressed ? 1 : 0);
        }
        NumberAnimation {
            id: pressFade
            duration: root.pressed ? Style.pressMotionDuration : Style.hoverMotionDuration
            easing.type: Easing.OutCubic
        }
    }
}
