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
    signal finished(int id, string operation, bool success, var result, string error, bool uncertain)
    onSocketPathChanged: {
        reconnectAttempts = 0;
        socket.connected = false;
    }

    function isObject(value) {
        return value !== null && typeof value === "object" && !Array.isArray(value);
    }
    function fitsFrame(text) {
        // Reserve LF. Each UTF-16 code unit costs at most three UTF-8 bytes.
        return text.length < 65536 && (text.length * 3 < 65536
            || encodeURIComponent(text).replace(/%[0-9A-F]{2}/g, "_").length < 65536);
    }
    function validReply(reply) {
        if (Object.keys(reply).length !== 3)
            return false;
        return reply.ok ? isObject(reply.result)
                        : typeof reply.error === "string" && reply.error.length > 0;
    }
    function request(operation, args) {
        if (!ready || Object.keys(requests).length >= 16)
            return reject(operation, "listener unavailable or queue full");
        if (typeof operation !== "string" || !operation || !isObject(args))
            return reject(operation, "invalid request");
        if (sequence === 2147483647) {
            console.error("harmony screenshot: request ids exhausted");
            socket.connected = false;
            return 0;
        }
        const id = ++sequence;
        const frame = JSON.stringify({version: 1, id: id, operation: "screenshot." + operation, args: args});
        if (!fitsFrame(frame))
            return reject(operation, "oversized request");
        requests[id] = {
            operation: operation,
            deadline: Date.now() + 35000
        };
        socket.write(frame + "\n");
        socket.flush();
        return id;
    }
    // Release any directory or preview lease a rejected request left behind.
    function reject(operation, message) {
        console.error("harmony screenshot:", operation, message);
        if (operation === "save" || operation === "cleanup")
            socket.connected = false;
        return 0;
    }
    function failAll(message) {
        const old = requests;
        requests = ({});
        for (const id of Object.keys(old))
            finished(Number(id), old[id].operation, false, ({}), message, true);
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
            if (connected) {
                root.reconnectAttempts = 0;
                if (root.sequence === 2147483647)
                    root.sequence = 0;
            } else
                root.failAll("Screenshot listener disconnected; not replayed");
        }
        parser: SplitParser {
            onRead: line => {
                try {
                    if (!root.fitsFrame(line))
                        throw new Error("Oversized screenshot response");
                    const reply = JSON.parse(line);
                    const pending = root.requests[reply.id];
                    if (!Number.isSafeInteger(reply.id) || !pending || typeof reply.ok !== "boolean"
                            || !root.validReply(reply))
                        throw new Error("Unexpected screenshot response");
                    delete root.requests[reply.id];
                    const uncertain = !reply.ok && ["timeout", "internal_error"].includes(reply.error);
                    if (!reply.ok)
                        root.reject(pending.operation, reply.error);
                    if (uncertain)
                        socket.connected = false;
                    root.finished(reply.id, pending.operation, reply.ok, reply.result || ({}), reply.error || "", uncertain);
                } catch (error) {
                    console.error("harmony screenshot protocol:", String(error));
                    root.failAll("Invalid screenshot response");
                    socket.connected = false;
                }
            }
        }
    }
}
