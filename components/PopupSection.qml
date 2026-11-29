import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

Controls.Control {
    id: root
    property real cornerScale: PopupStyle.cornerScale
    padding: Style.popupSectionInset
    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding
    background: Rectangle {
        radius: 0
        // Grouping is independent of whether list rows are transparent.
        color: PopupStyle.tinted(PopupStyle.popupSurface, Style.popupSectionTint)
    }
}
