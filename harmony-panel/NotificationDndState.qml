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
    property int requestId: 0
    property bool workerReady: false
    property bool workerInvalid: false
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
        requestId++;
        busy = true;
        requestDeadline.restart();
        if (workerReady)
            sendMetadata();
    }
    function sendMetadata() {
        const request = {version: 1, id: requestId, op: operation};
        if (operation === "set")
            request.enabled = sentDesired;
        metadata.write(JSON.stringify(request) + "\n");
    }
    function finish(error, value) {
        if (!busy)
            return;
        requestDeadline.stop();
        busy = false;
        if (error) {
            console.warn("harmony-panel dnd: metadata " + operation + " failed: id=" + requestId, error);
            if (operation === "set")
                actionError = "PipeWire DND metadata sync failed.";
        } else if (operation === "get") {
            // A late seed must not overwrite an explicit choice.
            if (queuedDesired === null) {
                savingSeed = true;
                sentDesired = value;
                stateFile.setText(sentDesired ? "1" : "0");
            }
        } else {
            actionError = "";
        }
        loaded = true;
        Qt.callLater(flush);
    }
    function invalidateWorker(reason) {
        workerReady = false;
        workerInvalid = true;
        startupDeadline.stop();
        if (busy)
            finish(reason, false);
        else
            console.warn("harmony-panel dnd: " + reason);
        if (metadata.running)
            metadata.signal(9); // The worker's pw-metadata child dies with it.
    }
    function receive(line) {
        if (workerInvalid)
            return;
        try {
            if (line.length > 4096)
                throw new Error("Oversized metadata response");
            const reply = JSON.parse(line);
            if (!reply || reply.version !== 1)
                throw new Error("Invalid metadata protocol version");
            if (!workerReady) {
                if (reply.type !== "ready")
                    throw new Error("Missing metadata worker readiness");
                startupDeadline.stop();
                workerReady = true;
                if (busy)
                    sendMetadata();
                return;
            }
            if (!busy || reply.id !== requestId || reply.op !== operation || typeof reply.ok !== "boolean"
                    || (reply.ok && operation === "get" && typeof reply.enabled !== "boolean")
                    || (!reply.ok && (typeof reply.error !== "string" || !reply.error)))
                throw new Error("Unexpected metadata response");
            finish(reply.ok ? "" : reply.error, reply.enabled);
        } catch (error) {
            invalidateWorker(String(error));
        }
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
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/harmony/dnd"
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
        command: ["python3", "-B", root.helperPath, "dnd-metadata", "--serve"]
        stdinEnabled: true
        running: true
        onStarted: {
            root.workerInvalid = false;
            startupDeadline.restart();
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel dnd: metadata worker:", line.slice(0, 1024))
        }
        onRunningChanged: if (!running) {
            startupDeadline.stop();
            root.workerReady = false;
            if (!root.workerInvalid && root.busy)
                root.finish("Metadata worker stopped before replying", false);
            else if (!root.workerInvalid)
                console.warn("harmony-panel dnd: metadata worker stopped");
            root.workerInvalid = true;
            retry.restart();
        }
    }
    Timer {
        id: startupDeadline
        interval: 2000
        onTriggered: root.invalidateWorker("Metadata worker readiness deadline exceeded")
    }
    Timer {
        id: requestDeadline
        interval: 5000
        onTriggered: root.invalidateWorker("Metadata request deadline exceeded")
    }
    Timer {
        id: retry
        interval: 1000
        onTriggered: metadata.running = true
    }
}
