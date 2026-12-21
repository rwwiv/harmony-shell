import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "harmony-panel" as Panel
import "harmony-panel/RuntimePaths.js" as Paths

ShellRoot {
    id: root
    property bool bridgeReady: false
    property bool inhibited: false
    readonly property string helperDirectory: Paths.helpers(Quickshell.shellPath("harmony-panel"), Quickshell.env("HOME"), Quickshell.env("XDG_DATA_HOME"), Quickshell.env("HARMONY_HELPER_ROOT"), Quickshell.env("HARMONY_SHARE_ROOT"))

    Panel.PanelSettings {
        id: settings
    }
    IdleMonitor {
        id: lockIdle
        timeout: settings.snapshot.idle.lockSeconds
        enabled: settings.snapshot.idle.enabled && root.bridgeReady && !root.inhibited
        respectInhibitors: true
        onIsIdleChanged: if (enabled)
            bridge.write(isIdle ? "lock\n" : "wake\n")
    }
    IdleMonitor {
        id: sleepIdle
        timeout: settings.snapshot.idle.suspendSeconds
        enabled: settings.snapshot.idle.enabled && root.bridgeReady && !root.inhibited
        respectInhibitors: true
        onIsIdleChanged: if (enabled && isIdle)
            bridge.write("suspend\n")
    }
    Process {
        id: bridge
        command: ["python3", "-B", root.helperDirectory + "/idle_session.py", Quickshell.shellPath("lock.qml")]
        stdinEnabled: true
        running: settings.snapshot.idle.enabled
        stdout: SplitParser {
            onRead: line => {
                if (line === "ready")
                    root.bridgeReady = true;
                else if (line === "inhibited" || line === "uninhibited")
                    root.inhibited = line === "inhibited";
            }
        }
        stderr: SplitParser {
            onRead: line => console.info(line)
        }
        onExited: (code, status) => {
            root.bridgeReady = false;
            root.inhibited = false;
            if (settings.snapshot.idle.enabled) {
                console.error("harmony idle: session bridge exited", code, status);
                Qt.exit(1);
            }
        }
    }
}
