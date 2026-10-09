import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

// Rows own their 12px text inset; this surface adds only group-end breathing room.
Controls.Control {
    id: root
    property bool framed: true
    padding: 0
    verticalPadding: framed ? Style.compactSpacing : 0
    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding
    background: Rectangle {
        visible: root.framed
        // Apply fill alpha only to the background, keeping detail text opaque.
        color: PopupStyle.listFill
        radius: Style.radius
        border.width: Style.borderWidth
    }
}
