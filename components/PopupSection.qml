import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

Controls.Control {
    id: root
    property real cornerScale: PopupStyle.cornerScale
    padding: Style.popupSectionInset
    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding
    background: Rectangle {
        radius: Style.popupInnerRadius * root.cornerScale
        // Grouping is independent of whether list rows are transparent.
        color: Qt.tint(PopupStyle.popupSurface, Qt.rgba(1, 1, 1, Style.popupSectionTint))
    }
}
