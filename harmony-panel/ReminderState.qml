import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property string helperPath: Quickshell.shellPath("reminder_menu.py")
    property string errorText: ""
    property string successText: ""
    property bool pending: false
    property bool started: false
    property string currentAction: ""
    readonly property bool busy: pending || action.running

    signal actionFinished(bool success)

    function activate(id, minutes, message, confirmed = false) {
        if (busy || !["reminder.create", "reminder.list", "reminder.clear"].includes(id))
            return false;

        if (id === "reminder.clear" && !confirmed)
            return false;

        errorText = "";
        successText = "";
        currentAction = id;
        pending = true;
        started = false;
        action.command = ["python3", "-B", helperPath, "run", id].concat(id === "reminder.create" ? [minutes, message] : []);
        action.running = true;
        return true;
    }

    Process {
        id: action

        onStarted: root.started = true
        onRunningChanged: {
            if (!running && root.pending && !root.started) {
                root.pending = false;
                root.errorText = "Could not start reminder action.";
                console.error("harmony-panel reminder: failed to start helper");
                root.actionFinished(false);
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            root.pending = false;
            const success = code === 0 && status === 0;
            if (success) {
                root.successText = root.currentAction === "reminder.create" ? "Reminder set." : root.currentAction === "reminder.clear" ? "Reminders cleared." : "Upcoming reminders sent to notifications.";
            } else {
                if (!root.errorText)
                    root.errorText = root.currentAction === "reminder.list" ? "Could not show upcoming reminders." : "Reminder change not confirmed. Check pending reminders before retrying.";

                console.error("harmony-panel reminder: helper exited", root.currentAction, code, status);
            }
            root.actionFinished(success);
        }

        // qmllint enable signal-handler-parameters
        stdout: SplitParser {
            onRead: line => {}
        }

        stderr: SplitParser {
            onRead: line => {
                console.error(line);
            }
        }
    }
}
