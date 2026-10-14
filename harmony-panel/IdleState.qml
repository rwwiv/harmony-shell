import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root
    property QtObject inhibitorWindow: null
    property string intentHelper: "idle_intent.py"
    property int persistenceTimeoutMs: 3000
    property bool loaded: false
    property bool pending: false
    property bool expired: false
    property string operation: "load"
    property bool desired: false
    property var queuedDesired: null
    property var response: null
    property string persistenceError: ""
    readonly property var enabled: persisted.initialized ? persisted.enabled : null
    readonly property bool actionBusy: pending && operation === "load" && !persisted.initialized
    readonly property bool daemonStopped: daemon.enabled === true
    readonly property string errorText: persistenceError || daemon.errorText || (persisted.enabled && Quickshell.screens.length === 0 ? "No screen available for the idle inhibitor." : "")
    onDaemonStoppedChanged: if (daemonStopped)
        console.warn("harmony-panel: idle inhibition", "hypridle is stopped; lock and sleep won't run")
    onErrorTextChanged: {
        if (errorText)
            console.warn("harmony-panel: idle inhibition", errorText);
    }

    function begin(action, value) {
        if (pending)
            return;
        operation = action;
        desired = value;
        response = null;
        expired = false;
        persistenceError = "";
        pending = true;
        process.running = true;
        deadline.restart();
    }
    function setEnabled(value) {
        if (typeof value !== "boolean" || !loaded || !persisted.initialized)
            return;
        persisted.enabled = value;
        if (pending)
            queuedDesired = value;
        else {
            queuedDesired = null;
            begin("save", value);
        }
    }
    function flushQueued() {
        if (pending || queuedDesired === null)
            return;
        const value = queuedDesired;
        queuedDesired = null;
        begin("save", value);
    }
    function persistenceFailed(message) {
        if (operation === "save")
            console.warn("harmony-panel keep_awake_intent", "operation=save", message);
        else
            persistenceError = message;
    }
    function refresh(toggle) {
        if (!pending && !loaded)
            begin("load", false);
        else if (toggle && enabled !== null)
            setEnabled(!enabled);
    }
    Component.onCompleted: begin("load", false)

    PersistentProperties {
        id: persisted
        reloadableId: "harmonyIdleInhibitor"
        property bool initialized: false
        property bool enabled: false
    }

    Process {
        id: process
        command: ["python3", "-B", Quickshell.shellPath(root.intentHelper), root.operation].concat(root.operation === "save" ? [root.desired ? "true" : "false"] : [])
        stdout: SplitParser {
            onRead: line => {
                if (root.expired)
                    return;
                try {
                    const value = JSON.parse(line);
                    if (root.response !== null || value.version !== 1 || typeof value.ok !== "boolean" || (value.ok && (typeof value.enabled !== "boolean" || typeof value.found !== "boolean")) || (!value.ok && typeof value.error !== "string"))
                        throw new Error("Invalid response");
                    root.response = value;
                } catch (error) {
                    root.expired = true;
                    root.persistenceFailed("Invalid Keep awake persistence response.");
                    process.signal(9);
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel keep_awake_intent", line.slice(0, 1024))
        }
        // Installed Quickshell metadata omits QProcess::ExitStatus's enum declaration.
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            deadline.stop();
            root.pending = false;
            Qt.callLater(root.flushQueued);
            if (root.expired)
                return;
            const value = root.response;
            if (exitCode !== 0 || exitStatus !== 0 || !value || !value.ok) {
                root.persistenceFailed(value && value.error ? value.error : "Keep awake intent could not be " + (root.operation === "load" ? "loaded." : "saved."));
                return;
            }
            if (root.operation === "save" && (!value.found || value.enabled !== root.desired)) {
                root.persistenceFailed("Keep awake intent write was not confirmed.");
                return;
            }
            root.loaded = true;
            if (root.operation === "save")
                return; // A completed write must never replace a newer live choice.
            if (persisted.initialized) {
                // Reloads retain live intent even if the previous save was unfinished.
                if (!value.found || value.enabled !== persisted.enabled)
                    root.begin("save", persisted.enabled);
                return;
            }
            persisted.enabled = value.enabled;
            persisted.initialized = true;
        }
        // qmllint enable signal-handler-parameters
    }
    Timer {
        id: deadline
        interval: root.persistenceTimeoutMs
        onTriggered: {
            root.expired = true;
            root.persistenceFailed("Keep awake persistence timed out; saved intent is unknown.");
            if (root.operation === "load")
                root.loaded = false;
            if (process.running)
                process.signal(9);
            else {
                root.pending = false;
                root.flushQueued();
            }
        }
    }

    // Observe only. Never stop/start hypridle or infer saved intent from its state.
    ToggleState {
        id: daemon
        kind: "idle"
        operation: "Idle daemon"
    }
    IdleInhibitor {
        enabled: persisted.enabled
        window: root.inhibitorWindow
    }
}
