import QtQuick
import Quickshell
import Quickshell.Io
import "NetworkManagerSnapshot.js" as NetworkManagerSnapshot

Scope {
    id: root
    property string helperPath: Quickshell.shellPath("network_monitor.py")
    property bool networkManager: false
    property var wirelessController: null
    readonly property var snapshot: networkManager ? NetworkManagerSnapshot.merge(kernelSnapshot, wirelessController) : kernelSnapshot
    property var kernelSnapshot: ({
            available: false,
            connected: false,
            kind: "none"
        })
    Process {
        id: monitor
        command: ["python3", "-B", root.helperPath].concat(root.networkManager ? ["--kernel-only"] : [])
        running: true
        onRunningChanged: {
            if (!running) {
                root.kernelSnapshot = {
                    available: false,
                    connected: false,
                    kind: "none"
                };
                console.warn("harmony-panel: network monitor stopped; retrying in 5 seconds");
                retry.restart();
            }
        }
        stdout: SplitParser {
            onRead: line => {
                try {
                    const value = JSON.parse(line);
                    if (typeof value.available !== "boolean" || typeof value.connected !== "boolean" || !["wifi", "ethernet", "other", "none"].includes(value.kind))
                        throw new Error("Invalid status");
                    root.kernelSnapshot = value;
                } catch (error) {
                    root.kernelSnapshot = {
                        available: false,
                        connected: false,
                        kind: "none"
                    };
                    console.error("harmony-panel: invalid network monitor response");
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel network:", line)
        }
    }
    Timer {
        id: retry
        interval: 5000
        onTriggered: monitor.running = true
    }
}
