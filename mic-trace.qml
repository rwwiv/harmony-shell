//@ pragma IgnoreSystemSettings
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "harmony-panel" as Panel

// Source-only diagnostic. Sample the same level monitor as the microphone
// popup, without opening a window or saving audio or device information.
ShellRoot {
    id: root
    readonly property var source: Pipewire.defaultAudioSource
    property int samples: 0

    PwObjectTracker {
        objects: [root.source]
    }
    Panel.InputLevelMonitor {
        id: meter
        node: root.source
        enabled: Pipewire.ready && !!root.source?.ready && !!root.source.audio && !root.source.audio.muted
    }
    ElapsedTimer {
        id: clock
    }
    Timer {
        interval: 16
        repeat: true
        running: true
        onTriggered: {
            const ms = clock.elapsedMs();
            if (ms >= 12000) {
                if (!root.samples)
                    console.warn("meter-trace: no samples; check the default input and mute state");
                Qt.quit();
                return;
            }
            if (!meter.known)
                return;
            root.samples++;
            console.info("meter-trace: " + [ms, meter.targetLevel.toFixed(4), meter.level.toFixed(4)].join(","));
        }
    }
    Component.onCompleted: clock.restart()
}
