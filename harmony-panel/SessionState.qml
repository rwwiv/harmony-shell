import QtQuick
import Quickshell
import Quickshell.Io
import "components/ActionCatalogue.js" as Catalogue

Scope {
    id: root
    property string actionError: ""
    readonly property string errorText: actionError
    property bool actionPending: false
    readonly property bool busy: actionPending || action.running
    readonly property bool checking: false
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
    readonly property var rows: entries.map(entry => Catalogue.describe(entry.id, context))
    property string helperPath: Quickshell.shellPath("session_menu.py")
    property bool actionStarted: false
    property string actionLabel: "Session action"
    signal actionFinished(bool success)

    function refresh() {
        // Compatibility with callers; opening requires no subprocess or probe.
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
            root.actionError = root.actionLabel + " could not start.";
            console.error("harmony-panel session: action failed to start");
            root.actionFinished(false);
        }
        stdout: SplitParser {
            onRead: line => {}
        }
        stderr: SplitParser {
            onRead: line => {
                console.error(line);
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            root.actionPending = false;
            const success = code === 0 && status === 0;
            if (!success) {
                if (!root.actionError)
                    root.actionError = root.actionLabel + " could not be completed.";
                console.error("harmony-panel session: action exited", code, status);
            }
            root.actionFinished(success);
        }
        // qmllint enable signal-handler-parameters
    }
}
