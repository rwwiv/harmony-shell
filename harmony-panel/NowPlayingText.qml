pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style

// Player-local reading viewport, with the network names' 750ms / 30px/s cadence.
Controls.Control {
    id: root
    property string text: ""
    property alias color: label.color
    readonly property alias label: label
    readonly property real capitalHeight: fontMetrics.capitalHeight
    property Item popupHost: Controls.Overlay.overlay
    property bool animationsEnabled: true
    property bool suppressed: false
    readonly property string singleLineText: text.replace(/[\r\n\v\f\u0085\u2028\u2029]/g, " ")
    readonly property real overflow: Math.max(0, Math.ceil(Math.max(metrics.width, metrics.advanceWidth)) - availableWidth)
    readonly property bool scrolling: visible && enabled && animationsEnabled && !suppressed && overflow > 0 && (hovered || visualFocus)
    property real offset: 0
    padding: 0
    hoverEnabled: true
    focusPolicy: overflow > 0 ? Qt.TabFocus : Qt.NoFocus
    implicitHeight: line.implicitHeight
    baselineOffset: line.baselineOffset
    implicitWidth: Math.ceil(Math.max(metrics.width, metrics.advanceWidth))
    Accessible.role: Accessible.StaticText
    Accessible.name: text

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
        font: root.font
        text: root.singleLineText
    }
    FontMetrics {
        id: fontMetrics
        font: root.font
    }
    Text {
        id: line
        visible: false
        text: "M"
        font: root.font
    }
    contentItem: Item {
        clip: true
        Text {
            id: label
            x: -root.offset
            y: root.baselineOffset - baselineOffset
            width: root.availableWidth + (root.scrolling ? root.overflow : 0)
            text: root.singleLineText
            textFormat: Text.PlainText
            wrapMode: Text.NoWrap
            elide: root.scrolling ? Text.ElideNone : Text.ElideRight
            font: root.font
            color: PopupStyle.foreground
            Accessible.ignored: true
        }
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
            duration: Math.ceil(root.overflow / 30 * 1000)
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
        host: root.popupHost
        text: root.text
        textElided: root.overflow > 0
        hovered: root.hovered
        keyboardFocus: root.visualFocus
        suppressed: root.suppressed || root.overflow <= 0
        animationsEnabled: root.animationsEnabled
    }
}
