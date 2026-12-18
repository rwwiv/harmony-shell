import QtQuick
import Quickshell.Services.Pipewire
import "InputLevel.js" as InputLevel

QtObject {
    id: root
    property var node: null
    property bool enabled: false
    property bool animationsEnabled: true
    property bool known: false
    readonly property real targetLevel: known && enabled ? InputLevel.fraction(monitor.peak) : 0
    // Retarget without restarting an easing curve at each peak.
    property real level: 0
    function updateLevel() {
        // Set the policy before the target, including when a source disappears
        // mid-animation. Separate bindings can deliver these in either order.
        motion.enabled = known && enabled && animationsEnabled;
        level = targetLevel;
    }
    onTargetLevelChanged: updateLevel()
    onAnimationsEnabledChanged: updateLevel()
    onKnownChanged: if (!known)
        updateLevel()
    Behavior on level {
        id: motion
        SpringAnimation {
            spring: 5
            damping: 0.5
            epsilon: 0.001
        }
    }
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
            const peaks = root.monitor.peaks;
            root.known = root.enabled && !!root.node && peaks.length > 0 && Array.prototype.every.call(peaks, peak => Number.isFinite(peak) && peak >= 0);
        }
    }
}
