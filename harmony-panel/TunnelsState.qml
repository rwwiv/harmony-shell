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
    property bool actionReceived: false
    property bool actionInvalid: false
    property bool actionFinished: false
    property bool monitorFailed: false
    readonly property bool actionBusy: inFlight !== null
    readonly property bool writable: active && available && !actionBusy
    readonly property string errorText: statusError
    readonly property bool attention: !!statusError || tunnels.some(tunnel => Tunnels.needsAttention(tunnel, available))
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
        return dispatch(name, value, value ? ["up", name, "--non-interactive", "--json"] : ["down", name, "--json"], false);
    }
    function add(draft) {
        if (!writable)
            return false;
        const error = Tunnels.creationError(draft, tunnels);
        if (error) {
            actionError = error;
            return false;
        }
        return dispatch(draft.name, true, ["up", draft.name, draft.host, draft.local, draft.remote, "--create", "--direction", draft.direction, "--non-interactive", "--json"], true);
    }
    function dispatch(name, value, argv, creating) {
        actionError = "";
        actionName = name;
        inFlight = {
            name: name,
            value: value,
            creating: creating
        };
        actionReceived = false;
        actionInvalid = false;
        actionFinished = false;
        action.command = toolCommand.concat(argv);
        action.running = true;
        actionDeadline.restart();
        return true;
    }
    function settleReadback() {
        if (!actionFinished || !inFlight || !available)
            return;
        const observed = tunnels.find(tunnel => tunnel.name === inFlight.name);
        if (observed && observed.enabled === inFlight.value && observed.state === (inFlight.value ? "up" : "stopped")) {
            readbackDeadline.stop();
            inFlight = null;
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
        monitor.running = active;
        if (!active) {
            available = false;
            if (action.running) {
                actionError = "Tunnel change interrupted; check state before retrying.";
                action.signal(15);
                actionKill.restart();
            }
        }
    }
    Component.onCompleted: if (active)
        monitor.running = true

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
        stdout: SplitParser {
            onRead: line => {
                try {
                    const value = JSON.parse(line);
                    if (!Tunnels.valid(value))
                        throw new Error("invalid snapshot");
                    root.actionReceived = value.available;
                } catch (_) {
                    root.actionInvalid = true;
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel tunnels: action", root.actionName, line.slice(0, 1024))
        }
        onExited: (exitCode, exitStatus) => {
            actionDeadline.stop();
            actionKill.stop();
            if (exitCode !== 0 || exitStatus !== 0 || !root.actionReceived || root.actionInvalid) {
                if (!root.actionError)
                    root.actionError = "Could not change " + root.actionName + ". Check its current state and details.";
                console.warn("harmony-panel tunnels: action failed", root.actionName, exitCode, exitStatus);
                root.inFlight = null;
            } else {
                // Command success is not a substitute for the shared observer.
                root.actionFinished = true;
                readbackDeadline.restart();
                root.settleReadback();
            }
        }
        onRunningChanged: if (!running && root.inFlight) {
            // Failed-to-start has no exited signal. Defer so normal exit can
            // provide its status first; never leave controls permanently busy.
            Qt.callLater(() => {
                if (!action.running && root.inFlight && !root.actionFinished) {
                    actionDeadline.stop();
                    root.actionError = "Could not start tunnelctl.";
                    root.inFlight = null;
                }
            });
        }
    }
    Timer {
        id: readbackDeadline
        interval: 15000
        onTriggered: {
            root.actionError = "Tunnel change was not confirmed by the observer; check its current state.";
            console.warn("harmony-panel tunnels: readback timed out", root.actionName);
            root.inFlight = null;
        }
    }
    Timer {
        id: actionDeadline
        interval: 90000
        onTriggered: {
            root.actionError = "Tunnel change timed out; check its current state before retrying.";
            console.warn("harmony-panel tunnels: action timed out", root.actionName);
            action.signal(15);
            actionKill.restart();
        }
    }
    Timer {
        id: actionKill
        interval: 1000
        onTriggered: if (action.running)
            action.signal(9)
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
