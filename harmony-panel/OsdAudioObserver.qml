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
    property string phase: "readback"
    readonly property bool writing: phase !== "readback"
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
            // A volume step after a mute press must not take a slot before it.
            let barrier = queue.length - 1;
            while (barrier >= 0 && !(queue[barrier].toggleMute && sameTarget(queue[barrier], action)))
                barrier--;
            const index = queue.findIndex((queued, i) => i > barrier && !queued.toggleMute && sameTarget(queued, action));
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
        if (readback) {
            action = readback;
            readback = null;
            // Intermediate feedback must not spend the final confirmation
            // budget while explicit mute events still await their writes.
            if (!queue.length)
                controller.beginReadback(action);
            attempts++;
            action.attempts++;
        } else if (queue.length > 0) {
            action = queue[0];
            queue = queue.slice(1);
            if (!action.service.available || action.service.node !== action.node) {
                fail(action, "device_changed_before_write", "");
                Qt.callLater(pump);
                return;
            }
            const command = action.toggleMute ? muteCommand.concat([String(action.nodeId), "toggle"])
                                              : writeCommand.concat([String(action.nodeId), String(action.expected)]);
            run(action, "write", command);
            return;
        } else {
            action = controller.pending;
            if (!action || action.serial !== ownedTicket || (!action.readOnly && !action.writeCompleted))
                return;
            controller.beginReadback(action);
            attempts++;
            action.attempts++;
        }
        run(action, "readback", readCommand.concat([String(action.nodeId)]));
    }

    function run(action, nextPhase, command) {
        phase = nextPhase;
        active = action;
        output = "";
        errorOutput = "";
        exited = false;
        streamClosed = false;
        exitCode = -1;
        exitStatus = -1;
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
        const completedPhase = phase;
        const current = controller.pending;
        if (completedPhase === "readback" && (!current || current.feedback !== action.feedback)) {
            pump();
            return;
        }
        if (exitCode !== 0 || exitStatus !== 0) {
            fail(action, completedPhase + "_failed", "exit=" + exitCode + " status=" + exitStatus + " stderr=" + errorOutput);
            pump();
            return;
        }
        if (completedPhase === "write" || completedPhase === "unmute") {
            if (completedPhase === "write" && !action.toggleMute && action.kind === "output" && action.expected > 0) {
                // Keep the read and any ensuing unmute in this queue slot.
                run(action, "check-volume", readCommand.concat([String(action.nodeId)]));
                return;
            }
            controller.externalWriteFinished(action);
            if (current && current.feedback === action.feedback)
                readback = action;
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
        const muted = !!match[2];
        if (completedPhase === "check-volume") {
            if (muted) {
                // wpctl reports two decimal places. Never expose the old level
                // if the write succeeded but the server hasn't applied it.
                if (Math.abs(action.lastObserved - action.expected) > 0.005001) {
                    fail(action, "volume_not_confirmed_before_unmute", "");
                } else if (!action.service.available || action.service.node !== action.node) {
                    fail(action, "device_changed_before_unmute", "");
                } else {
                    action.unmuteRequested = true;
                    run(action, "unmute", muteCommand.concat([String(action.nodeId), "0"]));
                    return;
                }
                pump();
                return;
            }
            controller.externalWriteFinished(action);
        } else if (action.unmuteRequested && muted) {
            fail(action, "unmute_not_confirmed", "");
            pump();
            return;
        }
        if (current && current.feedback === action.feedback)
            presentReadback(current, action, muted);
        pump();
    }

    function presentReadback(current, action, muted) {
        if (current.serial !== action.serial || queue.length > 0) {
            controller.observeReadback(action, action.lastObserved, muted);
            return;
        }
        const status = controller.confirm(action.serial, action.lastObserved, muted);
        if (status === "shown")
            action.service.keyReadback(muted, !!action.toggleMute || !!action.unmuteRequested);
        else if (status !== "stale")
            fail(action, "unconfirmed_readback", status);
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
