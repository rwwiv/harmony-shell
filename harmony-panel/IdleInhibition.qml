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
    property string phase: "stopped"
    property int requestId: 0
    property bool sentEnabled: false
    property string errorText: ""
    readonly property bool active: enabled && phase === "active"

    function startListener() {
        phase = "starting";
        deadline.restart();
        worker.running = true;
    }
    function send() {
        retry.stop();
        sentEnabled = enabled;
        phase = "pending";
        deadline.restart();
        worker.write(JSON.stringify({version: 1, id: ++requestId, enabled: sentEnabled}) + "\n");
    }
    function reconcile() {
        if (phase !== "stopped" && phase !== "starting" && phase !== "pending" && sentEnabled !== enabled)
            send();
    }
    function fail(message) {
        console.warn("harmony-panel keep_awake_inhibit", message);
        if (enabled)
            errorText = message;
    }
    function invalidate(message) {
        fail(message);
        phase = "stopped";
        deadline.stop();
        worker.signal(9);
    }
    function receive(line) {
        if (phase === "stopped")
            return;
        let value;
        let nextPhase;
        try {
            if (line.length > 4096)
                throw new Error("Oversized reply");
            value = JSON.parse(line);
            if (!value || value.version !== 1 || !Number.isInteger(value.id) || typeof value.error !== "string")
                throw new Error("Invalid reply");
            if (phase === "starting") {
                if (value.id !== 0 || value.state !== "ready" || value.error)
                    throw new Error("Invalid readiness reply");
                nextPhase = "inactive";
            } else if (value.id > 0 && value.id < requestId) {
                // A command can supersede an acquisition before its final reply.
                return;
            } else if (value.id !== requestId) {
                throw new Error("Unknown request");
            } else if (phase === "pending" && value.state === (sentEnabled ? "acquiring" : "inactive") && !value.error) {
                nextPhase = value.state;
            } else if (phase === "acquiring" && value.state === "active" && !value.error) {
                nextPhase = "active";
            } else if ((phase === "acquiring" || phase === "active") && value.state === "failed") {
                nextPhase = "failed";
            } else {
                throw new Error("Unexpected idle lock state");
            }
        } catch (_) {
            invalidate("Keep awake idle lock was not confirmed.");
            return;
        }
        if (nextPhase === "acquiring")
            deadline.restart();
        else
            deadline.stop();
        if (nextPhase === "active")
            errorText = "";
        else if (nextPhase === "failed") {
            fail("Keep awake idle lock failed: " + value.error);
            if (enabled)
                retry.restart();
        }
        phase = nextPhase;
        reconcile();
    }
    onEnabledChanged: {
        if (!enabled)
            errorText = "";
        else if (phase === "stopped")
            errorText = "Keep awake is not active; retrying the idle lock.";
        reconcile();
    }
    Component.onCompleted: startListener()

    Process {
        id: worker
        command: ["python3", "-B", root.helperDirectory + "/" + root.helperFile, "--serve"]
        stdinEnabled: true
        onRunningChanged: if (!running) {
            if (root.phase !== "stopped" && root.phase !== "failed")
                root.fail("Keep awake idle lock listener stopped.");
            deadline.stop();
            root.phase = "stopped";
            root.sentEnabled = false;
            retry.restart();
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel keep_awake_inhibit", line.slice(0, 512))
        }
    }
    Timer {
        id: deadline
        interval: root.startupTimeoutMs
        onTriggered: root.invalidate("Keep awake idle lock listener timed out.")
    }
    Timer {
        id: retry
        interval: root.retryIntervalMs
        onTriggered: {
            if (root.phase === "stopped")
                root.startListener();
            else if (root.phase === "failed" && root.enabled)
                root.send();
        }
    }
}
