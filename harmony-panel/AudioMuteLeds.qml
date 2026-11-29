import QtQuick
import Quickshell
import Quickshell.Io

// One observer for both shared audio controllers, never one per screen/button.
// Readbacks come from the server, not Quickshell's optimistic muted property.
Scope {
    id: root
    required property string helperPath
    property bool active: false
    property string lastFailure: ""

    Process {
        id: monitor
        command: ["python3", "-B", root.helperPath]
        stdinEnabled: true
        running: root.active
        stderr: SplitParser {
            onRead: line => {
                if (line !== root.lastFailure) {
                    root.lastFailure = line;
                    console.warn("harmony-panel:", line);
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (root.active && (exitCode !== 0 || exitStatus !== 0)) {
                const message = JSON.stringify({
                    operation: "audio_mute_led_monitor_exit",
                    exitCode: exitCode,
                    exitStatus: exitStatus,
                    retrySeconds: 30
                });
                if (!root.lastFailure) {
                    root.lastFailure = message;
                    console.warn("harmony-panel:", message);
                }
                retry.restart();
            }
        }
    }
    Timer {
        id: retry
        interval: 30000
        onTriggered: if (root.active)
            monitor.running = true
    }
}
