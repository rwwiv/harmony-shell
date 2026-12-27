import QtQuick
import Quickshell
import Quickshell.Io

// One resident worker, one in-flight operation and one replaceable target.
Scope {
    id: root
    required property var controller
    required property string helperPath
    property string compositor: "default"
    onCompositorChanged: desired = null
    property bool enabled: true
    property var active: null
    // A superseded write can still produce a firmware echo while draining.
    onActiveChanged: controller.keyboardWriting = active?.operation === "write" && active.intent.kind === "keyboard"
    property var desired: null
    property int workerTimeoutMs: 25000
    property bool listenerReady: false
    readonly property int listenerPid: worker.processId || 0
    property int requestId: 0
    property string errorOutput: ""

    function admit(action, value, monitor) {
        // Admission never starts an interpreter, including while recovering.
        if (!listenerReady || !worker.running)
            return "unavailable";
        const screen = controller.screenFor(monitor);
        if (!screen)
            return "rejected";
        const kind = action.startsWith("keyboard") ? "keyboard" : "brightness";
        if (!desired || desired.serial !== controller.sequence || desired.screen !== screen || desired.kind !== kind
                || action === "keyboard-read" || desired.action === "keyboard-read") {
            if (controller.pending)
                controller.cancelAudio(controller.pending.serial);
            controller.sequence++;
            desired = {
                serial: controller.sequence,
                screen: screen,
                monitor: screen.name,
                kind: kind,
                reading: null,
                target: null,
                dirty: true
            };
        }
        // Discovery has no safe base or range yet. Retain only the latest input.
        desired.action = action;
        desired.value = value;
        if (desired.reading)
            desired.target = nextTarget(desired, action, value);
        desired.dirty = true;
        pump();
        return "accepted";
    }

    function nextTarget(intent, action, value) {
        const reading = intent.reading;
        let target = intent.target;
        if (action === "brightness-set")
            target = Math.round(reading.maximum * value / 100);
        else if (action === "keyboard") {
            const step = Math.max(1, Math.floor(reading.maximum / 10));
            target += value < 0 ? -step : step;
            if (value === 0 && target > reading.maximum)
                target = 0;
        } else if (reading.backend === "ddc")
            target += value;
        else if (value !== 0) {
            // Round the magnitude first: rounding -0.5 would erase Down.
            const step = Math.max(1, Math.round(reading.maximum * Math.abs(value) / 100));
            target += value < 0 ? -step : step;
        }
        return Math.max(reading.minimum, Math.min(reading.maximum, target));
    }

    function validReading(reading, kind) {
        return reading && typeof reading.device === "string" && reading.device.length > 0 && (kind === "keyboard" ? reading.backend === "keyboard" : ["backlight", "ddc"].includes(reading.backend)) && Number.isInteger(reading.minimum) && Number.isInteger(reading.maximum) && reading.maximum > 0 && reading.minimum >= 0 && reading.minimum <= reading.maximum
            && ((kind === "keyboard" && reading.current === null)
                || (Number.isInteger(reading.current) && reading.current >= 0 && reading.current <= reading.maximum));
    }

    function pump() {
        if (!listenerReady || !worker.running || active || !desired)
            return;
        active = {
            id: ++requestId,
            intent: desired,
            operation: desired.reading ? "write" : "read",
            target: desired.target
        };
        desired.dirty = false;
        if (!controller.screens.includes(desired.screen)) {
            fail("screen_disappeared");
            desired = null;
            active = null;
            return;
        }
        errorOutput = "";
        worker.write(JSON.stringify({version: 1, id: active.id, operation: active.operation,
            kind: desired.kind, monitor: desired.screen.name, compositor: compositor,
            expected: desired.reading, target: active.target}) + "\n");
        watchdog.restart();
    }

    function fail(reason) {
        console.warn("harmony-osd: operation=brightness reason=" + reason + " phase=" + active.operation + " monitor=" + active.intent.monitor + " ticket=" + active.intent.serial + " target=" + active.target + " stderr=" + errorOutput);
        if (desired === active.intent)
            desired = null;
    }

    function invalidate(reason) {
        if (active)
            fail(reason);
        else
            console.warn("harmony-osd: operation=brightness reason=" + reason);
        // An ambiguous crash/deadline never replays this generation's requests.
        active = null;
        desired = null;
        listenerReady = false;
        watchdog.stop();
        worker.running = false;
    }

    function receive(line) {
        if (!enabled || !worker.running)
            return;
        let value;
        try {
            value = JSON.parse(line);
        } catch (error) {
            invalidate("invalid_readback");
            return;
        }
        if (!value || value.version !== 1) {
            invalidate("invalid_readback");
            return;
        }
        if (!listenerReady && value.ready === true && !active) {
            listenerReady = true;
            watchdog.stop();
            return;
        }
        if (!active || value.id !== active.id || typeof value.ok !== "boolean") {
            invalidate("invalid_readback");
            return;
        }
        watchdog.stop();
        if (!value.ok) {
            errorOutput = String(value.error || "worker rejected request").slice(0, 512);
            fail("worker_failed");
        } else {
            const reading = value.reading;
            const intent = active.intent;
            if (!validReading(reading, intent.kind))
                fail("invalid_readback");
            else if (active.operation === "read") {
                if (desired === intent) {
                    intent.reading = reading;
                    // Auto has no manual level. Up/cycle selects Low; Down selects Off.
                    intent.target = reading.current ?? reading.minimum;
                    if (intent.action === "keyboard-read") {
                        showReading(intent, reading);
                        desired = null;
                    } else {
                        intent.target = nextTarget(intent, intent.action, intent.value);
                        intent.dirty = true;
                    }
                }
            } else {
                showReading(intent, reading);
                if (desired === intent) {
                    intent.reading = reading;
                    if (!intent.dirty || intent.target === active.target)
                        desired = null;
                }
            }
        }
        active = null;
        pump();
    }

    function showReading(intent, reading) {
        if (intent === desired && intent.serial === controller.sequence && controller.screens.includes(intent.screen)) {
            const auto = reading.current === null;
            if (!controller.display({kind: intent.kind, level: auto ? -1 : reading.current / reading.maximum,
                current: reading.current, maximum: reading.maximum, text: auto ? "Auto" : "", muted: false}, intent.screen))
                fail("presentation_rejected");
        }
    }

    Connections {
        target: root.controller
        function onScreensChanged() {
            // Drain an in-flight reply, but don't write or present after unplug.
            if (root.desired && !root.controller.screens.includes(root.desired.screen))
                root.desired = null;
        }
    }

    onEnabledChanged: {
        retry.stop();
        worker.running = enabled;
    }

    Process {
        id: worker
        command: ["/usr/bin/python3", "-B", root.helperPath, "--serve"]
        stdinEnabled: true
        running: root.enabled
        onStarted: watchdog.restart()
        onRunningChanged: if (!running) {
            root.listenerReady = false;
            watchdog.stop();
            if (root.active)
                root.fail("worker_failed");
            root.active = null;
            root.desired = null;
            if (root.enabled)
                retry.restart();
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => root.errorOutput = line.slice(0, 512)
        }
        onExited: (code, status) => {
            if (root.enabled)
                console.warn("harmony-osd: operation=brightness reason=listener_exit exit=" + code + " status=" + status);
        }
    }
    Timer {
        id: watchdog
        interval: root.listenerReady ? root.workerTimeoutMs : 2000
        onTriggered: root.invalidate(root.active ? "worker_deadline" : "listener_startup_deadline")
    }
    Timer {
        id: retry
        interval: 1000
        onTriggered: if (root.enabled)
            worker.running = true
    }
}
