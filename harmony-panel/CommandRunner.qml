import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property string operation: "panel action"
    property int timeoutSeconds: 10
    property string errorText: ""
    property string failure: ""
    property bool attempted: false
    property bool started: false
    signal finished(bool success)

    function run(command) {
        if (process.running) {
            errorText = "That action is already running.";
            return;
        }
        errorText = "";
        failure = "";
        attempted = true;
        started = false;
        // Launch helpers detach their interactive applications via setsid/uwsm.
        // Bound the launch/focus stage, not the lifetime of those applications.
        process.command = ["timeout", "--kill-after=1s", String(timeoutSeconds) + "s"].concat(command);
        process.running = true;
    }

    Process {
        id: process
        onStarted: root.started = true
        onRunningChanged: {
            if (!running && root.attempted && !root.started) {
                root.attempted = false;
                root.errorText = "Could not start " + root.operation + ".";
                root.failure = "start";
                console.error("harmony-panel: action failed to start:", root.operation);
                root.finished(false);
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel", root.operation + ":", line)
        }
        stdout: SplitParser {
            // Drain launcher/focus output so successful helpers cannot hit SIGPIPE.
            onRead: line => {}
        }
        // Quickshell's metadata omits QProcess::ExitStatus.
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            root.attempted = false;
            if (exitCode !== 0 || exitStatus !== 0) {
                root.errorText = "Could not complete " + root.operation + ".";
                root.failure = "exit";
                console.error("harmony-panel: action failed:", root.operation, exitCode, exitStatus);
            }
            root.finished(exitCode === 0 && exitStatus === 0);
        }
        // qmllint enable signal-handler-parameters
    }
}
