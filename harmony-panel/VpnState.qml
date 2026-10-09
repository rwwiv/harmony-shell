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
    property string actionError: ""
    readonly property string errorText: actionError || statusError
    readonly property bool canToggle: available && !!snapshot && snapshot.canToggle && !actionBusy
    readonly property string unavailableReason: errorText || (!snapshot ? Vpn.labels.unavailable : !snapshot.canToggle ? (["connected", "disconnected"].includes(snapshot.tailscale) ? "No configured Tailscale profile. Complete setup outside Harmony." : Vpn.view(snapshot).title) : "")
    readonly property var enabled: snapshot ? snapshot.tailscale === "connected" : null
    readonly property alias exitSelection: exitSelection
    property var processCommand: ["python3", "-B", Quickshell.shellPath("vpn_monitor.py")]

    VpnExitSelection {
        id: exitSelection
        snapshot: root.snapshot
        available: root.available
        busy: root.actionBusy
        onRequested: (address, identity) => root.request("exit-node", address, identity)
    }

    function toggle() {
        if (canToggle)
            request("enabled", !enabled);
    }

    function request(action, value, identity) {
        if (!available || actionBusy || !snapshot || (!snapshot.profile && action !== "switch"))
            return;

        actionBusy = true;
        actionError = "";
        process.write(JSON.stringify({
            "action": action,
            "value": value,
            "profile": snapshot.profile,
            "exitNodeId": identity || "",
            "requestId": ++requestId
        }) + "\n");
        deadline.restart();
    }

    function invalidate() {
        failed = true;
        available = false;
        statusError = Vpn.labels["invalid-response"];
        process.signal(15);
        terminate.restart();
    }

    Process {
        id: process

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
                root.statusError = Vpn.labels.unavailable;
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
                    if (root.actionBusy && value.requestId === root.requestId) {
                        root.actionBusy = false;
                        deadline.stop();
                        root.actionError = value.actionError ? Vpn.labels[value.actionError] || Vpn.labels["command-failed"] : "";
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
