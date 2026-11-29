import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property string socketPath: String(Quickshell.env("HARMONY_SCREENSHOT_SOCKET") || "")
    property int sequence: 0
    property int reconnectAttempts: 0
    property var requests: ({})
    readonly property bool ready: socket.connected
    signal finished(int id, string operation, bool success, var result, string error)
    onSocketPathChanged: {
        reconnectAttempts = 0;
        socket.connected = false;
    }

    function request(operation, args) {
        if (!ready || Object.keys(requests).length >= 16) {
            console.error("harmony screenshot: listener unavailable or queue full", operation);
            return 0;
        }
        const id = ++sequence;
        const frame = JSON.stringify({
            id: id,
            operation: operation,
            args: args
        }) + "\n";
        if (frame.length > 60000)
            return 0;
        requests[id] = {
            operation: operation,
            deadline: Date.now() + 35000
        };
        socket.write(frame);
        socket.flush();
        return id;
    }
    function failAll(message) {
        const old = requests;
        requests = ({});
        for (const id of Object.keys(old))
            finished(Number(id), old[id].operation, false, ({}), message);
    }
    Timer {
        interval: 250
        running: true
        repeat: true
        onTriggered: {
            if (!socket.connected && root.socketPath && root.reconnectAttempts < 20) {
                root.reconnectAttempts++;
                socket.connected = true;
            }
            for (const id of Object.keys(root.requests)) {
                if (Date.now() >= root.requests[id].deadline) {
                    root.failAll("Screenshot request timed out; not replayed");
                    socket.connected = false;
                    break;
                }
            }
        }
    }
    Socket {
        id: socket
        path: root.socketPath
        onConnectedChanged: {
            if (connected)
                root.reconnectAttempts = 0;
            else
                root.failAll("Screenshot listener disconnected; not replayed");
        }
        parser: SplitParser {
            onRead: line => {
                try {
                    if (line.length > 65536)
                        throw new Error("Oversized screenshot response");
                    const reply = JSON.parse(line);
                    const pending = root.requests[reply.id];
                    if (!pending || typeof reply.ok !== "boolean")
                        throw new Error("Unexpected screenshot response");
                    delete root.requests[reply.id];
                    if (!reply.ok)
                        console.error("harmony screenshot:", pending.operation, reply.error);
                    root.finished(reply.id, pending.operation, reply.ok, reply.result || ({}), reply.error || "");
                } catch (error) {
                    console.error("harmony screenshot protocol:", String(error));
                    root.failAll("Invalid screenshot response");
                    socket.connected = false;
                }
            }
        }
    }
}
