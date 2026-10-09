import QtQuick
import "components/PanelStyle.js" as SharedStyle

PickerSurface {
    id: root
    property bool opened: false
    property int resultsMotionDuration: SharedStyle.disclosureMotionDuration
    // Reserve the expanded geometry once. The search field stays in place,
    // and result growth does not need a compositor resize round trip.
    readonly property real windowHeight: Math.min(availableHeight - 32, card.expandedFixedHeight + request.maxHeight + shadowPadding * 2)

    width: implicitWidth
    height: implicitHeight
    enabled: opened
    // Match the reserved host geometry, including the compact state's empty
    // space. The existing native card mask still decides what reaches Qt.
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
    // Hyprland owns the window fade; keep content opaque and stationary.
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
