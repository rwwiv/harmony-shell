import QtQuick
import Quickshell
import Quickshell.Io

// Start with PanelShell, never on admission. No visual or discovery side effects.
Scope {
    id: root
    required property string helperPath
    property string implementationPath: Quickshell.env("HOME") + "/.local/bin/keylight-ctl"
    property bool enabled: true
    property bool listenerReady: false
    property bool failed: false
    readonly property int listenerPid: worker.processId || 0
    readonly property bool busy: active !== null || queue.length > 0
    property string errorText: ""
    property var queue: []
    property var active: null
    property int sequence: 0
    readonly property int queueLimit: 16
    signal commandFinished(int requestId, bool success)

    function command(action, value) {
        if (!["toggle", "brightness", "b", "brightness-up", "bu", "brightness-down", "bd", "temperature", "t", "temperature-up", "tu", "temperature-down", "td"].includes(action) || !Number.isInteger(value))
            return "rejected";
        if (!enabled || failed || !listenerReady || !worker.running)
            return "unavailable";
        if (queue.length >= queueLimit)
            return "busy";
        // FIFO, not delta summation: saturation and toggle parity are observable.
        queue = queue.concat([
            {
                id: ++sequence,
                action: action,
                value: value,
                admitted: Date.now()
            }
        ]);
        pump();
        return "accepted";
    }

    function pump() {
        if (!enabled || !listenerReady || !worker.running || active)
            return;
        while (queue.length) {
            const next = queue[0];
            queue = queue.slice(1);
            if (Date.now() - next.admitted > 10000) {
                errorText = "Queued Keylight command expired; not sent.";
                console.warn("harmony-panel: domain=keylight event=queue_expired id=" + next.id);
                commandFinished(next.id, false);
                continue;
            }
            active = next;
            errorText = "";
            worker.write(JSON.stringify({
                version: 1,
                id: next.id,
                action: next.action,
                value: next.value
            }) + "\n");
            watchdog.restart();
            break;
        }
    }

    function discard(reason) {
        errorText = reason;
        const dropped = (active ? [active] : []).concat(queue);
        active = null;
        queue = [];
        listenerReady = false;
        watchdog.stop();
        for (const request of dropped) {
            console.warn("harmony-panel: domain=keylight event=request_discarded id=" + request.id + " reason=" + reason);
            commandFinished(request.id, false);
        }
    }

    function invalidate(reason) {
        failed = true;
        discard(reason);
        console.warn("harmony-panel: domain=keylight event=listener_invalid reason=" + reason);
        if (worker.running) {
            worker.signal(15);
            killDeadline.restart();
        }
    }

    function receive(line) {
        if (!enabled || failed || !worker.running)
            return;
        let reply;
        try {
            reply = JSON.parse(line);
        } catch (error) {
            invalidate("invalid_protocol");
            return;
        }
        if (!reply || reply.version !== 1) {
            invalidate("invalid_protocol");
            return;
        }
        if (!listenerReady && !active && reply.ready === true) {
            listenerReady = true;
            errorText = "";
            watchdog.stop();
            return;
        }
        if (!active || reply.id !== active.id || typeof reply.ok !== "boolean") {
            invalidate("invalid_protocol");
            return;
        }
        watchdog.stop();
        const id = active.id;
        active = null;
        if (!reply.ok) {
            errorText = String(reply.error || "Keylight command failed");
            // Dependent queued toggles/steps must not follow ambiguous failure.
            const dropped = queue;
            queue = [];
            for (const request of dropped) {
                console.warn("harmony-panel: domain=keylight event=request_discarded id=" + request.id + " reason=prior_failure");
                commandFinished(request.id, false);
            }
            console.warn("harmony-panel: domain=keylight event=operation_failed id=" + id + " error=" + errorText);
        }
        commandFinished(id, reply.ok);
        pump();
    }

    onEnabledChanged: {
        retry.stop();
        if (!enabled)
            discard("disabled");
        worker.running = enabled;
    }

    IpcHandler {
        target: "keylight"
        function ready(): bool {
            return root.listenerReady;
        }
        function command(action: string, value: int): string {
            const reply = root.command(action, value);
            if (reply !== "accepted")
                console.warn("harmony-panel: domain=keylight event=admission_failed action=" + action + " value=" + value + " reply=" + reply);
            return reply;
        }
    }
    Process {
        id: worker
        command: ["/usr/bin/python3", "-B", root.helperPath, "--implementation", root.implementationPath]
        stdinEnabled: true
        running: root.enabled
        onStarted: {
            root.failed = false;
            watchdog.restart();
        }
        onRunningChanged: if (!running) {
            root.discard("listener_unavailable");
            killDeadline.stop();
            if (root.enabled)
                retry.restart();
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel keylight:", line)
        }
        onExited: (code, status) => {
            if (root.enabled)
                console.warn("harmony-panel: domain=keylight event=listener_exit code=" + code + " status=" + status);
        }
    }
    Timer {
        id: watchdog
        interval: root.listenerReady ? 12000 : 2000
        onTriggered: root.invalidate(root.active ? "operation_deadline" : "startup_deadline")
    }
    Timer {
        id: killDeadline
        interval: 1000
        onTriggered: if (worker.running)
            worker.signal(9)
    }
    Timer {
        id: retry
        interval: 1000
        onTriggered: if (root.enabled)
            worker.running = true
    }
}
