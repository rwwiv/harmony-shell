import QtQuick
import Quickshell
import Quickshell.Io
import "Tunnels.js" as Tunnels

Scope {
    id: root
    property bool active: false
    property var toolCommand: [Quickshell.env("HOME") + "/.local/bin/tunnelctl"]
    property var watchCommand: toolCommand.concat(["watch", "--json"])
    property var tunnels: []
    property bool available: false
    property bool received: false
    property string statusError: ""
    property string actionError: ""
    property string actionName: ""
    property var inFlight: null
    property int serial: 0
    property bool actionReady: false
    property bool listenerFailed: false
    property bool retiring: false
    property bool actionFinished: false
    property bool monitorFailed: false
    signal created(int requestId)
    readonly property bool actionBusy: inFlight !== null
    readonly property bool writable: active && available && actionReady && !actionBusy
    readonly property bool firstRead: active && !received && !statusError
    readonly property string errorText: statusError || (active && listenerFailed ? "Tunnel controls unavailable." : "")
    readonly property bool attention: !!errorText || tunnels.some(tunnel => Tunnels.needsAttention(tunnel, available))
    function pending(name) {
        return !!inFlight && inFlight.name === name;
    }
    function shownValue(name) {
        if (!available)
            return null;
        if (pending(name))
            return inFlight.value;
        const tunnel = tunnels.find(item => item.name === name);
        return tunnel ? tunnel.enabled : null;
    }
    function acceptSnapshot(value) {
        if (!Tunnels.valid(value))
            return false;
        received = true;
        available = value.available;
        if (available) {
            tunnels = value.tunnels;
            statusError = "";
            settleReadback();
        } else {
            // Retain identity, never present stale observations as current.
            statusError = "Tunnel status unavailable.";
        }
        return true;
    }
    function request(name, value) {
        if (!writable || typeof value !== "boolean" || !tunnels.some(tunnel => tunnel.name === name))
            return false;
        return dispatch({name: name, operation: value ? "up" : "down"});
    }
    function add(draft) {
        if (!writable)
            return 0;
        const error = Tunnels.creationError(draft, tunnels);
        if (error) {
            actionError = error;
            return 0;
        }
        dispatch({operation: "create", name: draft.name, host: draft.host, local: draft.local, remote: draft.remote, direction: draft.direction});
        return serial;
    }
    function dispatch(message) {
        actionError = "";
        actionName = message.name;
        message.id = ++serial;
        inFlight = {
            id: message.id,
            name: message.name,
            value: message.operation !== "down",
            creation: message.operation === "create" ? message : null
        };
        actionFinished = false;
        actionDeadline.restart();
        action.write(JSON.stringify(message) + "\n");
        return true;
    }
    function failAction(reason) {
        if (!inFlight)
            return;
        actionDeadline.stop();
        readbackDeadline.stop();
        actionError = reason;
        console.warn("harmony-panel tunnels: action", inFlight.id, actionName, reason);
        inFlight = null;
    }
    function retire(reason) {
        retiring = true;
        listenerFailed = active;
        actionReady = false;
        failAction(reason);
        if (action.running)
            action.signal(9);
    }
    function receive(line) {
        if (!active || retiring)
            return;
        try {
            const reply = JSON.parse(line);
            if (!actionReady && reply.ready === true) {
                listenerFailed = false;
                actionReady = true;
                actionDeadline.stop();
                return;
            }
            if (!Number.isInteger(reply.id) || typeof reply.ok !== "boolean")
                throw new Error("invalid reply");
            if (!inFlight || reply.id !== inFlight.id || actionFinished)
                return;
            actionDeadline.stop();
            if (!reply.ok) {
                failAction("Could not change " + actionName + ". Check its current state and details.");
                return;
            }
            actionFinished = true;
            readbackDeadline.restart();
            settleReadback();
        } catch (_) {
            retire("Invalid tunnel command response.");
        }
    }
    function settleReadback() {
        if (!actionFinished || !inFlight || !available)
            return;
        const observed = tunnels.find(tunnel => tunnel.name === inFlight.name);
        if (observed && observed.enabled === inFlight.value && observed.state === (inFlight.value ? "up" : "stopped")) {
            const draft = inFlight.creation;
            if (draft && !Tunnels.matchesDraft(observed, draft))
                return;
            readbackDeadline.stop();
            inFlight = null;
            if (draft)
                created(draft.id);
        }
    }
    function failMonitor(reason) {
        if (statusError !== reason)
            console.warn("harmony-panel tunnels: observer", reason);
        available = false;
        statusError = reason;
    }
    onActiveChanged: {
        retry.stop();
        actionRetry.stop();
        monitor.running = active;
        if (active) {
            action.running = true;
        } else {
            available = false;
            received = false;
            statusError = "";
            retire("Tunnel change interrupted; check state before retrying.");
        }
    }
    Component.onCompleted: if (active) {
        monitor.running = true;
        action.running = true;
    }

    Process {
        id: monitor
        objectName: "tunnelsObserver"
        command: root.watchCommand
        onStarted: root.monitorFailed = false
        onRunningChanged: if (!running) {
            observerKill.stop();
            if (root.active) {
                root.failMonitor("Tunnel observer stopped.");
                retry.restart();
            }
        }
        stdout: SplitParser {
            onRead: line => {
                if (root.monitorFailed)
                    return;
                try {
                    if (!root.acceptSnapshot(JSON.parse(line)))
                        throw new Error("invalid snapshot");
                } catch (_) {
                    root.monitorFailed = true;
                    root.failMonitor("Invalid tunnel status response.");
                    monitor.signal(15);
                    observerKill.restart();
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel tunnels: observer diagnostic", line.slice(0, 1024))
        }
    }
    Process {
        id: action
        objectName: "tunnelsAction"
        command: root.toolCommand.concat(["_listen"])
        stdinEnabled: true
        onStarted: {
            root.retiring = false;
            actionDeadline.restart();
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel tunnels: action", root.actionName, line.slice(0, 1024))
        }
        onRunningChanged: if (!running) {
            actionDeadline.stop();
            root.retiring = true;
            root.actionReady = false;
            root.failAction("Tunnel controls stopped; check state before retrying.");
            if (root.active) {
                root.listenerFailed = true;
                console.warn("harmony-panel tunnels: command listener stopped");
                actionRetry.restart();
            }
        }
    }
    Timer {
        id: readbackDeadline
        interval: 15000
        onTriggered: root.failAction("Tunnel change was not confirmed by the observer; check its current state.")
    }
    Timer {
        id: actionDeadline
        interval: root.actionReady ? 90000 : 5000
        onTriggered: root.retire("Tunnel change timed out; check its current state before retrying.")
    }
    Timer {
        id: actionRetry
        interval: 5000
        onTriggered: if (root.active)
            action.running = true
    }
    Timer {
        id: observerKill
        interval: 1000
        onTriggered: if (monitor.running)
            monitor.signal(9)
    }
    Timer {
        id: retry
        interval: 5000
        onTriggered: if (root.active)
            monitor.running = true
    }
}
