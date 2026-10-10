import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

PopupDetailCommand {
    id: root

    property string kind: "ellipsis"
    property string glyph: kind === "previous" ? "‹" : kind === "next" ? "›" : "⋮"
    property string name: ""
    property string description: ""
    property bool tooltipSuppressed: false
    property Item tooltipHost: null
    readonly property real inkInsetEnd: kind === "ellipsis" ? Style.popupEllipsisInkInset : Style.popupChevronInkInset
    readonly property real inkInsetStart: inkInsetEnd
    readonly property alias tooltip: tooltip
    readonly property Item glyphItem: label

    flat: true
    tier: "quiet"
    circularHover: true
    minimumTargetHeight: Style.popupTrailingActionWidth
    implicitWidth: Style.popupTrailingActionWidth
    implicitHeight: Style.popupTrailingActionWidth
    topPadding: 0
    bottomPadding: 0
    leftPadding: 0
    rightPadding: 0
    font.pixelSize: Style.quietSize
    text: glyph
    Accessible.name: name
    Accessible.description: description
    PopupTooltip {
        id: tooltip

        target: root
        host: root.tooltipHost ?? root.Controls.Overlay.overlay
        text: root.name
        // The Button's text is artwork, not an already-readable control name.
        textElided: true
        suppressed: root.tooltipSuppressed
        animationsEnabled: root.animationsEnabled
    }
}
