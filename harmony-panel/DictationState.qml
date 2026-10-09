import QtQuick
import Quickshell
import Quickshell.Io
import "Dictation.js" as Dictation

Scope {
    id: root
    property bool active: false
    // Inert by default; offline fixtures inject an explicitly fake command.
    property var workerCommand: ["python3", "-B", Quickshell.shellPath("dictation_worker.py"), "--enabled"]
    property var snapshot: Dictation.empty()
    property bool started: false
    property bool failedGeneration: false
    property bool closing: false
    property bool interrupted: false
    property int requestId: 0
    readonly property bool available: active && started && !failedGeneration && snapshot.available
    readonly property bool settingsAvailable: available && snapshot.settingsAvailable
    readonly property string feedback: Dictation.feedback(snapshot, interrupted)

    function send(operation, key, value) {
        if (!available || (operation === "set" && !settingsAvailable))
            return false;
        const request = {
            version: 1,
            id: ++requestId,
            op: operation
        };
        if (operation === "set") {
            request.engine = snapshot.engine;
            request.key = key;
            request.value = value;
        } else {
            request.expires = Date.now() + 5000;
        }
        worker.write(JSON.stringify(request) + "\n");
        return true;
    }
    function record(operation) {
        return ["start", "stop", "toggle"].includes(operation) && send(operation, "", "");
    }
    function select(key, value) {
        return Dictation.engineKeys(snapshot.engine).includes(key) && (snapshot.choices[key] || []).includes(value) && send("set", key, value);
    }
    function loseState() {
        if (["recording", "streaming", "transcribing"].includes(snapshot.state))
            interrupted = true;
        snapshot = Dictation.empty();
    }
    function invalidate() {
        if (failedGeneration)
            return;
        failedGeneration = true;
        loseState();
        console.warn("harmony-panel: dictation worker response unavailable");
        if (worker.running) {
            worker.signal(15);
            killDeadline.restart();
        }
    }
    onActiveChanged: {
        worker.running = active;
        if (!active) {
            retry.stop();
            deadline.stop();
            loseState();
        }
    }
    Component.onDestruction: {
        closing = true;
        retry.stop();
        worker.running = false;
    }
    Process {
        id: worker
        command: root.workerCommand
        stdinEnabled: true
        running: root.active
        onStarted: {
            root.started = true;
            root.failedGeneration = false;
            deadline.restart();
        }
        onRunningChanged: if (!running) {
            root.started = false;
            deadline.stop();
            killDeadline.stop();
            root.loseState();
            // Interrupted record commands and config intentions are never replayed.
            if (root.active && !root.closing)
                retry.restart();
        }
        stdout: SplitParser {
            onRead: line => {
                if (!root.active || root.failedGeneration)
                    return;
                try {
                    if (line.length > 262144)
                        throw new Error("limit");
                    const value = JSON.parse(line);
                    if (!Dictation.valid(value))
                        throw new Error("shape");
                    if (["recording", "streaming", "transcribing"].includes(value.state))
                        root.interrupted = true;
                    else if (value.state === "idle" || value.state === "stopped")
                        root.interrupted = false;
                    root.snapshot = value;
                    deadline.restart();
                } catch (_) {
                    root.invalidate();
                }
            }
        }
        stderr: SplitParser {
            // A subprocess error can contain credentials. Never forward payloads.
            onRead: line => console.warn("harmony-panel: dictation", Dictation.diagnostic(line))
        }
    }
    Timer {
        id: deadline
        interval: 90000
        onTriggered: root.invalidate()
    }
    Timer {
        id: killDeadline
        interval: 1000
        onTriggered: if (worker.running)
            worker.signal(9)
    }
    Timer {
        id: retry
        interval: 5000
        onTriggered: if (root.active && !root.closing)
            worker.running = true
    }
}
