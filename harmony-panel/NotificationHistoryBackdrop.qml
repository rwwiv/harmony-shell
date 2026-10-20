import QtQuick
import "components"
import "components/PanelStyle.js" as Style

// A defined square-edged column avoids the compositor blur's alpha-cutoff
// boundary across a gradient. Paint only; never extend history's input region.
Rectangle {
    property color tint: PopupStyle.translucent(Qt.darker(PopupStyle.osdSolid, 1.1), Style.notificationHistoryBackdropOpacity)
    color: tint
    radius: 0
    enabled: false
}
