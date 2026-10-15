import QtQuick
import "../components" as Shared

// Synthetic production-menu fixtures only, never load shell.qml or collectors.
Item {
    id: root
    required property string settingsJson
    required property url previewSource
    readonly property Item loadedPreview: preview.item as Item
    width: loadedPreview ? loadedPreview.width : 376
    height: loadedPreview ? loadedPreview.height : 600
    readonly property color surfaceColor: Shared.PopupStyle.palette.surface.color
    readonly property color primaryColor: Shared.PopupStyle.foreground
    readonly property color secondaryColor: Shared.PopupStyle.secondary
    Loader {
        id: preview
        Component.onCompleted: setSource(root.previewSource, {
            settingsJson: root.settingsJson
        })
        onLoaded: (item as Rectangle).color = "transparent"
    }
}
