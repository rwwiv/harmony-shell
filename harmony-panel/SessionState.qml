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
    readonly property bool busy: actionPending || action.running
    property bool surfaceOpen: false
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
                commands[entry.execution.argv[0]] = true;
                return commands;
            }, {}),
            features: {
                suspend: true
            }
        })
    readonly property var rows: entries.filter(entry => !omitSleep || entry.id !== "session.suspend").map(entry => Catalogue.describe(entry.id, context))
    property string helperPath: Quickshell.shellPath("session_menu.py")
    property bool actionStarted: false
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
        if (surfaceOpen && (actionId === "session.lock" || actionId === "session.suspend")) {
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
        actionError = "";
        actionId = id;
        reasonCode = "";
        reasonDetail = "";
        actionLabel = entries.find(entry => entry.id === id).label;
        actionStarted = false;
        actionPending = true;
        action.command = ["python3", "-B", helperPath, "run", JSON.stringify(plan.execution.argv), id === "session.suspend" ? "suspend" : ""];
        action.running = true;
        return true;
    }

    Process {
        id: action
        onStarted: root.actionStarted = true
        onRunningChanged: if (!running && root.actionPending && !root.actionStarted) {
            root.actionPending = false;
            root.failed("", "Session helper could not start.");
            console.error("harmony-panel session: action failed to start");
            root.actionFinished(false);
        }
        stdout: SplitParser {
            onRead: line => {}
        }
        stderr: SplitParser {
            onRead: line => {
                console.error(line);
                try {
                    const reason = JSON.parse(line);
                    if (typeof reason.code === "string" && typeof reason.detail === "string") {
                        root.reasonCode = reason.code;
                        root.reasonDetail = reason.detail;
                    }
                } catch (error) {
                    // Unstructured helper errors keep the generic failure line.
                }
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            root.actionPending = false;
            const success = code === 0 && status === 0;
            if (!success) {
                root.failed(root.reasonCode, root.reasonDetail);
                console.error("harmony-panel session: action exited", code, status);
            }
            root.actionFinished(success);
        }
        // qmllint enable signal-handler-parameters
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
