import QtQuick
import Quickshell
import Quickshell.Io

// One resident monitor per panel process, shared by all outputs.
Scope {
    id: root
    required property string helperPath
    property BackendHost backend: null
    property bool active: false
    property var legacySnapshot: null
    readonly property var snapshot: backend ? backend.stats : legacySnapshot
    readonly property real cpu: snapshot?.cpu ?? NaN
    readonly property real memory: snapshot?.memory ?? NaN
    readonly property real temperature: snapshot?.temperature ?? NaN
    readonly property real temperatureHigh: snapshot?.temperatureHigh ?? NaN
    readonly property real disk: snapshot?.disk ?? NaN
    readonly property real uptimeSeconds: snapshot?.uptimeSeconds ?? NaN

    function receive(line) {
        try {
            const value = JSON.parse(line);
            if (value.version !== 1)
                throw new Error("unsupported version");
            for (const key of ["cpu", "memory", "temperature", "temperatureHigh", "disk", "uptimeSeconds"]) {
                if (value[key] !== null && !Number.isFinite(value[key]))
                    throw new Error("invalid " + key);
            }
            legacySnapshot = value;
            watchdog.restart();
        } catch (error) {
            console.warn("harmony-panel: operation=system_snapshot error=" + error);
        }
    }

    onActiveChanged: if (worker.running)
        worker.write(active ? "1" : "0")

    Process {
        id: worker
        command: ["python3", "-B", root.helperPath]
        stdinEnabled: true
        running: !root.backend
        onStarted: {
            watchdog.restart();
            if (root.active)
                write("1");
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel system:", line.slice(0, 256))
        }
        onRunningChanged: if (!running && !root.backend) {
            watchdog.stop();
            root.legacySnapshot = null;
            console.warn("harmony-panel: operation=system_monitor reason=stopped");
            retry.restart();
        }
    }
    Timer {
        id: watchdog
        // Even when hidden, CPU samples arrive every 15 seconds.
        interval: 35000
        onTriggered: {
            console.warn("harmony-panel: operation=system_monitor reason=timeout");
            root.legacySnapshot = null;
            worker.signal(9);
        }
    }
    Timer {
        id: retry
        interval: 5000
        onTriggered: if (!root.backend)
            worker.running = true
    }
}
