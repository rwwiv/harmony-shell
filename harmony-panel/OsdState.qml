import QtQuick

// A service change shows feedback only while an admitted external write owns a
// ticket. Only explicit commands own a lease.
Item {
    id: root
    visible: false

    property var screens: []
    property string focusedScreen: ""
    property var audioInput: null
    property var audioOutput: null
    property var targetScreen: null
    property bool shown: false
    property int duration: 1200
    property var snapshot: ({
            "kind": "output",
            "level": -1,
            "muted": false,
            "text": ""
        })
    property int sequence: 0
    property var pending: null
    property var inputTarget: null
    property var outputTarget: null

    function clearTarget(action) {
        if (inputTarget === action) {
            inputTarget = null;
            inputLease.stop();
        }
        if (outputTarget === action) {
            outputTarget = null;
            outputLease.stop();
        }
    }

    function cancelAudio(ticket) {
        if (pending && pending.serial === ticket) {
            if (!pending.externalWrite || pending.writeCompleted)
                clearTarget(pending);
            pending = null;
            deadline.stop();
        }
    }

    function externalWriteFinished(action) {
        action.writeCompleted = true;
        if (inputTarget === action)
            inputLease.restart();
        if (outputTarget === action)
            outputLease.restart();
    }

    function beginReadback(action) {
        if (pending === action)
            deadline.restart();
    }

    function screenFor(name) {
        // An explicitly named, removed monitor must not redirect stale feedback.
        if (name)
            return screens.find(screen => {
                return screen.name === name;
            }) || null;

        return screens.find(screen => {
            return screen.name === focusedScreen;
        }) || screens[0] || null;
    }

    function dismiss() {
        inactivity.stop();
        shown = false;
    }

    function display(value, screen) {
        if (!screen || !screens.includes(screen))
            return false;

        snapshot = value;
        targetScreen = screen;
        shown = true;
        inactivity.restart();
        return true;
    }

    function present(kind, level, text, monitor) {
        if (!["output", "output-muted", "input", "brightness", "keyboard", "touchpad", "touchscreen", "media", "media-pause", "media-stop", "media-next", "media-previous", "info"].includes(kind) || !Number.isFinite(level) || level < -1 || level > 1 || text.length > 160)
            return false;

        const screen = screenFor(monitor);
        if (!screen)
            return false;

        sequence++;
        pending = null;
        deadline.stop();
        return display({
            "kind": kind === "output-muted" ? "output" : kind,
            "level": level,
            "muted": kind === "output-muted",
            "text": text
        }, screen);
    }

    function audio(direction, delta, monitor, externalWrite) {
        if (!["input", "output"].includes(direction) || !Number.isInteger(delta) || Math.abs(delta) > 100)
            return false;

        const screen = screenFor(monitor);
        const service = direction === "input" ? audioInput : audioOutput;
        if (!screen || !service || !service.available || !service.node || !Number.isInteger(service.node.id) || service.node.id <= 0 || !Number.isFinite(service.volume)) {
            console.warn("harmony-osd: audio unavailable; direction:", direction);
            return false;
        }
        // Accumulate rapid deltas even if native readback has not caught up.
        const target = direction === "input" ? inputTarget : outputTarget;
        const base = target && target.service === service && target.node === service.node ? target.expected : service.volume;
        const expected = delta === 0 ? service.volume : Math.max(0, Math.min(1, base + delta / 100));
        // wpctl reports channel zero, whereas Quickshell exposes the average.
        // Compare against the setter's proportional channel-zero target, not the
        // average (which can never match an intentionally unbalanced device).
        const channels = service.node.audio ? service.node.audio.volumes : [];
        const first = channels.length ? channels[0] : service.volume;
        const expectedReadback = !externalWrite && service.volume > 0 ? first * expected / service.volume : expected;
        if (!Number.isFinite(expectedReadback))
            return false;
        sequence++;
        const ticket = sequence;
        pending = {
            "service": service,
            "node": service.node,
            "nodeId": service.node.id,
            "screen": screen,
            "kind": direction,
            "expected": expected,
            "expectedReadback": expectedReadback,
            "readOnly": delta === 0,
            "externalWrite": !!externalWrite,
            "writeCompleted": false,
            "lastObserved": -1,
            "attempts": 0,
            "interaction": target && target.service === service && target.node === service.node ? target.interaction : {},
            "serial": sequence
        };
        // Keep independent bounded accumulators when input/output or a separate
        // presentation event interleave before native observations catch up.
        if (delta !== 0 && direction === "input") {
            inputTarget = pending;
            inputLease.restart();
        } else if (delta !== 0) {
            outputTarget = pending;
            outputLease.restart();
        }
        // The resident owns bounded writes. Its final read starts the
        // confirmation budget, including read-only tickets queued behind writes.
        // Native compatibility actions have no resident queue to await.
        if (externalWrite)
            deadline.stop();
        else
            deadline.restart();
        if (delta !== 0 && !externalWrite)
            service.setVolume(expected);

        // A synchronous device disappearance after the setter must not turn a
        // dispatched mutation into a rejection that a client might replay.
        checkAudio();
        return ticket;
    }

    function checkAudio() {
        const action = pending;
        if (!action)
            return;

        const service = action.service;
        if (!service.available || service.node !== action.node) {
            console.warn("harmony-osd: audio device disappeared; direction:", action.kind);
            cancelAudio(action.serial);
            return;
        }
    }

    // The resident never calls the native setter for an external write, so a
    // change of the node's volume or mute is the server's own report. Show it as
    // it arrives; confirm() still owns the final level and the ticket.
    function observeAudio(direction) {
        const action = pending;
        if (!action || !action.externalWrite || action.readOnly || action.kind !== direction)
            return;

        const service = direction === "input" ? audioInput : audioOutput;
        if (service !== action.service || service.node !== action.node || !service.available || !Number.isFinite(service.volume))
            return;

        display({
            kind: action.kind,
            level: service.volume,
            muted: service.muted,
            text: ""
        }, action.screen);
    }

    function confirm(ticket, level, muted) {
        checkAudio();
        const action = pending;
        if (!action || action.serial !== ticket)
            return "stale";
        if (!Number.isFinite(level) || level < 0 || level > 10)
            return "invalid";
        if (action.externalWrite && !action.readOnly && !action.writeCompleted)
            return "pending";
        // A fresh external read after wpctl's write barrier is actual state,
        // including hardware quantization. Native optimistic writes lack that
        // barrier and still require a matching observation.
        if (!action.externalWrite && !action.readOnly && Math.abs(level - action.expectedReadback) > 0.0051)
            return "pending";
        clearTarget(action);
        pending = null;
        deadline.stop();
        display({
            kind: action.kind,
            level: level,
            muted: muted,
            text: ""
        }, action.screen);
        return "shown";
    }

    // Intermediate external readbacks renew feedback without settling the
    // latest target or changing its presentation generation.
    function observeReadback(action, level, muted) {
        const current = pending;
        if (!current || !action.externalWrite || !action.writeCompleted || !action.feedback || current.feedback !== action.feedback || current.service !== action.service || current.node !== action.node || current.kind !== action.kind || !action.service.available || action.service.node !== action.node || !Number.isFinite(level) || level < 0 || level > 10)
            return false;
        return display({kind: current.kind, level: level, muted: muted, text: ""}, current.screen);
    }

    onScreensChanged: {
        if ((targetScreen && !screens.includes(targetScreen)) || (pending && !screens.includes(pending.screen))) {
            sequence++;
            if (pending && (!pending.externalWrite || pending.writeCompleted))
                clearTarget(pending);
            pending = null;
            deadline.stop();
            dismiss();
            targetScreen = null;
        }
    }

    Connections {
        function onVolumeChanged() {
            root.checkAudio();
            root.observeAudio("input");
        }

        function onMutedChanged() {
            root.checkAudio();
            root.observeAudio("input");
        }

        function onAvailableChanged() {
            root.checkAudio();
        }

        function onNodeChanged() {
            root.checkAudio();
        }

        target: root.audioInput
    }

    Connections {
        function onVolumeChanged() {
            root.checkAudio();
            root.observeAudio("output");
        }

        function onMutedChanged() {
            root.checkAudio();
            root.observeAudio("output");
        }

        function onAvailableChanged() {
            root.checkAudio();
        }

        function onNodeChanged() {
            root.checkAudio();
        }

        target: root.audioOutput
    }

    Timer {
        id: inputLease
        interval: 700
        onTriggered: {
            if (!root.inputTarget || !root.inputTarget.externalWrite || root.inputTarget.writeCompleted)
                root.inputTarget = null;
        }
    }

    Timer {
        id: outputLease
        interval: 700
        onTriggered: {
            if (!root.outputTarget || !root.outputTarget.externalWrite || root.outputTarget.writeCompleted)
                root.outputTarget = null;
        }
    }

    Timer {
        id: inactivity

        interval: root.duration
        onTriggered: root.shown = false
    }

    Timer {
        id: deadline

        interval: 700
        onTriggered: {
            const action = root.pending;
            console.warn("harmony-osd: operation=audio-readback reason=confirmation_deadline ticket=" + (action ? action.serial : 0) + " direction=" + (action ? action.kind : "unknown") + " node=" + (action ? action.nodeId : -1) + " expected=" + (action ? action.expectedReadback : -1) + " observed=" + (action ? action.lastObserved : undefined) + " attempts=" + (action ? action.attempts : 0));
            if (action)
                root.cancelAudio(action.serial);
        }
    }
}
