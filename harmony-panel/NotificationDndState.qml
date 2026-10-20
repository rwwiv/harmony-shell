import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property string helperPath: Quickshell.shellPath("toggle_monitor.py")
    property bool enabled: false
    property bool shown: false
    property bool ownChange: false
    property bool loaded: false
    property bool busy: false
    property var queuedDesired: null
    property bool sentDesired: false
    property string actionError: ""
    property string errorText: ""
    readonly property bool soundSyncFailed: enabled && actionError !== ""
    readonly property bool actionBusy: busy
    property string operation: "get"
    property string lastStderr: ""
    property var response: null
    property bool invalidResponse: false
    property bool savingSeed: false

    function publish(value, owned) {
        ownChange = owned;
        enabled = value;
        shown = value;
        ownChange = false;
    }
    function startMetadata(action, value) {
        operation = action;
        sentDesired = value;
        lastStderr = "";
        response = null;
        invalidResponse = false;
        busy = true;
        metadata.running = true;
    }
    function finish(code, status) {
        if (!busy)
            return;
        busy = false;
        if (code !== 0 || status !== 0 || (operation === "get" && (!response || invalidResponse))) {
            console.warn("harmony-panel dnd: metadata " + operation + " failed: exit", code, lastStderr);
            if (operation === "set")
                actionError = "PipeWire DND metadata sync failed.";
        } else if (operation === "get") {
            // A late seed must not overwrite an explicit choice.
            if (queuedDesired === null) {
                savingSeed = true;
                sentDesired = response.enabled;
                stateFile.setText(sentDesired ? "1" : "0");
            }
        } else {
            actionError = "";
        }
        loaded = true;
        Qt.callLater(flush);
    }
    function flush() {
        if (busy || queuedDesired === null)
            return;
        const value = queuedDesired;
        queuedDesired = null;
        if (value !== sentDesired || operation !== "set")
            startMetadata("set", value);
    }
    function setEnabled(value) {
        if (typeof value !== "boolean")
            return false;
        if (stateFile.loaded && stateFile.text() === (value ? "1" : "0") && shown === value) {
            queuedDesired = busy ? value : null;
            return true;
        }
        savingSeed = false;
        sentFileValue = value;
        fileWritePending = true;
        stateFile.setText(value ? "1" : "0");
        return true;
    }
    property bool sentFileValue: false
    property bool fileWritePending: false
    function refresh(toggle) {
        if (toggle)
            return setEnabled(!shown);
        return false;
    }
    FileView {
        id: stateFile
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/harmony-panel/dnd"
        printErrors: false
        blockWrites: true
        onLoaded: {
            const text = stateFile.text().trim();
            if (text === "0" || text === "1") {
                root.publish(text === "1", false);
                root.loaded = true;
            } else {
                root.errorText = "DND status unavailable.";
                root.loaded = true;
                console.warn("harmony-panel dnd: invalid state file");
            }
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                root.startMetadata("get", false);
            else {
                root.errorText = "DND status unavailable.";
                root.loaded = true;
                console.warn("harmony-panel dnd: state read failed", FileViewError.toString(error));
            }
        }
        onSaved: {
            root.errorText = "";
            if (root.savingSeed) {
                root.savingSeed = false;
                root.publish(root.sentDesired, false);
            } else if (root.fileWritePending) {
                root.fileWritePending = false;
                root.publish(root.sentFileValue, true);
                if (root.busy)
                    root.queuedDesired = root.sentFileValue;
                else {
                    root.queuedDesired = null;
                    root.startMetadata("set", root.sentFileValue);
                }
            }
        }
        onSaveFailed: error => {
            const seeding = root.savingSeed;
            root.savingSeed = false;
            root.fileWritePending = false;
            root.errorText = seeding ? "DND status unavailable." : "Could not turn DND " + (root.sentFileValue ? "on." : "off.");
            console.warn("harmony-panel dnd: state write failed", FileViewError.toString(error));
        }
    }
    Process {
        id: metadata
        command: ["timeout", "--kill-after=1s", "5s", "python3", "-B", root.helperPath, "dnd-metadata", root.operation].concat(root.operation === "set" ? [root.sentDesired ? "true" : "false"] : [])
        stdout: SplitParser {
            onRead: line => {
                try {
                    const value = JSON.parse(line);
                    if (root.response !== null || typeof value.enabled !== "boolean")
                        throw new Error("Invalid metadata response");
                    root.response = value;
                } catch (error) {
                    root.invalidResponse = true;
                    root.lastStderr = String(error);
                }
            }
        }
        stderr: SplitParser {
            onRead: line => root.lastStderr = line.slice(0, 1024)
        }
        // The installed metadata references but does not define QProcess enums.
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => root.finish(code, status)
        onRunningChanged: {
            if (!running && root.busy) {
                root.lastStderr = root.lastStderr || "Process failed to start";
                root.finish(-1, 1);
            }
        }
        // qmllint enable signal-handler-parameters
    }
}
