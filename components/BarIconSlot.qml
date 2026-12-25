import QtQuick
import "PanelStyle.js" as Style

Item {
    id: root
    property Component contentComponent
    property bool shadowEnabled: false
    // Opt-in; other consumers retain optical edge-gap layout.
    property real centerPitch: 0
    // Content can give back padding without changing its artwork.
    property real leadingTrim: 0
    property real trailingTrim: 0
    readonly property var loadedContent: content.item
    // Content owns the largest-state rectangle in its native coordinates.
    readonly property rect contentBounds: loadedContent ? loadedContent.layoutBounds : Qt.rect(0, 0, 0, 0)
    // Fixed optical bounds describe the largest silhouette, never current-state ink.
    // Keep the full canvas reservation; only compensate its unused side bearings.
    readonly property rect contentOpticalBounds: loadedContent?.opticalBounds ?? contentBounds
    // An explicit artwork center permits attached content (battery percentage).
    readonly property real contentCenterX: loadedContent?.iconCenterX ?? (contentOpticalBounds.x + contentOpticalBounds.width / 2)
    readonly property real iconCenterX: layoutBounds.x + contentCenterX - contentBounds.x
    readonly property real leftPadding: Math.max(0, (centerPitch > 0 ? centerPitch / 2 - (contentCenterX - contentBounds.x) : Style.barIconGap / 2 - (contentOpticalBounds.x - contentBounds.x)) - leadingTrim)
    readonly property real rightPadding: Math.max(0, (centerPitch > 0 && loadedContent?.iconCenterX === undefined ? centerPitch / 2 - (contentBounds.x + contentBounds.width - contentCenterX) : Style.barIconGap / 2 - (contentBounds.x + contentBounds.width - contentOpticalBounds.x - contentOpticalBounds.width)) - trailingTrim)
    readonly property rect layoutBounds: Qt.rect(leftPadding, (height - contentBounds.height) / 2, contentBounds.width, contentBounds.height)
    readonly property rect opticalBounds: Qt.rect(layoutBounds.x + contentOpticalBounds.x - contentBounds.x, layoutBounds.y + contentOpticalBounds.y - contentBounds.y, contentOpticalBounds.width, contentOpticalBounds.height)
    implicitWidth: contentBounds.width + leftPadding + rightPadding
    implicitHeight: 28

    BarForegroundShadow {
        source: content
        visible: root.shadowEnabled
    }
    Loader {
        id: content
        x: root.layoutBounds.x - root.contentBounds.x
        y: root.layoutBounds.y - root.contentBounds.y
        sourceComponent: root.contentComponent
    }
}
