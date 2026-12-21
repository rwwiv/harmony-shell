pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root
    required property var style
    property string text: ""
    property bool error: false
    property bool inlineActivity: false
    property bool singleLine: false
    readonly property bool trailingEllipsis: text.endsWith("…")
    readonly property bool useInlineDots: inlineActivity && trailingEllipsis
    readonly property real inlineDotInset: style.inlineDotGap * 1.5
    readonly property real inlineSuffixWidth: inlineDotInset + inlineDots.implicitWidth
    readonly property real inkTop: statusText.y + statusText.baselineOffset + inkMetrics.tightBoundingRect.y
    implicitWidth: style.scaledFieldWidth
    implicitHeight: statusText.implicitHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    Text {
        id: statusText
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: root.useInlineDots ? -root.inlineSuffixWidth * (0.5 - root.style.statusEllipsisOffsetRatio) : root.trailingEllipsis ? ellipsisMetrics.advanceWidth * root.style.statusEllipsisOffsetRatio : 0
        width: root.singleLine ? implicitWidth : Math.min(implicitWidth, parent.width - (root.useInlineDots ? root.inlineSuffixWidth : 0))
        text: root.useInlineDots ? root.text.slice(0, -1) : root.text
        textFormat: Text.PlainText
        font.pixelSize: root.style.statusSize
        color: root.error ? root.style.error : root.style.secondary
        horizontalAlignment: Text.AlignHCenter
        wrapMode: root.singleLine ? Text.NoWrap : Text.Wrap
        Accessible.ignored: true
    }
    StartupIndicator {
        id: inlineDots
        style: root.style
        variant: "inline"
        anchors.left: statusText.right
        anchors.leftMargin: root.inlineDotInset
        anchors.baseline: statusText.baseline
        visible: root.useInlineDots
    }
    TextMetrics {
        id: inkMetrics
        font: statusText.font
        text: statusText.text
    }
    TextMetrics {
        id: ellipsisMetrics
        font: statusText.font
        text: "…"
    }
}
