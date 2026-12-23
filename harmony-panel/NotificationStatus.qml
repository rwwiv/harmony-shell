import QtQuick
import Quickshell
import Quickshell.Io

// The panel keeps paint warm. Only an open history requests action tokens.
Scope {
    id: root
    property bool active: true
    property string servicePath: Quickshell.shellPath("notifications.qml")
    property bool ready: false
    property bool disconnected: false
    property int unseen: 0
    property bool historyOpen: false
    property int historyRevision: -1
    property bool historyAcknowledged: false
    readonly property bool historyAvailable: ready && historyRevision >= 0
    readonly property alias history: historyModel
    signal historyRequested(string screenName, bool keyboard)
    NotificationHistory {
        id: historyModel
        bridge: root
    }
    readonly property alias dndState: dnd
    property string contextJson: '{"hosts":[],"captureActive":false,"exclusiveActive":false,"popupOwner":false,"historyOpen":false}'
    property string epoch: ""
    property int revision: -1
    property bool subscribed: false
    property bool stopping: false
    property int retryMs: 250
    property string token: String(Quickshell.processId) + ":" + Date.now()
    property int serial: 0
    property string pendingContext: ""
    property string acknowledgedContext: ""
    property int acknowledgedOpening: -1
    readonly property bool contextSynced: ready && acknowledgedContext === contextJson
        && (!historyOpen || acknowledgedOpening === historyModel.generation)
    property var queued: []
    property var current: null
    property string commandReply: ""
    property string queryReply: ""

    function ipc(target, method, args) {
        return ["timeout", "--foreground", "--kill-after=1s", "2s", "quickshell", "ipc", "--path", servicePath, "--any-display", "call", "--", target, method].concat(args);
    }
    function applyStatus(text, fromSignal) {
        if (text.length > 8192)
            return false;
        let value;
        try {
            value = JSON.parse(text);
        } catch (error) {
            return false;
        }
        if (value?.historyRequest === true) {
            if (fromSignal && ready && value.token === token && value.epoch === epoch && typeof value.screenName === "string" && typeof value.keyboard === "boolean")
                historyRequested(value.screenName, value.keyboard);
            return true;
        }
        if (!value || typeof value.epoch !== "string" || !Number.isInteger(value.revision) || typeof value.ready !== "boolean" || !Number.isInteger(value.unseen) || value.unseen < 0 || !value.dnd)
            return false;
        if (epoch === value.epoch && value.revision < revision)
            return true;
        if (!fromSignal && subscribed && epoch && epoch !== value.epoch)
            return true;
        if (epoch && epoch !== value.epoch) {
            acknowledgedContext = "";
            historyRevision = -1;
        }
        epoch = value.epoch;
        revision = value.revision;
        if (fromSignal) {
            subscribed = true;
            sync.stop();
            syncDeadline.stop();
        }
        ready = subscribed && value.ready;
        if (subscribed)
            disconnected = !ready && value.ownerObserved !== false;
        unseen = ready ? value.unseen : 0;
        historyAcknowledged = ready && value.historyMapped === true;
        historyRevision = Number.isInteger(value.historyRevision) ? value.historyRevision : -1;
        dnd.serviceError = value.dnd.errorText || "";
        for (const key of ["enabled", "shown", "loaded", "busy", "actionError", "soundSyncFailed"])
            if (value.dnd[key] !== undefined)
                dnd[key] = value.dnd[key];
        retryMs = 250;
        if (ready && !contextSynced)
            Qt.callLater(queueContext);
        return true;
    }
    function unavailable() {
        disconnected = true;
        if (queued.length)
            console.warn("harmony-shell notifications: discarded queued commands after service disconnect count=" + queued.length);
        ready = false;
        historyAcknowledged = false;
        unseen = 0;
        historyRevision = -1;
        subscribed = false;
        epoch = "";
        revision = -1;
        acknowledgedContext = "";
        pendingContext = "";
        queued = [];
        dnd.enabled = null;
        dnd.shown = null;
        dnd.commandError = "";
        dnd.serviceError = "Notification service unavailable.";
        sync.stop();
        syncDeadline.stop();
        if (active && !stopping && !reconnect.running) {
            reconnect.interval = retryMs;
            reconnect.start();
            retryMs = Math.min(8000, retryMs * 2);
        }
    }
    function rejectStream() {
        console.warn("harmony-shell notifications: status subscription failed");
        listener.running = false;
        unavailable();
    }
    function queueContext() {
        if (!active || !ready)
            return;
        pendingContext = contextJson;
        Qt.callLater(flush);
    }
    function flush() {
        if (!active || !ready || ipcProcess.running)
            return;
        if (pendingContext) {
            const facts = JSON.parse(pendingContext);
            const text = pendingContext;
            const opening = facts.historyOpen ? historyModel.generation : -1;
            pendingContext = "";
            serial++;
            current = {
                target: "notifications",
                method: "context",
                context: text,
                opening: opening,
                epoch: epoch,
                args: [JSON.stringify(Object.assign({}, facts, {
                        historyOpening: opening,
                        historyMappedRevision: facts.historyMapped ? historyModel.mappedRevision : -1,
                        epoch: epoch,
                        token: token,
                        serial: serial
                    }))]
            };
        } else if (queued.length) {
            current = queued[0];
            queued = queued.slice(1);
        } else {
            return;
        }
        commandReply = "";
        ipcProcess.command = ipc(current.target, current.method, current.args);
        ipcProcess.running = true;
    }
    function request(target, method, args, historyOperation = null) {
        if (!active || !ready || queued.length >= 16)
            return false;
        queued = queued.concat([
            {
                target: target,
                method: method,
                args: args,
                history: historyOperation
            }
        ]);
        Qt.callLater(flush);
        return true;
    }
    function queryStatus() {
        if (active && !query.running) {
            queryReply = "";
            query.running = true;
        }
    }
    function completed(code, status) {
        const operation = current;
        current = null;
        const success = code === 0 && status === 0 && commandReply === "true";
        if (operation?.context !== undefined) {
            acknowledgedOpening = operation.opening;
            acknowledgedContext = success && ready && operation.epoch === epoch ? operation.context : "";
        }
        if (operation?.target === "dnd")
            dnd.commandError = success ? "" : "Could not change Do not disturb.";
        if (operation?.history)
            historyModel.completed(operation, success);
        if (!success) {
            console.warn("harmony-shell notifications: IPC failed operation=" + (operation?.method || "unknown") + " exit=" + code);
        }
        Qt.callLater(flush);
    }

    onContextJsonChanged: Qt.callLater(queueContext)
    onActiveChanged: {
        if (active) {
            listener.running = true;
        } else {
            reconnect.stop();
            listener.running = false;
            query.running = false;
            ipcProcess.running = false;
            unavailable();
        }
    }
    Component.onCompleted: if (active)
        listener.running = true
    Component.onDestruction: stopping = true
    QtObject {
        id: dnd
        property var enabled: null
        property var shown: null
        property bool loaded: false
        property bool busy: false
        readonly property bool actionBusy: busy || ipcProcess.running && root.current?.target === "dnd" || root.queued.some(operation => operation.target === "dnd")
        property bool ownChange: false
        property bool soundSyncFailed: false
        property string actionError: ""
        property string serviceError: ""
        property string commandError: ""
        readonly property string errorText: serviceError || commandError
        function setEnabled(value) {
            const accepted = typeof value === "boolean" && root.request("dnd", "set", [String(value)]);
            commandError = accepted ? "" : "Could not change Do not disturb.";
            return accepted;
        }
        function refresh(toggle) {
            return toggle && typeof shown === "boolean" ? setEnabled(!shown) : false;
        }
    }
    Process {
        id: listener
        command: ["quickshell", "ipc", "--path", root.servicePath, "--any-display", "listen", "notifications", "statusChanged"]
        onStarted: {
            root.subscribed = false;
            sync.start();
            syncDeadline.start();
            root.queryStatus();
        }
        stdout: SplitParser {
            onRead: line => {
                if (!root.applyStatus(line, true))
                    root.rejectStream();
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-shell notifications: subscription", line.slice(0, 512))
        }
        onRunningChanged: if (!running && !root.stopping)
            root.unavailable()
    }
    Process {
        id: query
        command: root.ipc("notifications", "status", [])
        stdout: SplitParser {
            onRead: line => root.queryReply = line
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-shell notifications: status query", line.slice(0, 512))
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            if (code === 0 && status === 0 && root.queryReply)
                root.applyStatus(root.queryReply, false);
        }
        // qmllint enable signal-handler-parameters
    }
    Process {
        id: ipcProcess
        stdout: SplitParser {
            onRead: line => root.commandReply = line.trim()
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-shell notifications: command", line.slice(0, 512))
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => root.completed(code, status)
        // qmllint enable signal-handler-parameters
        onRunningChanged: if (!running && root.current)
            Qt.callLater(() => {
                if (root.current && !ipcProcess.running)
                    root.completed(-1, 1);
            })
    }
    Timer {
        id: reconnect
        onTriggered: listener.running = true
    }
    Timer {
        id: sync
        interval: 200
        repeat: true
        onTriggered: root.queryStatus()
    }
    Timer {
        id: syncDeadline
        interval: 3000
        onTriggered: root.rejectStream()
    }
    Timer {
        interval: 2000
        running: root.ready
        repeat: true
        onTriggered: root.queueContext()
    }
}
