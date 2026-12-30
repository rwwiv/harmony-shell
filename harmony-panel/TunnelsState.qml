import QtQuick
import Quickshell
import Quickshell.Io
import "Tunnels.js" as Tunnels

Scope {
    id: root
    required property string helperPath
    property var tunnels: []
    property bool available: false
    property string errorText: ""
    property var actionFailure: null
    property var inFlight: null
    property int serial: 0
    property bool accepting: false
    property bool freshSnapshot: false
    signal saved(int requestId)
    readonly property bool actionBusy: inFlight !== null
    readonly property bool writable: available && !actionBusy
    readonly property bool firstRead: !available && !errorText
    readonly property string actionError: actionFailure?.message || ""
    readonly property bool attention: !!errorText || tunnels.some(tunnel => Tunnels.needsAttention(tunnel, available))

    function pending(name) {
        return inFlight?.name === name;
    }
    function shownValue(name) {
        if (!available)
            return null;
        if (pending(name))
            return inFlight.operation !== "down";
        return tunnels.find(tunnel => tunnel.name === name)?.enabled ?? null;
    }
    function request(name, enabled) {
        const tunnel = tunnels.find(item => item.name === name);
        if (!writable || typeof enabled !== "boolean" || !tunnel || Tunnels.conflicted(tunnel))
            return false;
        dispatch({name: name, operation: enabled ? "up" : "down"});
        return true;
    }
    function add(draft) {
        if (!writable || Tunnels.creationError(draft, tunnels))
            return 0;
        return dispatch({operation: "create", name: draft.name, host: draft.host, local: draft.local, remote: draft.remote, direction: draft.direction});
    }
    function dispatch(message) {
        actionFailure = null;
        message.id = ++serial;
        freshSnapshot = false;
        inFlight = message;
        deadline.restart();
        worker.write(JSON.stringify(message) + "\n");
        return message.id;
    }
    function observed(request) {
        const tunnel = tunnels.find(item => item.name === request.name);
        return tunnel && (request.operation !== "create" || Tunnels.matchesDraft(tunnel, request)) ? tunnel : null;
    }
    function confirmed(request, tunnel) {
        const enabled = request.operation !== "down";
        return tunnel && tunnel.enabled === enabled && tunnel.state === (enabled ? "up" : "stopped");
    }
    function reconcileFailure() {
        const failure = actionFailure;
        if (!failure)
            return;
        const request = failure.request;
        const tunnel = observed(request);
        if (confirmed(request, tunnel) || (tunnel && request.operation !== "down" && Tunnels.needsAttention(tunnel, true)))
            actionFailure = null;
        else if (tunnel && request.operation === "create")
            actionFailure = {request: {name: request.name, operation: "up"}, message: failure.message};
        if (tunnel && request.operation === "create")
            saved(request.id);
    }
    function finish(message) {
        deadline.stop();
        const request = inFlight;
        inFlight = null;
        if (message) {
            console.warn("harmony-panel tunnels: unconfirmed request", request.id, request.operation);
            actionFailure = {request: request, message: message};
            if (freshSnapshot)
                reconcileFailure();
        } else if (request.operation === "create") {
            saved(request.id);
        }
    }
    function receive(line) {
        if (!accepting)
            return;
        try {
            const frame = JSON.parse(line);
            if (Tunnels.validSnapshot(frame)) {
                tunnels = frame.tunnels;
                available = true;
                errorText = "";
                freshSnapshot = true;
                if (!inFlight)
                    deadline.stop();
                reconcileFailure();
            } else if (Tunnels.validReply(frame)) {
                if (frame.id !== inFlight?.id)
                    return;
                if (!freshSnapshot)
                    throw new Error("Missing tunnel snapshot");
                const confirmedChange = frame.ok && confirmed(inFlight, observed(inFlight));
                finish(confirmedChange ? "" : frame.error || qsTr("Tunnel change was not confirmed. Check its current state."));
            } else {
                throw new Error("Invalid tunnel frame");
            }
        } catch (_) {
            stopWorker(qsTr("Invalid tunnel controller response."));
        }
    }
    function startWorker() {
        accepting = true;
        deadline.restart();
        worker.running = true;
    }
    function stopWorker(reason) {
        console.warn("harmony-panel tunnels:", reason);
        accepting = false;
        available = false;
        errorText = reason;
        if (inFlight)
            finish(qsTr("Tunnel change was interrupted. Check its current state before retrying."));
        deadline.stop();
        freshSnapshot = false;
        if (worker.running)
            worker.signal(9);
        else
            retry.restart();
    }
    Component.onCompleted: startWorker()

    Process {
        id: worker
        objectName: "tunnelsController"
        command: ["/usr/bin/python3", "-B", root.helperPath]
        stdinEnabled: true
        onRunningChanged: if (!running) {
            if (root.accepting)
                root.stopWorker(qsTr("Tunnel controller stopped."));
            else
                retry.restart();
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel tunnels:", line.slice(0, 1024))
        }
    }
    Timer {
        id: deadline
        interval: root.actionBusy ? 90000 : 5000
        onTriggered: root.stopWorker(root.actionBusy ? qsTr("Tunnel change timed out.") : qsTr("Tunnel status timed out."))
    }
    Timer {
        id: retry
        interval: 5000
        onTriggered: root.startWorker()
    }
}
