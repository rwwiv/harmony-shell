import QtQuick
import Quickshell
import Quickshell.Io
import "Vpn.js" as Vpn

Scope {
    id: root

    property var snapshot: null
    property bool actionBusy: false
    property bool available: false
    property bool failed: false
    property int requestId: 0
    property string statusError: ""
    property string statusCode: ""
    property string actionError: ""
    property var queued: ({})
    property var inFlight: null
    readonly property var shown: shownValue("enabled")
    readonly property string statusWord: !statusCode && pending("enabled") ? (shown ? "Connecting…" : "Disconnecting…") : Vpn.statusWord(snapshot, statusCode)
    readonly property bool disconnecting: !!inFlight && inFlight.action === "enabled" && !inFlight.value
    readonly property string errorText: actionError || statusError
    readonly property bool canToggle: available && !!snapshot && snapshot.canToggle && ["connected", "disconnected"].includes(snapshot.tailscale)
    readonly property string unavailableReason: errorText || (!snapshot ? Vpn.labels.unavailable : !snapshot.canToggle ? (["connected", "disconnected"].includes(snapshot.tailscale) ? "No configured Tailscale profile. Complete setup outside Harmony." : Vpn.view(snapshot).title) : "")
    readonly property var enabled: snapshot ? snapshot.tailscale === "connected" : null
    readonly property alias exitSelection: exitSelection
    property var processCommand: ["python3", "-B", Quickshell.shellPath("vpn_monitor.py")]

    VpnExitSelection {
        id: exitSelection
        snapshot: root.snapshot
        available: root.available
        busy: root.actionBusy
        blocked: root.disconnecting
        shownRouting: !root.available ? null : !!root.shownValue("exit-node")
        routePending: root.pending("exit-node")
        onRequested: (address, identity) => root.request("exit-node", address, identity)
    }

    function toggle() {
        if (canToggle)
            request("enabled", !shown);
    }

    function request(action, value, identity) {
        const intent = {
            action: action,
            value: value,
            identity: identity || "",
            profile: snapshot ? snapshot.profile : "",
            tailnet: snapshot ? snapshot.tailnet : ""
        };
        if (Vpn.requestError(snapshot, available, intent) || disconnecting && ["exit-node", "exit-node-allow-lan-access"].includes(action))
            return;

        if (actionBusy) {
            queued = Object.assign({}, queued, {
                [action]: intent
            });
            return;
        }
        dispatch(intent);
    }

    function pending(action) {
        return !!queued[action] || !!inFlight && inFlight.action === action;
    }

    function shownValue(action) {
        const intent = queued[action] || (inFlight && inFlight.action === action ? inFlight : null);
        return intent && action !== "switch" ? intent.value : Vpn.confirmedValue(snapshot, action);
    }

    function dispatch(intent) {
        inFlight = intent;
        actionBusy = true;
        actionError = "";
        process.write(JSON.stringify({
            "action": intent.action,
            "value": intent.value,
            "profile": intent.profile,
            "exitNodeId": intent.identity,
            "requestId": ++requestId
        }) + "\n");
        deadline.restart();
    }

    function drain(completed, failedAction) {
        // A successor settles independently, so discard failed replay before it leaves.
        const repeated = completed ? queued[completed.action] : null;
        if (failedAction && repeated && repeated.value === completed.value && repeated.identity === completed.identity && repeated.profile === completed.profile && repeated.tailnet === completed.tailnet) {
            const next = Object.assign({}, queued);
            delete next[completed.action];
            queued = next;
        }
        // Remove before dispatch: each newly accepted intent leaves at most once.
        while (!actionBusy && Object.keys(queued).length) {
            const action = Object.keys(queued)[0];
            const intent = queued[action];
            const next = Object.assign({}, queued);
            delete next[action];
            const code = Vpn.requestError(snapshot, available, intent);
            if (code) {
                queued = next;
                actionError = Vpn.labels[code];
                console.warn("harmony-panel Tailscale", "queue", action, code, requestId);
                continue;
            }
            if (intent.value === Vpn.confirmedValue(snapshot, action)) {
                queued = next;
                continue;
            }
            inFlight = intent;
            queued = next;
            dispatch(intent);
        }
    }

    function invalidate() {
        failed = true;
        available = false;
        statusError = Vpn.labels["invalid-response"];
        statusCode = "invalid-response";
        queued = ({});
        inFlight = null;
        process.signal(15);
        terminate.restart();
    }

    Process {
        id: process
        objectName: "vpnProcess"

        command: root.processCommand
        stdinEnabled: true
        running: true
        onStarted: root.failed = false
        onRunningChanged: {
            if (!running) {
                deadline.stop();
                terminate.stop();
                root.available = false;
                if (root.actionBusy)
                    root.actionError = "Tailscale change interrupted; check state before retrying";

                root.actionBusy = false;
                root.queued = ({});
                root.inFlight = null;
                root.statusError = Vpn.labels.unavailable;
                root.statusCode = "unavailable";
                console.warn("harmony-panel: Tailscale controller stopped");
                retry.restart();
            }
        }

        stdout: SplitParser {
            onRead: line => {
                if (root.failed)
                    return;

                try {
                    const value = JSON.parse(line);
                    if ((value.snapshot !== null && !Vpn.valid(value.snapshot)) || typeof value.error !== "string" || typeof value.actionError !== "string" || !Number.isInteger(value.requestId))
                        throw new Error("Invalid response");

                    if (value.snapshot) {
                        if (root.snapshot && root.snapshot.profile !== value.snapshot.profile)
                            root.actionError = "";

                        root.snapshot = value.snapshot;
                    }
                    root.available = !value.error && !!value.snapshot;
                    root.statusError = value.error ? Vpn.labels[value.error] || Vpn.labels.unavailable : "";
                    root.statusCode = value.error;
                    if (root.actionBusy && value.requestId === root.requestId) {
                        const completed = root.inFlight;
                        root.actionBusy = false;
                        root.inFlight = null;
                        deadline.stop();
                        root.actionError = value.actionError ? Vpn.labels[value.actionError] || Vpn.labels["command-failed"] : "";
                        root.drain(completed, !!value.actionError);
                    }
                } catch (error) {
                    console.error("harmony-panel: invalid Tailscale response");
                    root.invalidate();
                }
            }
        }

        stderr: SplitParser {
            onRead: line => {
                try {
                    const value = JSON.parse(line);
                    if (["poll", "action", "up", "down", "set", "switch"].includes(value.operation) && Object.prototype.hasOwnProperty.call(Vpn.labels, value.error)) {
                        const target = ["accept-dns", "accept-routes", "exit-node-allow-lan-access", "enabled", "switch", "exit-node"].includes(value.target) ? value.target : "";
                        console.warn("harmony-panel Tailscale", value.operation, target, value.error, Number.isInteger(value.requestId) ? value.requestId : 0);
                    } else {
                        console.warn("harmony-panel: Tailscale diagnostic unavailable");
                    }
                } catch (error) {
                    console.warn("harmony-panel: Tailscale diagnostic unavailable");
                }
            }
        }
    }

    Timer {
        id: deadline

        interval: 80000
        onTriggered: root.invalidate()
    }

    Timer {
        id: terminate

        interval: 1000
        onTriggered: {
            if (process.running)
                process.signal(9);
        }
    }

    Timer {
        id: retry

        interval: 5000
        onTriggered: process.running = true
    }
}
