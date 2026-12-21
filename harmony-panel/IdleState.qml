import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property string intentHelper: "idle_intent.py"
    property string helperDirectory: Quickshell.shellPath(".")
    property int persistenceTimeoutMs: 3000
    property int retryIntervalMs: 5000
    property bool listenerReady: false
    property bool loaded: false
    property var request: null
    property int requestId: 0
    property var queuedDesired: null
    property string persistenceError: ""
    property bool nativeIdle: false
    readonly property var enabled: persisted.initialized ? persisted.enabled : null
    readonly property bool actionBusy: !loaded || !persisted.initialized
    readonly property bool daemonStopped: legacyDaemon.item?.enabled === true
    readonly property string errorText: persistenceError || inhibition.errorText || (legacyDaemon.item?.errorText ?? "")
    onDaemonStoppedChanged: if (daemonStopped)
        console.warn("harmony-panel: idle inhibition", "hypridle is stopped; lock and sleep won't run")
    onErrorTextChanged: if (errorText)
        console.warn("harmony-panel: idle inhibition", errorText)

    function startListener() {
        deadline.restart();
        worker.running = true;
    }
    function send(operation, value) {
        if (!listenerReady || request !== null)
            return;
        const next = {version: 1, id: ++requestId, operation: operation};
        if (operation === "save")
            next.enabled = value;
        request = next;
        deadline.restart();
        worker.write(JSON.stringify(request) + "\n");
    }
    function setEnabled(value) {
        if (typeof value !== "boolean" || actionBusy)
            return;
        persisted.enabled = value;
        queuedDesired = value;
        flushQueued();
    }
    function flushQueued() {
        if (!listenerReady || request !== null || queuedDesired === null)
            return;
        const value = queuedDesired;
        queuedDesired = null;
        send("save", value);
    }
    function persistenceFailed(message) {
        const operation = request?.operation;
        if (operation === "save" || loaded)
            console.warn("harmony-panel keep_awake_intent", "operation=" + (operation || "startup"), message);
        else
            persistenceError = message;
    }
    function invalidate(message) {
        persistenceFailed(message);
        request = null;
        listenerReady = false;
        deadline.stop();
        worker.signal(9);
    }
    function receive(line) {
        if (!deadline.running)
            return;
        let value;
        try {
            if (line.length > 4096)
                throw new Error("Oversized reply");
            value = JSON.parse(line);
            if (!value || value.version !== 1)
                throw new Error("Invalid version");
            if (!listenerReady && value.ready === true) {
                listenerReady = true;
                send("load", false);
                return;
            }
            if (request === null || value.id !== request.id || typeof value.ok !== "boolean"
                    || (value.ok && (typeof value.enabled !== "boolean" || typeof value.found !== "boolean"))
                    || (!value.ok && typeof value.error !== "string"))
                throw new Error("Invalid reply");
        } catch (_) {
            invalidate("Invalid Keep awake persistence response.");
            return;
        }
        deadline.stop();
        if (!value.ok) {
            persistenceFailed(value.error);
        } else if (request.operation === "save") {
            if (!value.found || value.enabled !== request.enabled)
                persistenceFailed("Keep awake intent write was not confirmed.");
        } else {
            persistenceError = "";
            loaded = true;
            if (persisted.initialized) {
                // A reload or worker restart must not replace a newer live choice.
                queuedDesired = !value.found || value.enabled !== persisted.enabled ? persisted.enabled : null;
            } else {
                persisted.enabled = value.enabled;
                persisted.initialized = true;
            }
        }
        request = null;
        flushQueued();
    }
    function refresh(toggle) {
        if (!toggle && !loaded)
            send("load", false);
        else if (toggle && !actionBusy)
            setEnabled(!enabled);
    }
    IpcHandler {
        target: "idle"
        function toggleKeepAwake(): bool {
            if (root.actionBusy || !root.listenerReady)
                return false;
            root.refresh(true);
            return true;
        }
    }
    Component.onCompleted: startListener()

    PersistentProperties {
        id: persisted
        reloadableId: "harmonyIdleInhibitor"
        property bool initialized: false
        property bool enabled: false
    }

    Process {
        id: worker
        command: ["python3", "-B", root.helperDirectory + "/" + root.intentHelper, "--serve"]
        stdinEnabled: true
        onRunningChanged: if (!running) {
            if (deadline.running || root.listenerReady)
                root.persistenceFailed("Keep awake persistence listener stopped.");
            deadline.stop();
            root.request = null;
            root.listenerReady = false;
            retry.restart();
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel keep_awake_intent", line.slice(0, 512))
        }
    }
    Timer {
        id: deadline
        interval: root.persistenceTimeoutMs
        onTriggered: root.invalidate("Keep awake persistence timed out; saved intent is unknown.")
    }
    Timer {
        id: retry
        interval: root.retryIntervalMs
        onTriggered: root.startListener()
    }

    // Observe only. Never stop/start hypridle or infer saved intent from its state.
    Loader {
        id: legacyDaemon
        active: !root.nativeIdle
        sourceComponent: ToggleState {
            helperDirectory: root.helperDirectory
            kind: "idle"
            operation: "Idle daemon"
        }
    }
    IdleInhibition {
        id: inhibition
        helperDirectory: root.helperDirectory
        enabled: persisted.enabled
    }
}
