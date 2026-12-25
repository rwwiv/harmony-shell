pragma ComponentBehavior: Bound

import QtQuick
import "components" as Shared
import "Battery.js" as Battery
import "components/PanelStyle.js" as Style

ModuleButton {
    id: root
    // Keep the same footprint at every position, including the end of the row.
    trailingTrim: Style.barAfterBatteryTrim
    property var snapshot: null
    property var adwaita: null
    property var profiles: []
    property string activeProfile: ""
    readonly property var view: Battery.view(snapshot)
    property bool observed: false
    readonly property bool firstRead: !observed && snapshot?.ready !== true
    onSnapshotChanged: if (snapshot?.ready)
        observed = true
    // Current label ink, not its fixed 100% reservation or the button padding.
    readonly property var contentView: loadedContent
    readonly property real visibleContentRight: errorText ? errorContentRight : contentView ? layoutBounds.x - contentView.layoutBounds.x + contentView.visibleContentRight : 0
    signal notifyRequested(string message)
    signal profileRequested(string profile)

    visible: view.visible
    hint: firstRead ? "Battery" : view.lines[0].indexOf(view.percentageText) === 0 ? view.lines[0] : view.percentageText + " · " + view.lines[0]
    accessibleName: firstRead ? "Battery" : view.available ? "Battery, " + view.lines[0] : "Battery unavailable"
    onSecondaryRequested: notifyRequested(firstRead ? "Battery status unknown" : view.summary)

    contentComponent: Item {
        readonly property real visibleContentRight: percentageLabel.x + currentPercentageInk.tightBoundingRect.x + currentPercentageInk.tightBoundingRect.width
        // Center the fixed 26px artwork canvas, never the icon-plus-label group.
        readonly property real iconCenterX: 13
        // Both profiles reserve the Custom terminal and the longest label.
        readonly property rect layoutBounds: Qt.rect(2, 1, implicitWidth - 2, 16)
        implicitWidth: Math.ceil(26 + Style.barBatteryLabelGap + Math.max(percentageLabel.width, percentageInk.tightBoundingRect.x + percentageInk.tightBoundingRect.width))
        implicitHeight: 18
        TextMetrics {
            id: percentageInk
            font: percentageLabel.font
            renderType: Text.NativeRendering
            text: "100%"
        }
        FontMetrics {
            id: percentageMetrics
            font: percentageLabel.font
        }
        TextMetrics {
            id: currentPercentageInk
            font: percentageLabel.font
            renderType: Text.NativeRendering
            text: percentageLabel.text
        }
        BatteryIcon {
            id: batteryIcon
            objectName: "batteryIcon"
            width: 26
            height: 18
            // Preserve native artwork centering and profile-specific internal gap.
            x: (26 - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            available: root.view.available
            percentage: root.view.percentage === null ? 0 : root.view.percentage
            charging: root.view.charging
            holding: root.view.holding
            color: root.foregroundColor
            fillColor: root.view.charging || root.view.warning ? root.view.fillColor : root.foregroundColor
        }
        Text {
            id: percentageLabel
            objectName: "batteryPercentage"
            // Fixed separation, independent of the font's space advance.
            x: batteryIcon.x + batteryIcon.width + Style.barBatteryLabelGap
            // Center visible digit/percent ink, not the font's ascent/descent box.
            y: parent.height / 2 - baselineOffset - (percentageInk.tightBoundingRect.y + percentageInk.tightBoundingRect.height / 2)
            text: root.view.percentageText
            textFormat: Text.PlainText
            font.family: Shared.PopupStyle.monospaceFontFamily
            font.pixelSize: 13
            renderType: Text.NativeRendering
            width: Math.ceil(percentageMetrics.advanceWidth("100%"))
            horizontalAlignment: Text.AlignLeft
            color: root.foregroundColor
        }
    }

    menuComponent: BatteryMenu {
        adwaita: root.adwaita
        animationsEnabled: root.animationsEnabled
        batteryState: root.view
        firstRead: root.firstRead
        lines: root.view.lines
        profiles: root.profiles
        activeProfile: root.activeProfile
        onProfileRequested: profile => root.profileRequested(profile)
    }
}
