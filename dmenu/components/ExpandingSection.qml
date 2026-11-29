import QtQuick
import QtQuick.Window
import QtQuick.Templates as Controls
import "PanelStyle.js" as Style

// Keep controls alive through collapse and feedback. Only this interior clips/fades.
FocusScope {
    id: root

    default property alias content: contents.data
    property bool expanded: false
    property bool animationsEnabled: true
    property Item focusTarget: null
    property real spacing: 0
    readonly property real contentHeight: contents.implicitHeight
    readonly property bool animating: heightAnimation.running || opacityAnimation.running
    property bool ready: false
    property int restoreReason: Qt.OtherFocusReason
    readonly property var focusedItem: root.Window.window ? root.Window.window.activeFocusItem : null
    function rememberFocusReason() {
        if (!expanded || !activeFocus)
            return;
        let focused = focusedItem;
        while (focused && !(focused instanceof Controls.Control))
            focused = focused.parent;
        const control = focused as Controls.Control;
        if (control)
            restoreReason = control.focusReason;
    }
    onFocusedItemChanged: rememberFocusReason()
    onActiveFocusChanged: rememberFocusReason()
    Connections {
        target: root.focusedItem
        ignoreUnknownSignals: true
        function onFocusReasonChanged() {
            root.rememberFocusReason();
        }
    }

    implicitHeight: expanded ? contentHeight : 0
    visible: expanded || implicitHeight > 0
    clip: true
    onAnimationsEnabledChanged: {
        if (!animationsEnabled) {
            heightAnimation.complete();
            opacityAnimation.complete();
        }
    }
    onExpandedChanged: {
        if (!expanded && activeFocus && focusTarget) {
            const keyboard = restoreReason === Qt.TabFocusReason || restoreReason === Qt.BacktabFocusReason || restoreReason === Qt.ShortcutFocusReason;
            focusTarget.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
        }
    }
    Component.onCompleted: ready = true

    Column {
        id: contents

        width: root.width
        spacing: root.spacing
        enabled: root.expanded
        opacity: root.expanded ? 1 : 0

        Behavior on opacity {
            enabled: root.ready && root.animationsEnabled
            onEnabledChanged: if (!enabled) {
                opacityAnimation.complete();
                contents.opacity = Qt.binding(() => root.expanded ? 1 : 0);
            }

            NumberAnimation {
                id: opacityAnimation

                duration: Style.disclosureMotionDuration
                easing.type: Easing.InOutCubic
            }
        }
    }

    Behavior on implicitHeight {
        enabled: root.ready && root.animationsEnabled
        onEnabledChanged: if (!enabled) {
            heightAnimation.complete();
            root.implicitHeight = Qt.binding(() => root.expanded ? root.contentHeight : 0);
        }

        NumberAnimation {
            id: heightAnimation

            duration: Style.disclosureMotionDuration
            easing.type: Easing.InOutCubic
        }
    }
}
