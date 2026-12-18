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
    property var held: ({})
    property var outstanding: ({})
    property bool lostRequest: false
    property string admissionError: ""
    readonly property bool available: active && started && !failedGeneration && snapshot.available
    readonly property bool settingsAvailable: available && snapshot.settingsAvailable
    readonly property string feedback: Dictation.feedback(snapshot, interrupted)
    readonly property string settingsFeedback: Dictation.settingsFeedback(snapshot, lostRequest) || Dictation.errorLabel(admissionError)

    function shownValue(key) {
        return Dictation.shownValue(snapshot, held, key);
    }
    function pendingFor(key) {
        return Dictation.pendingFor(snapshot, key);
    }
    function blockedReason(key) {
        return Dictation.blockedReason(snapshot, key);
    }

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
        const decision = Dictation.selectDecision(snapshot, held, key, value);
        if (!decision.send || !send("set", key, value))
            return false;
        lostRequest = false;
        admissionError = "";
        if (decision.hold && !Object.prototype.hasOwnProperty.call(held, key))
            held = Object.assign({}, held, {
                [key]: shownValue(key)
            });
        outstanding = Object.assign({}, outstanding, {
            [key]: {
                id: requestId,
                engine: snapshot.engine,
                value: value
            }
        });
        snapshot = Object.assign({}, snapshot, {
            pending: Object.assign({}, snapshot.pending, {
                [key]: value
            }),
            settingsError: ""
        });
        return true;
    }
    function loseState() {
        if (Object.keys(snapshot.pending).length || snapshot.phase !== "idle")
            lostRequest = true;
        held = ({});
        outstanding = ({});
        admissionError = "";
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
                    const admitted = Dictation.reconcileAdmissions(Dictation.normalize(value), root.outstanding);
                    if (admitted.rejection)
                        root.admissionError = admitted.rejection;
                    root.outstanding = admitted.outstanding;
                    root.snapshot = admitted.snapshot;
                    root.held = Dictation.pruneHeld(root.snapshot, root.held);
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
