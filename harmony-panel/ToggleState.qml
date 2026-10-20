import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property string helperFile: "toggle_monitor.py"
    property string helperDirectory: Quickshell.shellPath(".")
    property string kind: "dnd"
    property string operation: "DND"
    property var enabled: null
    property string errorText: ""
    property string actionError: ""
    property bool soundSyncFailed: false
    property bool busy: false
    property bool received: false
    property bool started: false
    property bool toggling: false
    property bool failedGeneration: false
    property int requestId: 0
    property var queuedDesired: null
    property var desired: null
    property var sentDesired: null
    property bool ownChange: false
    property var shown: null
    readonly property bool pending: busy
    readonly property bool toggleQueued: queuedDesired !== null
    readonly property bool actionBusy: busy || toggleQueued

    function publishShown(owned) {
        // Scope ownership to the value event, not to the lifetime of a blend.
        ownChange = owned;
        shown = enabled === null ? null : busy ? desired : enabled;
        ownChange = false;
    }

    function setEnabled(desired) {
        if (typeof desired !== "boolean" || enabled === null || !started || failedGeneration)
            return;
        // Store intent, never an inversion deferred until a later readback.
        root.desired = desired;
        actionError = "";
        errorText = "";
        if (busy) {
            queuedDesired = desired;
            publishShown(true);
            return;
        }
        sentDesired = desired;
        busy = true;
        publishShown(true);
        toggling = true;
        process.write(JSON.stringify({
            enabled: desired,
            requestId: ++requestId
        }) + "\n");
    }
    function refresh(toggle) {
        if (toggle && shown !== null)
            setEnabled(!shown);
        // Existing popover refresh calls are harmless: observation is subscribed.
    }
    function fail() {
        enabled = null;
        soundSyncFailed = false;
        publishShown(false);
        errorText = operation + " status unavailable.";
    }
    function invalidateProcess() {
        failedGeneration = true;
        if (actionBusy && !actionError)
            actionError = operation + " change interrupted; state not confirmed.";
        queuedDesired = null;
        fail();
        // Keep ownership and busy state until actual exit. Never accept another
        // snapshot or replay queued intent from this ambiguous generation.
        process.signal(15); // SIGTERM
        terminateDeadline.restart();
    }
    Process {
        id: process
        objectName: "toggleProcess"
        command: ["python3", "-B", root.helperDirectory + "/" + root.helperFile, root.kind]
        stdinEnabled: true
        running: true
        onStarted: {
            root.failedGeneration = false;
            root.started = true;
        }
        onRunningChanged: {
            if (!running) {
                terminateDeadline.stop();
                if (root.actionBusy && !root.actionError)
                    root.actionError = root.operation + " change interrupted; state not confirmed.";
                root.started = false;
                root.busy = false;
                root.toggling = false;
                root.queuedDesired = null;
                root.fail();
                console.error("harmony-panel: toggle monitor stopped", root.operation);
                retry.restart();
            }
        }
        stdout: SplitParser {
            onRead: line => {
                if (root.failedGeneration)
                    return;
                try {
                    const value = JSON.parse(line);
                    if ((value.enabled !== null && typeof value.enabled !== "boolean") || typeof value.error !== "string" || typeof value.actionError !== "string" || typeof value.busy !== "boolean" || !Number.isInteger(value.requestId) || value.requestId < 0)
                        throw new Error("Invalid toggle status");
                    // A restarted observer cannot erase an interrupted action error.
                    const acknowledged = value.requestId === root.requestId;
                    const owned = root.toggling && acknowledged;
                    root.enabled = value.enabled;
                    const soundFailure = value.actionError.includes("PipeWire DND metadata sync failed.");
                    const actionFailure = value.actionError.replace("PipeWire DND metadata sync failed.", "").trim();
                    if (root.kind === "dnd" && value.enabled === true) {
                        if (soundFailure)
                            root.soundSyncFailed = true;
                        else if (root.toggling && acknowledged && !value.busy && !value.error && !value.actionError)
                            root.soundSyncFailed = false;
                    } else {
                        root.soundSyncFailed = false;
                    }
                    if ((root.toggling && acknowledged) || value.actionError)
                        root.actionError = !value.actionError ? "" : value.enabled === null ? root.operation + " change not confirmed." : root.kind === "dnd" && !actionFailure ? "" : "Could not turn " + root.operation + (root.sentDesired ? " on." : " off.");
                    root.errorText = value.error || value.enabled === null ? root.operation + " status unavailable." : root.actionError;
                    if (value.error)
                        console.error("harmony-panel: toggle status", root.operation, value.error);
                    if (value.actionError)
                        console.error("harmony-panel: toggle action", root.operation, value.actionError);
                    root.received = true;
                    const settled = !value.busy && (!root.toggling || acknowledged);
                    if (settled) {
                        root.toggling = false;
                        const desired = root.queuedDesired;
                        root.queuedDesired = null;
                        if (root.enabled !== null && desired !== null && desired !== root.enabled) {
                            // Keep the shown value stable across the replay boundary.
                            root.sentDesired = desired;
                            root.toggling = true;
                            process.write(JSON.stringify({
                                enabled: desired,
                                requestId: ++root.requestId
                            }) + "\n");
                        } else {
                            root.busy = false;
                        }
                    }
                    root.publishShown(owned);
                } catch (error) {
                    root.invalidateProcess();
                    console.error("harmony-panel: invalid toggle monitor response", root.operation, String(error));
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel", root.operation, line.slice(0, 1024))
        }
    }
    Timer {
        id: terminateDeadline
        interval: 1000
        onTriggered: {
            if (root.failedGeneration && process.running)
                process.signal(9); // SIGKILL after bounded graceful termination.
        }
    }
    Timer {
        id: retry
        interval: 5000
        onTriggered: process.running = true
    }
}
