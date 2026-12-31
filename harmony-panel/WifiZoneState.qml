import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    required property string helperPath
    required property bool enabled
    readonly property bool ready: enabled && worker.running && !restart.running
    readonly property bool busy: pendingId !== 0
    property int serial: 0
    property int pendingId: 0
    signal received(int id, var status, string error)

    function request(message) {
        if (!ready || busy)
            return 0;
        const id = ++serial;
        pendingId = id;
        deadline.restart();
        worker.write(JSON.stringify(Object.assign({id: id}, message)) + "\n");
        return id;
    }

    function finish(status, error) {
        const id = pendingId;
        deadline.stop();
        if (id) {
            received(id, status, error);
            pendingId = 0;
        }
    }

    Process {
        id: worker
        command: ["/usr/bin/python3", "-B", root.helperPath]
        running: root.enabled && !restart.running
        stdinEnabled: true
        onExited: {
            if (root.enabled)
                restart.restart();
            root.finish(null, "unconfirmed");
        }
        stdout: SplitParser {
            onRead: line => {
                try {
                    const reply = JSON.parse(line);
                    if (!root.pendingId || reply.id !== root.pendingId)
                        return;
                    const status = reply.status;
                    if (status && Array.isArray(status.zones) && Array.isArray(status.identity)
                            && typeof status.zone === "string"
                            && (status.confirmZone === undefined || typeof status.confirmZone === "string")
                            && typeof status.activeZone === "string" && typeof status.defaultZone === "string")
                        root.finish(status, "");
                    else if (typeof reply.error === "string")
                        root.finish(null, reply.error);
                    else
                        throw new Error("Invalid Wi-Fi zone response");
                } catch (_) {
                    console.warn("harmony-panel: invalid Wi-Fi zone response");
                    root.finish(null, "unconfirmed");
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel:", line)
        }
    }
    Timer {
        id: deadline
        interval: 35000
        onTriggered: {
            console.warn("harmony-panel: Wi-Fi zone request timed out");
            restart.restart();
            root.finish(null, "unconfirmed");
        }
    }
    Timer {
        id: restart
        interval: 5000
    }
}
