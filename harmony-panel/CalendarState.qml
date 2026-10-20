import QtQuick
import Quickshell
import Quickshell.Io
import "Calendar.js" as Calendar

Scope {
    id: root
    property string helperPath: Quickshell.shellPath("calendar_monitor.py")
    property date now: new Date(NaN)
    property bool active: true
    property bool closing: false
    property int requestId: 0
    property string first: ""
    property string last: ""
    property int failures: 0
    property bool warned: false
    property var snapshot: ({
            first: "",
            last: "",
            status: "unavailable",
            events: []
        })

    function requestRange(date) {
        const begin = Calendar.dateKey(date);
        const end = Calendar.dateKey(Calendar.addDays(date, 42));
        if (!active || !begin || (begin === first && end === last))
            return;
        first = begin;
        last = end;
        requestId = (requestId + 1) % 2147483647;
        snapshot = {
            first: first,
            last: last,
            status: "unavailable",
            events: []
        };
        sendRange.restart();
    }
    function send() {
        if (worker.running && first) {
            worker.write(JSON.stringify({
                version: 1,
                op: "range",
                id: requestId,
                first: first,
                last: last
            }) + "\n");
            deadline.interval = 35000;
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
        interval: 150
        onTriggered: root.send()
    }
    Process {
        id: worker
        command: ["python3", "-B", root.helperPath]
        stdinEnabled: true
        running: root.active
        onStarted: root.send()
        onRunningChanged: if (!running && !root.closing && root.active) {
            deadline.stop();
            killDeadline.stop();
            root.failed();
            // Without the registry watcher, source/account membership is unknown.
            root.snapshot = {
                first: root.first,
                last: root.last,
                status: "unavailable",
                events: []
            };
            root.failures = Math.min(root.failures + 1, 6);
            retry.restart();
        }
        stdout: SplitParser {
            onRead: line => {
                try {
                    if (line.length > 1048576)
                        throw new Error("Response limit");
                    const value = JSON.parse(line);
                    if (!Calendar.validSnapshot(value))
                        throw new Error("Invalid response");
                    if (value.id !== root.requestId || value.first !== root.first || value.last !== root.last)
                        return;
                    root.snapshot = value;
                    // The helper also enforces a 25s per-query deadline.
                    deadline.interval = 95000;
                    deadline.restart();
                    if (value.status === "ready") {
                        root.failures = 0;
                        root.warned = false;
                    }
                } catch (error) {
                    root.failed();
                    worker.signal(15);
                    killDeadline.restart();
                }
            }
        }
        stderr: SplitParser {
            // No native output, event fields or exception messages reach logs.
            onRead: line => root.failed()
        }
    }
    Timer {
        id: deadline
        interval: 35000
        onTriggered: {
            root.failed();
            worker.signal(15);
            killDeadline.restart();
        }
    }
    Timer {
        id: killDeadline
        interval: 1000
        onTriggered: if (worker.running)
            worker.signal(9)
    }
    Timer {
        id: retry
        interval: Math.min(60000, 1000 * Math.pow(2, root.failures))
        onTriggered: if (root.active && !root.closing)
            worker.running = true
    }
}
