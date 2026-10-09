pragma ComponentBehavior: Bound

import QtQuick
import "PanelStyle.js" as Style

PopupListSurface {
    id: root
    property var rows: []
    property real labelColumnWidth: Math.min(92, availableWidth * 0.35)
    property real stackThreshold: 240
    verticalPadding: rows.length ? Style.compactSpacing : 0
    horizontalPadding: Style.innerInset
    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding
    contentItem: Column {
        spacing: Style.compactSpacing
        Repeater {
            model: root.rows
            PropertyRow {
                required property var modelData
                width: root.availableWidth
                horizontalPadding: 0
                label: modelData.label ?? ""
                value: modelData.value ?? ""
                monospace: modelData.monospace === true
                labelColumnWidth: root.labelColumnWidth
                stacked: root.availableWidth < root.stackThreshold
            }
        }
    }
}
