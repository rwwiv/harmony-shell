import QtQuick
import Quickshell
import Quickshell.Io

// One mutation owner. Retain explicit mute presses, but only the latest volume
// target per device/direction behind the write already dispatched.
Scope {
    id: root
    required property var controller
    property var readCommand: ["wpctl", "get-volume"]
    property var writeCommand: ["wpctl", "set-volume"]
    property var muteCommand: ["wpctl", "set-mute"]
    property var queue: []
    property var active: null
    property var readback: null
    property bool writing: false
    property int ownedTicket: 0
    property string output: ""
    property string errorOutput: ""
    property bool exited: false
    property bool streamClosed: false
    property int exitCode: -1
    property int exitStatus: -1
    property int attempts: 0

    function admit(direction, delta, monitor, toggleMute) {
        // Only explicit toggles have an event queue. Repeats never fill it.
        if (toggleMute && queue.filter(action => action.toggleMute).length >= 32)
            return "busy";
        const previous = controller.pending;
        const ticket = controller.audio(direction, delta, monitor);
        if (!ticket)
            return "rejected";
        ownedTicket = ticket;
        attempts = 0;
        const action = controller.pending;
        action.feedback = previous && previous.feedback && sameTarget(previous, action) && previous.screen === action.screen ? previous.feedback : {};
        if (toggleMute) {
            controller.pending.readOnly = false;
            controller.pending.toggleMute = true;
        }
        if (toggleMute) {
            queue = queue.concat([action]);
        } else if (delta !== 0) {
            const index = queue.findIndex(queued => !queued.toggleMute && sameTarget(queued, action));
            if (index < 0) {
                queue = queue.concat([action]);
            } else {
                const updated = queue.slice();
                updated[index] = action;
                queue = updated;
            }
        }
        // A newer mutation need not wait for an obsolete read. Never cancel an
        // admitted write merely because another event superseded its feedback.
        if (active && !writing && active.feedback !== action.feedback && worker.running)
            worker.running = false;
        pump();
        return "accepted";
    }

    function sameTarget(left, right) {
        return left.service === right.service && left.node === right.node && left.kind === right.kind;
    }

    function pump() {
        if (active || worker.running)
            return;
        let action;
        writing = !readback && queue.length > 0;
        if (readback) {
            action = readback;
            readback = null;
            // Intermediate feedback must not spend the final confirmation
            // budget while explicit mute events still await their writes.
            if (!queue.length)
                controller.beginReadback(action);
            attempts++;
            action.attempts++;
        } else if (writing) {
            action = queue[0];
            queue = queue.slice(1);
            if (!action.service.available || action.service.node !== action.node) {
                fail(action, "device_changed_before_write", "");
                Qt.callLater(pump);
                return;
            }
        } else {
            action = controller.pending;
            if (!action || action.serial !== ownedTicket || (!action.readOnly && !action.writeCompleted))
                return;
            controller.beginReadback(action);
            attempts++;
            action.attempts++;
        }
        active = action;
        output = "";
        errorOutput = "";
        exited = false;
        streamClosed = false;
        exitCode = -1;
        exitStatus = -1;
        const command = writing
            ? action.toggleMute ? muteCommand.concat([String(action.nodeId), "toggle"])
                                : writeCommand.concat([String(action.nodeId), String(action.expected)])
            : readCommand.concat([String(action.nodeId)]);
        // timeout owns/reaps the child even if the panel is destroyed mid-call.
        worker.command = ["timeout", "--kill-after=0.1s", "0.5s"].concat(command);
        worker.running = true;
        watchdog.restart();
    }

    function finish() {
        if (!active || !exited || !streamClosed)
            return;
        watchdog.stop();
        const action = active;
        active = null;
        const wasWriting = writing;
        if (wasWriting) {
            if (exitCode !== 0 || exitStatus !== 0)
                fail(action, "write_failed", "exit=" + exitCode + " status=" + exitStatus + " stderr=" + errorOutput);
            else {
                controller.externalWriteFinished(action);
                const current = controller.pending;
                if (current && current.feedback === action.feedback)
                    readback = action;
            }
            // A real read after each bounded write keeps held-key feedback live,
            // even at saturation where native properties need not change.
            pump();
            return;
        }
        const current = controller.pending;
        if (!current || current.feedback !== action.feedback) {
            pump();
            return;
        }
        if (exitCode !== 0 || exitStatus !== 0) {
            fail(action, "read_failed", "exit=" + exitCode + " status=" + exitStatus + " stderr=" + errorOutput);
            pump();
            return;
        }
        const match = /^Volume:\s+([0-9]+(?:\.[0-9]+)?)(\s+\[MUTED\])?\s*$/.exec(output);
        if (!match || !Number.isFinite(Number(match[1])) || Number(match[1]) > 10) {
            fail(action, "invalid_readback", "");
            pump();
            return;
        }
        action.lastObserved = Number(match[1]);
        if (current.serial !== action.serial || queue.length > 0) {
            controller.observeReadback(action, action.lastObserved, !!match[2]);
            pump();
            return;
        }
        const status = controller.confirm(action.serial, action.lastObserved, !!match[2]);
        if (status === "shown")
            action.service.keyReadback(!!match[2], !!action.toggleMute);
        else if (status !== "stale")
            fail(action, "unconfirmed_readback", status);
        pump();
    }

    function fail(action, reason, detail) {
        console.warn("harmony-osd: operation=audio reason=" + reason + " ticket=" + action.serial + " node=" + action.nodeId + " direction=" + action.kind + " expected=" + action.expectedReadback + " observed=" + action.lastObserved + " attempts=" + action.attempts + " " + detail);
        // Absolute descendants depend on this write's outcome. An ambiguous
        // failure must not replay them, nor erase another device's interaction.
        queue = queue.filter(queued => {
            if (!action.toggleMute && !queued.toggleMute && queued.interaction === action.interaction) {
                controller.clearTarget(queued);
                controller.cancelAudio(queued.serial);
                return false;
            }
            return true;
        });
        controller.clearTarget(action);
        controller.cancelAudio(action.serial);
    }

    Connections {
        target: root.controller
        function onPendingChanged() {
            if (!root.controller.pending && root.active && !root.writing && worker.running)
                worker.running = false;
        }
    }

    Process {
        id: worker
        stdout: StdioCollector {
            onStreamFinished: {
                root.output = text;
                root.streamClosed = true;
                root.finish();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: root.errorOutput = text.slice(0, 512)
        }
        // QProcess::ExitStatus is absent from Quickshell's QML metadata.
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            root.exitCode = code;
            root.exitStatus = status;
            root.exited = true;
            Qt.callLater(root.finish);
        }
        // qmllint enable signal-handler-parameters
    }
    Timer {
        id: watchdog
        interval: 650
        onTriggered: {
            const action = root.active;
            if (!action)
                return;
            root.fail(action, "worker_deadline", "");
            if (worker.running)
                worker.running = false;
            // A failed process start may emit neither stdout nor exited.
            if (!worker.running) {
                root.active = null;
                root.pump();
            }
        }
    }
}
