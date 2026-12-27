import QtQuick
import Quickshell
import Quickshell.Io
import "components/ActionCatalogue.js" as Catalogue
import "Session.js" as Session

Scope {
    id: root
    property string actionError: ""
    readonly property string errorText: actionError
    property bool actionPending: false
    readonly property bool busy: actionPending
    property bool active: true
    property bool listenerReady: false
    readonly property int listenerPid: worker.processId || 0
    property int requestId: 0
    property int workerTimeoutMs: 17000
    property bool surfaceOpen: false
    property bool dropdownOpen: false
    property bool unsupportedSleep: false
    property bool omitSleep: false
    property string actionId: ""
    property string reasonCode: ""
    property string reasonDetail: ""
    property var notices: []
    readonly property var entries: Catalogue.all().filter(entry => entry.category === "Session")
    // Present expected session capabilities immediately. The execution boundary
    // checks the executable and suspend capability only when selected.
    readonly property var context: ({
            commands: entries.reduce((commands, entry) => {
                if (entry.execution.kind === "command")
                    commands[entry.execution.argv[0]] = true;
                return commands;
            }, {}),
            handlers: {"session.lock": true},
            features: {
                "UWSM session": Quickshell.env("HARMONY_UWSM_ACTIVE") === "1",
                suspend: true
            }
        })
    readonly property var rows: entries.filter(entry => !omitSleep || entry.id !== "session.suspend").map(entry => Catalogue.describe(entry.id, context))
    property string helperPath: Quickshell.shellPath("session_menu.py")
    property string actionLabel: "Session action"
    signal actionFinished(bool success)

    function refresh() {
        actionError = "";
        omitSleep = unsupportedSleep;
    }

    function dismiss() {
        actionError = "";
    }

    function failed(code, detail) {
        unsupportedSleep = Session.learnUnsupported(unsupportedSleep, actionId, code);
        if ((surfaceOpen || dropdownOpen) && (actionId === "session.lock" || actionId === "session.suspend")) {
            actionError = Session.failure(actionId, code, detail);
        } else {
            notices = notices.concat([Session.notice(actionLabel, code, detail)]);
            sendNotice();
        }
    }

    function sendNotice() {
        if (notice.running || !notices.length)
            return;
        notice.command = notices[0];
        notices = notices.slice(1);
        notice.launchStarted = false;
        notice.running = true;
    }

    function activate(id, confirmed) {
        if (busy || !entries.some(entry => entry.id === id))
            return false;
        const plan = Catalogue.prepare(id, context, confirmed);
        if (!plan.ok) {
            actionError = plan.message;
            return false;
        }
        if (!active || !listenerReady || !worker.running) {
            actionError = "Session listener is unavailable.";
            return false;
        }
        actionError = "";
        actionId = id;
        reasonCode = "";
        reasonDetail = "";
        actionLabel = entries.find(entry => entry.id === id).label;
        actionPending = true;
        // Leave clock-resolution headroom below the listener's 2 s admission cap.
        worker.write(JSON.stringify({version: 1, id: ++requestId, action: id,
            confirmed: confirmed === true, deadline: Date.now() + 1500}) + "\n");
        watchdog.restart();
        return true;
    }

    function finish(success, code, detail) {
        if (!actionPending)
            return;
        actionPending = false;
        reasonCode = code;
        reasonDetail = detail;
        if (!success) {
            failed(code, detail);
            console.error("harmony-panel session: action=" + actionId + " code=" + code + " detail=" + detail);
        }
        actionFinished(success);
    }

    function invalidate(detail, code = "") {
        listenerReady = false;
        watchdog.stop();
        finish(false, code, detail);
        console.error("harmony-panel session: " + detail);
        worker.running = false;
    }

    function receive(line) {
        if (!active || !worker.running)
            return;
        let value;
        try {
            if (line.length > 2048)
                throw new Error("Oversized session reply");
            value = JSON.parse(line);
        } catch (error) {
            invalidate("Invalid session listener reply.");
            return;
        }
        if (!value || value.version !== 1) {
            invalidate("Invalid session listener version.");
            return;
        }
        if (!listenerReady && value.ready === true && !actionPending) {
            listenerReady = true;
            watchdog.stop();
            return;
        }
        if (!listenerReady || !actionPending || value.id !== requestId || typeof value.ok !== "boolean"
                || (!value.ok && (typeof value.code !== "string" || typeof value.detail !== "string"))) {
            invalidate("Stale or invalid session listener reply.");
            return;
        }
        watchdog.stop();
        finish(value.ok, value.code || "", value.detail || "");
    }

    onActiveChanged: {
        retry.stop();
        if (!active) {
            listenerReady = false;
            watchdog.stop();
            finish(false, "exit", "Session listener stopped.");
        }
        worker.running = active;
    }

    Process {
        id: worker
        command: ["/usr/bin/python3", "-B", root.helperPath, "--serve"]
        stdinEnabled: true
        running: root.active
        onStarted: watchdog.restart()
        onRunningChanged: if (!running) {
            root.listenerReady = false;
            watchdog.stop();
            root.finish(false, "", "Session listener stopped before completion.");
            if (root.active)
                retry.restart();
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => {
                console.error("harmony-panel session listener:", line.slice(0, 512));
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            if (root.active)
                console.error("harmony-panel session: listener exited", code, status);
        }
        // qmllint enable signal-handler-parameters
    }
    Timer {
        id: watchdog
        interval: root.listenerReady ? root.workerTimeoutMs : 2000
        onTriggered: root.invalidate(root.actionPending ? "Session action deadline exceeded." : "Session listener readiness deadline exceeded.", "timeout")
    }
    Timer {
        id: retry
        interval: 1000
        onTriggered: if (root.active)
            worker.running = true
    }
    Process {
        id: notice
        onRunningChanged: if (!running) {
            if (!launchStarted)
                console.error("harmony-panel session: notification failed to start");
            Qt.callLater(root.sendNotice);
        }
        property bool launchStarted: false
        onStarted: launchStarted = true
        stderr: SplitParser {
            onRead: line => console.error("harmony-panel session notification:", line)
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            if (code !== 0 || status !== 0)
                console.error("harmony-panel session: notification exited", code, status);
        }
        // qmllint enable signal-handler-parameters
    }
}
