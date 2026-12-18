import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Scope {
    id: root
    required property var controller
    required property string helperPath
    property bool active: false
    property bool ready: false
    property bool failedGeneration: true
    property bool closing: false
    property string desired: ""
    property int ticket: 0
    property var ticketScreen: null
    property int workerTicket: 0
    property string workerKind: ""
    property bool busy: false
    property int workerTimeoutMs: 3000
    property int retryMs: 1000
    readonly property var listenerPid: worker.processId

    function observe(kind) {
        if (!active || !ready || failedGeneration || !["caps", "num", "scroll"].includes(kind))
            return;
        const screen = controller.screenFor("");
        if (!screen)
            return;
        if (controller.pending)
            controller.cancelAudio(controller.pending.serial);
        ticket = ++controller.sequence;
        ticketScreen = screen;
        desired = kind;
        pump();
    }
    function pump() {
        if (!active || !ready || failedGeneration || busy || !desired)
            return;
        // Only write to the resident listener. Events never start a process.
        busy = true;
        workerTicket = ticket;
        workerKind = desired;
        desired = "";
        deadline.restart();
        worker.write(JSON.stringify({
            version: 1,
            id: workerTicket,
            op: "read",
            kind: workerKind
        }) + "\n");
    }
    function drop() {
        ready = false;
        ticketScreen = null;
        busy = false;
        desired = "";
        workerKind = "";
        failedGeneration = true;
        deadline.stop();
    }
    function invalidate(reason) {
        console.warn("harmony-osd: operation=lock reason=" + reason + " kind=" + workerKind + " id=" + workerTicket);
        drop();
        if (worker.running) {
            worker.signal(15);
            killDeadline.restart();
        }
    }
    function receive(line) {
        if (!active || failedGeneration)
            return;
        try {
            if (line.length > 4096)
                throw new Error("limit");
            const value = JSON.parse(line);
            if (!value || value.version !== 1)
                throw new Error("version");
            if (!ready) {
                if (value.type !== "ready")
                    throw new Error("ready");
                ready = true;
                deadline.stop();
                return;
            }
            if (!busy || value.id !== workerTicket || value.kind !== workerKind || typeof value.ok !== "boolean")
                throw new Error("request");
            if (value.ok) {
                const label = {
                    caps: "Caps Lock",
                    num: "Num Lock",
                    scroll: "Scroll Lock"
                }[workerKind];
                if (![label + " on", label + " off"].includes(value.text))
                    throw new Error("text");
                if (workerTicket === controller.sequence && ticketScreen
                        && !controller.display({kind: "keyboard", lockKey: workerKind, level: -1, text: value.text, muted: false}, ticketScreen))
                    console.warn("harmony-osd: operation=lock reason=presentation_rejected");
            } else {
                if (!value.error || value.error.operation !== "osd_lock_read" || !["timeout", "read_failed"].includes(value.error.code))
                    throw new Error("error");
                console.warn("harmony-osd: operation=lock reason=" + value.error.code + " kind=" + workerKind + " id=" + workerTicket);
                if (value.error.code === "timeout") {
                    invalidate("read_deadline");
                    return;
                }
            }
            deadline.stop();
            busy = false;
            workerKind = "";
            pump();
        } catch (_) {
            invalidate("invalid_readback");
        }
    }
    Connections {
        target: root.controller
        function onScreensChanged() {
            if (root.ticketScreen && !root.controller.screens.includes(root.ticketScreen)) {
                root.ticketScreen = null;
                root.desired = "";
            }
        }
    }
    onActiveChanged: {
        if (active) {
            retry.restart();
        } else {
            retry.stop();
            drop();
            if (worker.running) {
                worker.signal(15);
                killDeadline.restart();
            }
        }
    }
    Component.onCompleted: if (active)
        retry.start()
    Component.onDestruction: {
        closing = true;
        retry.stop();
        worker.running = false;
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "custom" && String(event.data).startsWith("harmony-lock-v1|"))
                root.observe(String(event.data).slice("harmony-lock-v1|".length));
        }
    }
    Process {
        id: worker
        command: ["/usr/bin/python3", "-B", root.helperPath]
        stdinEnabled: true
        onStarted: deadline.restart()
        onRunningChanged: if (!running) {
            root.drop();
            killDeadline.stop();
            if (root.active && !root.closing)
                retry.restart();
        }
        onExited: (code, status) => {
            if (root.active && !root.closing)
                console.warn("harmony-osd: operation=lock reason=worker_exited exit=" + code + " status=" + status);
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-osd: operation=lock reason=worker_diagnostic")
        }
    }
    Timer {
        id: deadline
        interval: root.workerTimeoutMs
        onTriggered: root.invalidate("deadline")
    }
    Timer {
        id: killDeadline
        interval: 1000
        onTriggered: if (worker.running)
            worker.signal(9)
    }
    Timer {
        id: retry
        interval: root.retryMs
        onTriggered: if (root.active && !root.closing && !worker.running) {
            root.failedGeneration = false;
            worker.running = true;
        }
    }
}
