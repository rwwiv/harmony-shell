import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    required property string socketPath
    property var confirmed: null
    property var pending: null
    property var queued: null
    property int serial: 0
    property string failure: ""
    property string inhibitorError: ""
    readonly property var enabled: confirmed === null ? null : queued ?? pending?.enabled ?? confirmed
    readonly property bool actionBusy: confirmed === null || !connection.connected
    readonly property string errorText: failure || inhibitorError

    function connect() {
        if (!socketPath)
            return;
        deadline.restart();
        connection.connected = true;
    }

    function disconnect(message) {
        if (retry.running)
            return;
        if (failure !== message)
            console.warn("harmony-panel: Keep awake", message);
        failure = message;
        confirmed = null;
        pending = null;
        queued = null;
        inhibitorError = "";
        deadline.stop();
        retry.start();
        // Socket may be reporting a peer error before Qt has finished
        // disconnecting it. Close on the next event turn, not in that callback.
        closeConnection.restart();
    }

    function send() {
        if (actionBusy || pending !== null || queued === null)
            return;
        if (queued === confirmed) {
            queued = null;
            return;
        }
        pending = {version: 1, id: ++serial, enabled: queued};
        queued = null;
        deadline.restart();
        connection.write(JSON.stringify(pending) + "\n");
        connection.flush();
    }

    function toggle(): bool {
        if (actionBusy)
            return false;
        queued = !enabled;
        send();
        return true;
    }

    function receive(line) {
        if (!connection.connected || retry.running)
            return;
        let snapshot;
        try {
            if (line.length > 4096)
                throw new Error();
            snapshot = JSON.parse(line);
            if (!snapshot || snapshot.version !== 1 || typeof snapshot.available !== "boolean"
                    || typeof snapshot.enabled !== "boolean" || typeof snapshot.error !== "string"
                    || !Number.isSafeInteger(snapshot.reply)
                    || (snapshot.reply !== 0 && snapshot.reply !== pending?.id))
                throw new Error();
        } catch (_) {
            disconnect("Invalid response from the idle resident.");
            return;
        }
        if (snapshot.reply)
            pending = null;
        if (pending === null)
            deadline.stop();
        confirmed = snapshot.available ? snapshot.enabled : null;
        if (confirmed === null)
            queued = null;
        failure = "";
        inhibitorError = snapshot.error;
        send();
    }

    Component.onCompleted: connect()

    Timer {
        id: deadline
        interval: 2000
        onTriggered: root.disconnect("Idle resident did not acknowledge Keep awake.")
    }
    Timer {
        id: retry
        interval: 1000
        onTriggered: root.connect()
    }
    Timer {
        id: closeConnection
        interval: 0
        onTriggered: connection.connected = false
    }
    Socket {
        id: connection
        path: root.socketPath
        onConnectionStateChanged: if (!connected)
            root.disconnect("Idle resident disconnected.")
        onError: root.disconnect("Could not reach the idle resident.")
        parser: SplitParser {
            onRead: line => root.receive(line)
        }
    }
}
