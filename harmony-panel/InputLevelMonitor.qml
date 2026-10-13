import QtQuick
import Quickshell.Services.Pipewire
import "InputLevel.js" as InputLevel

QtObject {
    id: root
    property var node: null
    property bool enabled: false
    property bool known: false
    readonly property real level: known && enabled ? InputLevel.fraction(monitor.peak) : 0
    property var monitor: PwNodePeakMonitor {
        node: root.node
        enabled: root.enabled
    }
    onEnabledChanged: known = false
    onNodeChanged: known = false
    property QtObject updates: Connections {
        target: root.monitor
        function onPeaksChanged() {
            // Clearing publishes an empty vector. Silence publishes zeros even
            // when peakChanged cannot fire; neither is capture acknowledgement.
            if (root.enabled && root.monitor.peaks.length > 0)
                root.known = true;
        }
    }
}
