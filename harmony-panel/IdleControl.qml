pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Owned by idle.qml. The panel can come and go without owning the inhibitor.
Scope {
    id: root
    required property string socketPath
    property bool available: false
    property string inhibitorError: ""
    property bool held: false
    property var peer: null

    function publish(reply = 0) {
        if (!peer?.connected)
            return;
        peer.write(JSON.stringify({version: 1, reply: reply, available: available,
            enabled: held, error: inhibitorError.slice(0, 512)}) + "\n");
        peer.flush();
    }

    function receive(connection, line) {
        if (connection !== peer)
            return;
        let request;
        try {
            if (line.length > 256)
                throw new Error("oversized Keep awake request");
            request = JSON.parse(line);
            if (!request || request.version !== 1 || !Number.isSafeInteger(request.id)
                    || request.id <= 0 || typeof request.enabled !== "boolean")
                throw new Error("invalid Keep awake request");
        } catch (_) {
            console.warn("harmony-idle: invalid Keep awake control frame");
            connection.connected = false;
            return;
        }
        if (available)
            held = request.enabled;
        publish(request.id);
    }

    onAvailableChanged: {
        if (!available)
            held = false;
        publish();
    }
    onInhibitorErrorChanged: publish()

    SocketServer {
        id: server
        path: root.socketPath
        active: path !== ""
        handler: Socket {
            id: connection
            onConnectionStateChanged: {
                if (connected) {
                    if (root.peer && root.peer !== connection) {
                        connected = false;
                    } else {
                        root.peer = connection;
                        root.publish();
                    }
                } else if (root.peer === connection) {
                    root.peer = null;
                }
            }
            parser: SplitParser {
                onRead: line => root.receive(connection, line)
            }
        }
    }
}
