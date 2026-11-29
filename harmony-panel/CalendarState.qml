import QtQuick
import Quickshell
import Quickshell.Io
import "Calendar.js" as Calendar

Scope {
    id: root
    property string helperPath: Quickshell.shellPath("calendar_monitor.py")
    property date now: new Date(NaN)
    property bool active: true
    property bool protocolV2: true
    property bool monthFadeTogether: true
    property bool closing: false
    property bool stopping: false
    property int requestId: 0
    property string first: ""
    property string last: ""
    property int failures: 0
    property bool warned: false
    property string lastCode: ""
    property string terminalCode: ""
    property var rangeCache: []
    property var preloadCache: []
    property double preloadGeneration: -1
    property int replyDeadlineMs: 35000
    property int idleDeadlineMs: 95000
    property int sendDelayMs: 150
    property int retryBaseMs: 1000
    property int retryMaximumMs: 60000
    property int killDeadlineMs: 1000
    property var snapshot: Calendar.emptySnapshot("", "", protocolV2 ? "loading" : "unavailable")
    readonly property var eventState: Calendar.snapshotState(snapshot)

    function waitingSnapshot(reason = "") {
        const unavailable = !protocolV2 || failures >= 3 || !!terminalCode;
        return Calendar.emptySnapshot(first, last, unavailable ? "unavailable" : "loading", terminalCode || (failures >= 3 ? "bridge_unavailable" : reason));
    }
    function requestRange(date) {
        const begin = Calendar.dateKey(date);
        const end = Calendar.dateKey(Calendar.addDays(date, 42));
        if (!active || !begin || !Calendar.supportedRange(date) || (begin === first && end === last))
            return;
        first = begin;
        last = end;
        requestId = (requestId + 1) % 2147483647;
        const held = protocolV2 ? Calendar.heldRange(rangeCache, first, last) || Calendar.heldRange(preloadCache, first, last) : null;
        preloadGeneration = -1;
        snapshot = held ? Object.assign({}, held, {
            id: requestId
        }) : waitingSnapshot();
        if (held)
            rangeCache = Calendar.cacheRange(rangeCache, held);
        if (protocolV2)
            send();
        else
            sendRange.restart();
    }
    function send() {
        if (worker.running && !stopping && first) {
            worker.write(JSON.stringify({
                version: protocolV2 ? 2 : 1,
                op: "range",
                id: requestId,
                first: first,
                last: last
            }) + "\n");
            deadline.interval = replyDeadlineMs;
            deadline.restart();
        }
    }
    function failed() {
        snapshot = {
            first: snapshot.first,
            last: snapshot.last,
            status: snapshot.events.length ? "stale" : "unavailable",
            events: snapshot.events
        };
        if (!warned) {
            console.warn("harmony-panel: calendar reader unavailable");
            warned = true;
        }
    }
    function logCode(code) {
        if (!Calendar.validReason(code))
            code = "invalid_response";
        if (code !== lastCode) {
            console.warn("harmony-panel: calendar " + code);
            lastCode = code;
        }
    }
    function clearCaches() {
        rangeCache = [];
        preloadCache = [];
        preloadGeneration = -1;
    }
    function interrupt(code) {
        if (stopping)
            return;
        logCode(code);
        stopping = true;
        deadline.stop();
        sendRange.stop();
        clearCaches();
        if (protocolV2)
            snapshot = waitingSnapshot();
        else
            failed();
        worker.signal(15);
        killDeadline.restart();
    }
    function receive(value) {
        if (!Calendar.validSnapshot(value) || value.version !== (protocolV2 ? 2 : 1))
            throw new Error("Invalid response");
        if (protocolV2 && value.preload === true) {
            // A speculative reply is never a foreground observation or heartbeat.
            // Accept it only after that request's ready frame, in the same epoch.
            if (value.id === requestId && preloadGeneration >= 0 && value.generation === preloadGeneration && !terminalCode) {
                const date = new Date(value.first + "T12:00:00");
                if (!Calendar.supportedRange(date) || Calendar.dateKey(date) !== value.first || Calendar.dateKey(Calendar.addDays(date, 42)) !== value.last)
                    throw new Error("Invalid preload range");
                preloadCache = Calendar.cachePreload(preloadCache, value);
            }
            return;
        }
        if (protocolV2 && ["sources_changed", "events_changed"].includes(value.reason)) {
            // A same-range event refresh invalidates navigation caches, not the
            // displayed observation. Source changes must still retire private data.
            const refreshing = value.reason === "events_changed" && value.id === requestId && value.first === first && value.last === last && ["ready", "stale"].includes(snapshot.status);
            clearCaches();
            if (!refreshing)
                snapshot = waitingSnapshot(value.reason);
        }
        if (value.id !== requestId || value.first !== first || value.last !== last)
            return;
        if (protocolV2) {
            if (value.status !== "loading")
                terminalCode = Calendar.terminalReason(value.reason) ? value.reason : "";
            if (terminalCode)
                clearCaches();
            if (terminalCode || failures >= 3 && value.status === "loading")
                snapshot = waitingSnapshot();
            else if (value.status !== "loading" || !["ready", "stale"].includes(snapshot.status))
                snapshot = value;
            if (!terminalCode)
                rangeCache = Calendar.cacheRange(rangeCache, value);
            if (value.status === "ready" && !terminalCode) {
                preloadGeneration = value.generation ?? -1;
                preloadCache = Calendar.cachePreload(preloadCache, value);
            }
        } else {
            snapshot = value;
        }
        deadline.interval = idleDeadlineMs;
        deadline.restart();
        if (value.status === "ready" || protocolV2 && value.status !== "loading") {
            failures = 0;
            warned = false;
        }
        if (value.reason && !["sources_changed", "events_changed"].includes(value.reason))
            logCode(value.reason);
    }
    Component.onDestruction: {
        closing = true;
        retry.stop();
        worker.running = false;
    }
    Timer {
        // Prewarm once without holding startup or the first popover open.
        interval: 1000
        running: root.active
        onTriggered: if (!root.first && !isNaN(root.now.getTime()))
            root.requestRange(Calendar.gridStart(root.now, Qt.locale().firstDayOfWeek))
    }
    Timer {
        id: sendRange
        interval: root.sendDelayMs
        onTriggered: root.send()
    }
    Process {
        id: worker
        command: ["python3", "-B", root.helperPath]
        stdinEnabled: true
        running: root.active
        onStarted: {
            root.stopping = false;
            sendRange.stop();
            root.send();
        }
        onRunningChanged: if (!running && !root.closing) {
            deadline.stop();
            killDeadline.stop();
            if (!root.protocolV2)
                root.failed();
            // Without the registry watcher, source/account membership is unknown.
            root.clearCaches();
            root.failures = Math.min(root.failures + 1, 6);
            root.snapshot = root.waitingSnapshot();
            if (root.active)
                retry.restart();
        }
        stdout: SplitParser {
            onRead: line => {
                if (root.stopping)
                    return;
                try {
                    if (line.length > 1048576)
                        throw new Error("Response limit");
                    root.receive(JSON.parse(line));
                } catch (error) {
                    root.interrupt("invalid_response");
                }
            }
        }
        stderr: SplitParser {
            // No native output, event fields or exception messages reach logs.
            onRead: line => {
                if (root.stopping)
                    return;
                try {
                    if (line.length > 256)
                        throw new Error("Diagnostic limit");
                    const value = JSON.parse(line);
                    if (Object.keys(value).join(",") !== "operation" || !Calendar.validReason(value.operation))
                        throw new Error("Invalid diagnostic");
                    root.logCode(value.operation);
                    if (root.protocolV2 && Calendar.terminalReason(value.operation)) {
                        root.terminalCode = value.operation;
                        root.clearCaches();
                        root.snapshot = Calendar.emptySnapshot(root.first, root.last, "unavailable", value.operation);
                    } else if (!root.protocolV2) {
                        root.failed();
                    }
                } catch (error) {
                    root.interrupt("invalid_response");
                }
            }
        }
    }
    Timer {
        id: deadline
        interval: root.replyDeadlineMs
        onTriggered: root.interrupt("query_timeout")
    }
    Timer {
        id: killDeadline
        interval: root.killDeadlineMs
        onTriggered: if (worker.running)
            worker.signal(9)
    }
    Timer {
        id: retry
        interval: Math.min(root.retryMaximumMs, root.retryBaseMs * Math.pow(2, root.failures))
        onTriggered: if (root.active && !root.closing)
            worker.running = true
    }
}
