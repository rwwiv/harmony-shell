import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property string helperPath: Quickshell.shellPath("recording_status.py")

    property var active: null
    property bool lastKnownActive: false
    property string statusError: ""
    property bool received: false
    readonly property string errorText: statusError || stopAction.errorText
    readonly property bool indicatorVisible: active === true || (active === null && lastKnownActive)
    readonly property bool stopBusy: stopAction.attempted
    readonly property bool actionBusy: stopBusy
    // Liveness is not elapsed video time. Until the recorder publishes a verified
    // recording clock, the Controls readout must remain unavailable.
    readonly property var elapsedSeconds: null

    function accept(value) {
        if ((value.active !== null && typeof value.active !== "boolean") || typeof value.error !== "string")
            throw new Error("Invalid recording status");

        active = value.active;
        if (active !== null)
            lastKnownActive = active;

        statusError = value.error || active === null ? "Recording status unavailable." : "";
        if (value.error)
            console.error("harmony-panel: recording status", value.error);

    }

    function fail() {
        active = null;
        statusError = "Recording status unavailable.";
    }

    function stop() {
        if (active === true && !stopBusy)
            stopAction.run(["pkill", "--signal", "SIGINT", "--uid", Quickshell.env("USER") || Quickshell.env("LOGNAME"), "--full", "^([^[:space:]]*/)?gpu-screen-recorder([[:space:]]|$)"]);

    }

    CommandRunner {
        id: stopAction

        operation: "stop recording"
        // Submit a graceful stop request; the observer tracks process exit.
        timeoutSeconds: 3
    }

    Process {

        id: process

        command: ["timeout", "--kill-after=1s", "4s", "python3", "-B", root.helperPath]
        running: true
        onRunningChanged: {
            if (!running && !root.received) {
                root.fail();
                console.error("harmony-panel: recording observer produced no status");
            }
        }
        // Quickshell's metadata omits QProcess::ExitStatus.
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 || exitStatus !== 0) {
                root.fail();
                console.error("harmony-panel: recording observer failed", exitCode, exitStatus);
            }
        }
        // qmllint enable signal-handler-parameters

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.accept(JSON.parse(text));
                    root.received = true;
                } catch (error) {
                    root.fail();
                    console.error("harmony-panel: invalid recording status", String(error));
                }
            }
        }

        stderr: SplitParser {
            onRead: (line) => {
                return console.warn("harmony-panel: recording status", line.slice(0, 1024));
            }
        }

    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            if (!process.running) {
                root.received = false;
                process.running = true;
            }
        }
    }

}
