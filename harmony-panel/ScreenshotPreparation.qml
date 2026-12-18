import QtQuick
import Quickshell
import Quickshell.Io
import "ScreenshotSnapshot.js" as Snapshot

Scope {
    id: root
    property bool pending: false
    property bool includeNotifications: false
    property bool started: false
    property int attempts: 0
    readonly property bool busy: pending || query.running
    signal ready(var snapshot)
    signal failed(string message)

    function open() {
        if (busy)
            return false;
        pending = true;
        attempts = 0;
        clock.restart();
        deadline.start();
        request();
        return true;
    }
    function request() {
        if (!pending || query.running)
            return;
        started = false;
        attempts++;
        query.running = true;
    }
    function cancel() {
        pending = false;
        poll.stop();
        deadline.stop();
        query.running = false;
    }
    function fail(message) {
        if (!pending)
            return;
        cancel();
        console.error("harmony screenshot prepare:", message);
        failed(message);
    }

    ElapsedTimer {
        id: clock
    }
    Timer {
        id: deadline
        interval: 3000
        onTriggered: root.fail("Compositor snapshot timed out")
    }
    Timer {
        id: poll
        interval: 50
        onTriggered: root.request()
    }
    Process {
        id: query
        command: ["/usr/bin/timeout", "--kill-after=1s", "1s", "/usr/bin/hyprctl", "-j", "--batch", "layers;monitors;clients;cursorpos"]
        onStarted: root.started = true
        onRunningChanged: {
            if (!running && root.pending && !root.started)
                root.fail("Could not start compositor snapshot query");
        }
        stdout: StdioCollector {
            id: reply
        }
        stderr: SplitParser {
            onRead: line => console.error("harmony screenshot prepare:", line)
        }
        onExited: (code, status) => {
            if (!root.pending)
                return;
            if (code !== 0 || status !== 0) {
                root.fail("Compositor snapshot failed (exit " + code + ", status " + status + ")");
                return;
            }
            try {
                const result = Snapshot.snapshot(reply.text, root.includeNotifications);
                if (result.blocked) {
                    if (clock.elapsedMs() >= 2000)
                        root.fail("Capture or notification overlay is still mapped; capture cancelled");
                    else
                        poll.restart();
                    return;
                }
                result.timings = {
                    nativeSnapshotMs: clock.elapsedMs(),
                    attempts: root.attempts
                };
                root.cancel();
                root.ready(result);
            } catch (error) {
                root.fail("Invalid compositor snapshot: " + String(error));
            }
        }
    }
}
