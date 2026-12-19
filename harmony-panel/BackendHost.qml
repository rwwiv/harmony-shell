import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    required property string helperPath
    property bool enabled: false
    property bool statsActive: false
    property var stats: null

    readonly property string runtimeDirectory: Quickshell.env("XDG_RUNTIME_DIR") || ""
    property string endpoint: ""
    property string epoch: ""
    property int revision: -1
    property int sequence: 0
    property int pingId: 0
    property int activityId: 0
    property int expiredActivityId: 0
    property bool sentActivity: false
    property bool failed: false

    function fail(reason) {
        if (failed || !enabled)
            return;
        failed = true;
        console.error("harmony-shell: operation=backend reason=" + reason);
        Qt.callLater(() => Qt.exit(1));
    }

    function send(fields) {
        link.write(JSON.stringify(Object.assign({version: 1}, fields)) + "\n");
        link.flush();
    }

    function pushActivity() {
        if (!epoch || activityId || statsActive === sentActivity)
            return;
        activityId = ++sequence;
        sentActivity = statsActive;
        send({
            type: "request",
            id: activityId,
            capability: "system.stats",
            operation: "setActive",
            timeoutMs: 5000,
            args: {active: sentActivity}
        });
        activityDeadline.restart();
    }

    function readSnapshot(message) {
        if (message.capability !== "system.stats" || message.epoch !== epoch
                || !Number.isSafeInteger(message.revision))
            throw new Error("invalid snapshot");
        if (message.revision <= revision)
            return;
        if (message.status === "ready") {
            for (const key of ["cpu", "memory", "temperature", "temperatureHigh", "disk", "uptimeSeconds"]) {
                const value = message.data?.[key];
                if (value !== null && !Number.isFinite(value))
                    throw new Error("invalid statistic");
            }
            stats = message.data;
            statsDeadline.restart();
        } else if (message.status === "unavailable" || message.status === "stale") {
            stats = null;
            statsDeadline.stop();
        } else {
            throw new Error("invalid snapshot status");
        }
        revision = message.revision;
    }

    function receive(line) {
        try {
            if (line.length > 65535)
                throw new Error("oversized response");
            const message = JSON.parse(line);
            if (message.version !== 1)
                throw new Error("version mismatch");
            if (!epoch) {
                if (message.type !== "hello" || !/^[0-9a-f]{32}$/.test(message.epoch))
                    throw new Error("invalid handshake");
                epoch = message.epoch;
                startup.stop();
                heartbeat.start();
                send({type: "subscribe", capability: "system.stats"});
                pushActivity();
            } else if (message.type === "snapshot") {
                readSnapshot(message);
            } else if (message.type === "pong" && pingId && message.id === pingId) {
                pingId = 0;
                heartbeatDeadline.stop();
            } else if (activityId && message.id === activityId && message.type === "accepted") {
                // Admission is not completion.
            } else if (activityId && message.id === activityId && message.type === "reply") {
                activityId = 0;
                activityDeadline.stop();
                if (message.ok !== true)
                    console.error("harmony-shell: operation=stats_activity reason=rejected");
                pushActivity();
            } else if (expiredActivityId && message.id === expiredActivityId
                    && (message.type === "accepted" || message.type === "reply")) {
                // A deadline retires this request even if a late response arrives.
            } else {
                throw new Error("unexpected response");
            }
        } catch (_) {
            fail("invalid_protocol");
        }
    }

    onStatsActiveChanged: pushActivity()

    Timer {
        id: startup
        running: root.enabled
        interval: 5000
        onTriggered: root.fail("startup_timeout")
    }
    Timer {
        id: heartbeat
        interval: 5000
        repeat: true
        onTriggered: {
            if (root.pingId) {
                root.fail("heartbeat_timeout");
                return;
            }
            root.pingId = ++root.sequence;
            root.send({type: "ping", id: root.pingId});
            heartbeatDeadline.restart();
        }
    }
    Timer {
        id: heartbeatDeadline
        interval: 5000
        onTriggered: root.fail("heartbeat_timeout")
    }
    Timer {
        id: activityDeadline
        interval: 5000
        onTriggered: {
            // The transport can still be healthy; don't fail the whole shell
            // for a stats-only request.
            root.expiredActivityId = root.activityId;
            root.activityId = 0;
            console.error("harmony-shell: operation=stats_activity reason=timeout");
            root.pushActivity();
        }
    }
    Timer {
        id: statsDeadline
        interval: 35000
        onTriggered: {
            root.stats = null;
            console.error("harmony-shell: operation=system_stats reason=sample_timeout");
        }
    }

    Process {
        command: ["/usr/bin/python3", "-B", root.helperPath]
        stdinEnabled: true // EOF on this pipe ends the child lifetime.
        running: root.enabled
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => root.fail("process_exit code=" + code + " status=" + status)
        // qmllint enable signal-handler-parameters

        stdout: SplitParser {
            onRead: line => {
                try {
                    if (line.length > 4096 || root.endpoint)
                        throw new Error("unexpected startup frame");
                    const ready = JSON.parse(line);
                    if (typeof ready.path !== "string" || !root.runtimeDirectory
                            || !ready.path.startsWith(root.runtimeDirectory + "/harmony-backend-"))
                        throw new Error("invalid backend endpoint");
                    root.endpoint = ready.path;
                    link.connected = true;
                } catch (_) {
                    root.fail("invalid_startup_frame");
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-shell backend:", line.slice(0, 256))
        }
    }

    Socket {
        id: link
        path: root.endpoint
        onConnectionStateChanged: {
            if (connected)
                root.send({type: "hello"});
            else if (root.epoch)
                root.fail("disconnected");
        }
        onError: root.fail("socket_error")
        parser: SplitParser {
            onRead: line => root.receive(line)
        }
    }
}
