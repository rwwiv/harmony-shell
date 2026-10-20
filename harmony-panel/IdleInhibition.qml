import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property bool enabled: false
    property string helperFile: "idle_inhibit.py"
    property string helperDirectory: Quickshell.shellPath(".")
    property int startupTimeoutMs: 4000
    property int retryIntervalMs: 5000
    property bool ready: false
    property bool accepting: false
    property bool confirmed: false
    property string errorText: ""
    readonly property bool active: enabled && confirmed

    function reconcile() {
        if (!ready)
            return;
        retry.stop();
        if (!enabled) {
            deadline.stop();
            accepting = false;
            confirmed = false;
            errorText = "";
            process.running = false;
        } else if (!process.running) {
            confirmed = false;
            accepting = true;
            deadline.restart();
            process.running = true;
        }
    }
    function fail(message) {
        accepting = false;
        confirmed = false;
        errorText = message;
        console.warn("harmony-panel: keep awake", message);
        process.running = false;
    }
    onEnabledChanged: reconcile()
    Component.onCompleted: {
        ready = true;
        reconcile();
    }
    Process {
        id: process
        command: ["python3", "-B", root.helperDirectory + "/" + root.helperFile]
        stdinEnabled: true
        onRunningChanged: {
            if (!running) {
                deadline.stop();
                root.accepting = false;
                root.confirmed = false;
                if (root.enabled) {
                    root.errorText = "Keep awake is not active; retrying the idle lock.";
                    console.warn("harmony-panel: keep awake", root.errorText);
                    retry.restart();
                }
            }
        }
        stdout: SplitParser {
            onRead: line => {
                if (!root.enabled || !root.accepting)
                    return;
                try {
                    const value = JSON.parse(line);
                    if (value.version !== 1 || value.active !== true || root.confirmed)
                        throw new Error("Invalid idle lock response");
                    deadline.stop();
                    root.confirmed = true;
                    root.errorText = "";
                } catch (error) {
                    root.fail("Keep awake idle lock was not confirmed.");
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel: keep awake", line.slice(0, 1024))
        }
    }
    Timer {
        id: deadline
        interval: root.startupTimeoutMs
        onTriggered: root.fail("Keep awake idle lock acquisition timed out.")
    }
    Timer {
        id: retry
        interval: root.retryIntervalMs
        onTriggered: root.reconcile()
    }
}
