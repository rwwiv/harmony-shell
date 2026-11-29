pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import "components"
import "components/PanelStyle.js" as Style

// Network-local text viewport. Only the glyphs move, never the row or its focus ring.
Item {
    id: root
    required property string text
    required property var label
    property Item focusTarget: root
    property bool animationsEnabled: true
    property bool suppressed: false
    property bool selecting: false
    property bool tooltipEnabled: true
    readonly property string singleLineText: text.replace(/[\r\n\v\f\u0085\u2028\u2029]/g, " ")
    readonly property bool keyboardFocus: containsFocus(Window.window ? Window.window.activeFocusItem : null)
    property bool hovered: hover.hovered
    readonly property real overflow: Math.max(0, Math.ceil(Math.max(metrics.width, metrics.advanceWidth)) - width)
    readonly property bool scrolling: visible && enabled && animationsEnabled && overflow > 0 && !suppressed && !selecting && (hovered || keyboardFocus)
    // Reading speed, rather than a fixed duration that races through longer names.
    readonly property real pixelsPerSecond: 30
    property real offset: 0
    clip: true
    implicitHeight: label.implicitHeight

    function containsFocus(item) {
        if (!item || ("focusReason" in item && item.focusReason === Qt.MouseFocusReason))
            return false;
        while (item) {
            if (item === focusTarget)
                return true;
            item = item.parent;
        }
        return false;
    }
    function restart() {
        travel.stop();
        offset = 0;
        if (scrolling)
            travel.start();
    }
    onScrollingChanged: restart()
    onTextChanged: restart()
    onOverflowChanged: restart()
    TextMetrics {
        id: metrics
        font: root.label.font
        text: root.singleLineText
    }
    HoverHandler {
        id: hover
    }
    SequentialAnimation {
        id: travel
        loops: Animation.Infinite
        PauseAnimation {
            duration: Style.tooltipDelay
        }
        NumberAnimation {
            target: root
            property: "offset"
            from: 0
            to: root.overflow
            duration: Math.ceil(root.overflow / root.pixelsPerSecond * 1000)
            easing.type: Easing.Linear
        }
        PauseAnimation {
            duration: Style.tooltipDelay
        }
        PropertyAction {
            target: root
            property: "offset"
            value: 0
        }
    }
    PopupTooltip {
        target: root
        text: root.text
        textElided: root.overflow > 0
        hovered: root.hovered
        keyboardFocus: root.keyboardFocus
        suppressed: !root.tooltipEnabled || root.suppressed || root.selecting || root.overflow <= 0
        animationsEnabled: root.animationsEnabled
    }
}
