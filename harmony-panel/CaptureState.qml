import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property string errorText: ""
    property string failure: ""
    property bool pending: false
    property bool started: false
    property bool launchPending: false
    readonly property bool busy: pending || action.running
    property string helperPath: Quickshell.shellPath("capture_menu.py")

    signal actionFinished(bool success)

    function activate(mode, desktop, microphone) {
        if (busy || !["screenshot", "record", "text", "color"].includes(mode))
            return false;

        errorText = "";
        failure = "";
        pending = true;
        started = false;
        action.command = ["python3", "-B", helperPath, "run", mode, desktop ? "true" : "false", microphone ? "true" : "false"];
        action.running = true;
        return true;
    }

    Process {
        // qmllint enable signal-handler-parameters

        id: action

        onStarted: root.started = true
        onRunningChanged: {
            if (!running && root.pending && !root.started) {
                root.pending = false;
                root.errorText = "Could not start capture helper.";
                root.failure = "failed";
                console.error("harmony-panel capture: failed to start helper");
                root.actionFinished(false);
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            root.pending = false;
            const success = code === 0 && status === 0;
            root.failure = success ? "" : code === 3 ? "noText" : "failed";
            if (!success) {
                if (!root.errorText)
                    root.errorText = "Capture cancelled or failed; see panel logs.";

                console.error("harmony-panel capture: helper exited", code, status);
            }
            root.actionFinished(success);
        }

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
