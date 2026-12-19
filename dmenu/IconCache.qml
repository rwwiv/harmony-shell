import QtQuick
import Quickshell
import Quickshell.Io
import "Icons.js" as Icons

Scope {
    id: root
    property bool active: true
    property bool opened: false
    property var names: []
    property var initialLooseIcons: ({})
    property list<string> command: ["harmony-launcher", "--refresh-icons"]
    property list<string> watchCommand: ["harmony-launcher", "--watch-icons"]
    property int intervalMs: 60000
    property int debounceMs: 500
    property int timeoutMs: 5000
    property bool rendering: false
    readonly property bool busy: rendering || monitor.running
    property bool dirty: true
    property var snapshot: null
    property var pending: null
    property string fingerprint: ""
    property bool cancelled: false
    property bool timedOut: false
    property var requestedNames: []

    function resolveBadge(name) {
        if (!name)
            return "";
        const loose = snapshot ? snapshot.loose : initialLooseIcons;
        const themed = snapshot?.themed[name] || Quickshell.iconPath(name, true);
        return themed || (Object.prototype.hasOwnProperty.call(loose, name) ? loose[name] : "");
    }

    function resolve(icon) {
        return Icons.resolve(icon, name => {
            if (snapshot && Object.prototype.hasOwnProperty.call(snapshot.themed, name))
                return snapshot.themed[name];
            return Quickshell.iconPath(name, true);
        }, snapshot ? snapshot.loose : initialLooseIcons);
    }

    function refresh() {
        if (!active || rendering || debounce.running)
            return;
        dirty = false;
        requestedNames = Array.from(new Set(names.concat(["application-x-executable", "text-x-generic", "accessories-calculator"]))).sort();
        cancelled = false;
        timedOut = false;
        worker.startedSuccessfully = false;
        worker.stdinEnabled = true;
        rendering = true;
        deadline.restart();
        worker.running = true;
    }

    function invalidate() {
        dirty = true;
        if (active)
            debounce.restart();
    }

    function startMonitor() {
        if (active && !monitor.running && watchCommand.length > 0)
            monitor.running = true;
    }

    function applyPending() {
        if (opened || !active || pending === null)
            return;
        const next = JSON.stringify(pending);
        if (next !== fingerprint) {
            fingerprint = next;
            snapshot = pending;
        }
        pending = null;
    }

    function finish(exitCode, exitStatus) {
        deadline.stop();
        if (!cancelled && !timedOut) {
            try {
                if (exitCode !== 0 || exitStatus !== 0)
                    throw new Error("worker exitCode=" + exitCode + " exitStatus=" + exitStatus);
                if (output.text.length > 32 * 1024 * 1024)
                    throw new Error("response exceeds 32 Mi characters");
                const result = JSON.parse(output.text);
                for (const field of ["themed", "loose"]) {
                    const values = result[field];
                    if (!values || typeof values !== "object" || Array.isArray(values) || !Object.values(values).every(value => typeof value === "string"))
                        throw new Error("invalid " + field + " map");
                }
                if (!requestedNames.every(name => Object.prototype.hasOwnProperty.call(result.themed, name)))
                    throw new Error("incomplete themed map");
                pending = result;
                applyPending();
            } catch (error) {
                dirty = true;
                console.error("harmony-launcher: icon refresh failed; retaining previous icons:", error.message);
                rendering = false;
                return;
            }
        }
        rendering = false;
        if (!cancelled && !timedOut && dirty)
            Qt.callLater(refresh);
    }

    Component.onCompleted: {
        Qt.callLater(startMonitor);
        invalidate();
    }
    onNamesChanged: invalidate()
    onOpenedChanged: applyPending()
    onActiveChanged: {
        if (active) {
            Qt.callLater(startMonitor);
            invalidate();
        } else {
            debounce.stop();
            pending = null;
            cancelled = true;
            if (worker.running)
                worker.signal(9);
            if (monitor.running)
                monitor.signal(9);
        }
    }

    Timer {
        id: debounce
        interval: root.debounceMs
        onTriggered: root.refresh()
    }
    Timer {
        interval: root.intervalMs
        running: root.active
        repeat: true
        onTriggered: {
            root.startMonitor();
            if (root.dirty)
                root.refresh();
        }
    }
    Timer {
        id: deadline
        interval: root.timeoutMs
        onTriggered: {
            root.timedOut = true;
            root.dirty = true;
            console.error("harmony-launcher: icon refresh timed out; retaining previous icons; timeoutMs:", root.timeoutMs);
            worker.signal(9);
        }
    }
    Process {
        id: worker
        command: root.command
        stdinEnabled: true
        property bool startedSuccessfully: false
        onStarted: {
            startedSuccessfully = true;
            write(JSON.stringify(root.requestedNames) + "\n");
            stdinEnabled = false;
        }
        onRunningChanged: {
            if (!running) {
                Qt.callLater(() => {
                    if (root.rendering && !worker.running && !worker.startedSuccessfully)
                        root.finish(-1, -1);
                });
            }
        }
        stdout: StdioCollector {
            id: output
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-launcher icon refresh:", line)
        }
        // Installed metadata omits QProcess::ExitStatus's enum type.
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => root.finish(exitCode, exitStatus)
        // qmllint enable signal-handler-parameters
    }

    Process {
        id: monitor
        command: root.watchCommand
        stdout: SplitParser {
            onRead: line => {
                if (line === "changed")
                    root.invalidate();
                else
                    console.error("harmony-launcher: invalid icon watcher response:", line);
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-launcher icon watcher:", line)
        }
        onRunningChanged: {
            if (!running && root.active)
                console.error("harmony-launcher: icon watcher stopped; retrying in", root.intervalMs, "ms");
        }
    }
}
