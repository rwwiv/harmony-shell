pragma ComponentBehavior: Bound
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
    readonly property bool active: panelSettings.snapshot.idle.enabled
    readonly property bool watchIdle: root.active && root.bridgeReady && !root.inhibited && !control.held
    readonly property Panel.IdleInhibition idleInhibitor: inhibitor.item as Panel.IdleInhibition
    readonly property string helperDirectory: Paths.helpers(Quickshell.shellPath("harmony-panel"), Quickshell.env("HOME"), Quickshell.env("XDG_DATA_HOME"), Quickshell.env("HARMONY_HELPER_ROOT"), Quickshell.env("HARMONY_SHARE_ROOT"))

    Panel.PanelSettings {
        id: panelSettings
    }
    Panel.IdleControl {
        id: control
        socketPath: Quickshell.env("HARMONY_IDLE_CONTROL_SOCKET") || ""
        available: root.active && root.bridgeReady
        inhibitorError: root.idleInhibitor?.errorText ?? ""
    }
    Loader {
        id: inhibitor
        active: root.active
        sourceComponent: Panel.IdleInhibition {
            helperDirectory: root.helperDirectory
            enabled: control.held
        }
    }
    IdleMonitor {
        id: lockIdle
        timeout: panelSettings.snapshot.idle.lockSeconds
        enabled: root.watchIdle
        respectInhibitors: true
        onIsIdleChanged: if (enabled && isIdle)
            bridge.write("lock\n")
    }
    IdleMonitor {
        id: sleepIdle
        timeout: panelSettings.snapshot.idle.suspendSeconds
        enabled: root.watchIdle
        respectInhibitors: true
        onIsIdleChanged: if (enabled && isIdle)
            bridge.write("suspend\n")
    }
    Process {
        id: bridge
        command: ["python3", "-B", root.helperDirectory + "/idle_session.py", Quickshell.shellPath("lock.qml"), panelSettings.snapshot.compositor]
        stdinEnabled: true
        running: root.active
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
            if (root.active) {
                console.error("harmony idle: session bridge exited", code, status);
                Qt.exit(1);
            }
        }
    }
}
