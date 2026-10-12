import QtQuick
import Quickshell
import Quickshell.Io

// One mutation owner. Queue writes; coalesce only superseded observations.
Scope {
    id: root
    required property var controller
    property var readCommand: ["wpctl", "get-volume"]
    property var writeCommand: ["wpctl", "set-volume"]
    property var queue: []
    property var active: null
    property bool writing: false
    property int ownedTicket: 0
    property string output: ""
    property string errorOutput: ""
    property bool exited: false
    property bool streamClosed: false
    property int exitCode: -1
    property int exitStatus: -1
    property int attempts: 0

    function admit(direction, delta, monitor) {
        // Reject overload before allocating a ticket or mutating anything.
        if (queue.length >= 32)
            return "busy";
        const ticket = controller.audio(direction, delta, monitor, true);
        if (!ticket)
            return "rejected";
        ownedTicket = ticket;
        attempts = 0;
        if (delta !== 0)
            queue = queue.concat([controller.pending]);
        // A newer mutation need not wait for an obsolete read. Never cancel an
        // admitted write merely because another event superseded its feedback.
        if (active && !writing && worker.running)
            worker.running = false;
        pump();
        return "accepted";
    }

    function pump() {
        if (active || worker.running)
            return;
        let action;
        writing = queue.length > 0;
        if (writing) {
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
        const command = writing ? writeCommand.concat([String(action.nodeId), String(action.expected)]) : readCommand.concat([String(action.nodeId)]);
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
            else
                controller.externalWriteFinished(action);
            // Queued mutations take priority; only the latest ticket is read.
            pump();
            return;
        }
        const current = controller.pending;
        if (!current || current.serial !== action.serial) {
            pump();
            return;
        }
        if (exitCode !== 0 || exitStatus !== 0) {
            fail(action, "read_failed", "exit=" + exitCode + " status=" + exitStatus + " stderr=" + errorOutput);
            pump();
            return;
        }
        const match = /^Volume:\s+([0-9]+(?:\.[0-9]+)?)(\s+\[MUTED\])?\s*$/.exec(output);
        if (!match) {
            fail(action, "invalid_readback", "");
            return;
        }
        action.lastObserved = Number(match[1]);
        const status = controller.confirm(action.serial, action.lastObserved, !!match[2]);
        if (status === "shown")
            action.service.keyReadback(!!match[2]);
        else if (status !== "stale")
            fail(action, "unconfirmed_readback", status);
    }

    function fail(action, reason, detail) {
        console.warn("harmony-osd: operation=audio reason=" + reason + " ticket=" + action.serial + " node=" + action.nodeId + " direction=" + action.kind + " expected=" + action.expectedReadback + " observed=" + action.lastObserved + " attempts=" + action.attempts + " " + detail);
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
