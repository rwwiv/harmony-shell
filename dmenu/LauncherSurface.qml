import QtQuick
import "components/PanelStyle.js" as SharedStyle

PickerSurface {
    id: root
    required property var palette
    property bool opened: false
    property int resultsMotionDuration: SharedStyle.disclosureMotionDuration
    request: ({apps: true, inputOnly: false, palette: root.palette, width: 441, minHeight: 0, maxHeight: 378})

    // Reserve the expanded card so even on short screens the query stays put.
    readonly property int screenInset: 16
    readonly property real windowHeight: Math.min(availableHeight - screenInset * 2,
        card.expandedFixedHeight + request.maxHeight + shadowPadding * 2)
    readonly property int windowTop: Math.round(Math.max(screenInset,
        Math.min(availableHeight * 0.335 - shadowPadding - card.searchHeight / 2,
            availableHeight - windowHeight - screenInset)))

    width: implicitWidth
    height: implicitHeight
    enabled: opened
    // Trace the stationary host, including the card's empty space.
    Item {
        width: root.width
        height: root.windowHeight
        z: 1000
        visible: root.scrollTrace
        WheelTrace {
            boundary: "host"
            enabled: root.scrollTrace
            flickable: root.card.scrollViewport
        }
    }
    onOpenedChanged: {
        if (opened) {
            // Reset happens while hidden; restore focus after enabling/mapping.
            Qt.callLater(() => {
                if (root.opened)
                    root.card.focusSearch();
            });
        }
    }
    // Hyprland owns the window fade. These animations only follow disclosure.
    Behavior on height {
        enabled: root.opened && root.animationsEnabled
        onEnabledChanged: if (!enabled) {
            heightMotion.complete();
            root.height = Qt.binding(() => root.implicitHeight);
        }
        NumberAnimation {
            id: heightMotion
            duration: root.resultsMotionDuration
            easing.type: Easing.InOutCubic
        }
    }
}
