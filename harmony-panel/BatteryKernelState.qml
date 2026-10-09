import QtQuick
import Quickshell
import Quickshell.Io
import "BatteryKernel.js" as Kernel

Scope {
    id: root
    // Injectable only for offline filesystem fixtures; production uses sysfs.
    property string supplyRoot: "/sys/class/power_supply"
    property int pollInterval: 5000
    property int deadlineInterval: 3000
    property bool enabled: true
    readonly property var snapshot: state.snapshot
    readonly property string errorText: state.errorText
    readonly property bool busy: state.busy

    function fail(reason) {
        state.snapshot = Kernel.unknown();
        const message = "Harmony battery hold path=" + supplyRoot + " " + reason;
        if (state.errorText !== message)
            console.warn(message);
        state.errorText = message;
    }

    function refresh() {
        if (!enabled || state.busy || discovery.running)
            return;
        state.busy = true;
        state.expired = false;
        state.names = [];
        state.supplies = [];
        state.index = 0;
        state.discoveryError = "";
        deadline.restart();
        discovery.running = true;
    }

    function finish() {
        deadline.stop();
        state.busy = false;
    }

    function readNext() {
        if (!state.busy)
            return;
        if (state.expired || !enabled) {
            finish();
            return;
        }
        if (state.index === state.names.length) {
            try {
                state.snapshot = Kernel.snapshot(state.supplies);
                if (state.errorText)
                    console.info("Harmony battery hold recovered path=" + supplyRoot);
                state.errorText = "";
            } catch (error) {
                fail(String(error));
            }
            finish();
            return;
        }
        // FileView's loaded callback precedes its internal operation cleanup.
        // readNext is deferred from that callback, so reads never overlap.
        const path = supplyRoot + "/" + state.names[state.index] + "/uevent";
        if (file.path === path)
            file.reload();
        else
            file.path = path;
    }

    onEnabledChanged: {
        if (!enabled) {
            state.snapshot = Kernel.unknown();
            state.expired = true;
            if (discovery.running)
                discovery.running = false;
        } else {
            refresh();
        }
    }
    Component.onCompleted: refresh()
    Component.onDestruction: {
        // Unload cancels/disowns the read without waiting on kernel I/O.
        file.path = "";
        discovery.running = false;
    }

    QtObject {
        id: state
        property var snapshot: Kernel.unknown()
        property string errorText: ""
        property bool busy: false
        property bool expired: false
        property var names: []
        property var supplies: []
        property int index: 0
        property string discoveryError: ""
    }

    Process {
        id: discovery
        // Follow sysfs class symlinks, but never recurse into devices.
        command: ["timeout", "--kill-after=1s", "2s", "find", "-L", root.supplyRoot, "-mindepth", "1", "-maxdepth", "1", "-type", "d", "-printf", "%f\n"]
        stdout: SplitParser {
            onRead: name => {
                if (state.names.length >= 64 || !/^[A-Za-z0-9_.:-]+$/.test(name) || name === "." || name === "..") {
                    state.discoveryError = "invalid or oversized supply inventory";
                    return;
                }
                state.names.push(name);
            }
        }
        stderr: SplitParser {
            onRead: line => state.discoveryError = "supply discovery: " + line.slice(0, 512)
        }
        onRunningChanged: {
            if (!running && state.busy)
                Qt.callLater(root.discoveryStopped);
        }
        // Quickshell's metadata omits QProcess::ExitStatus.
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 || exitStatus !== 0)
                state.discoveryError = "supply discovery exit=" + exitCode + " status=" + exitStatus;
        }
        // qmllint enable signal-handler-parameters
    }

    function discoveryStopped() {
        if (!state.busy)
            return;
        if (state.expired || !enabled) {
            finish();
            return;
        }
        if (state.discoveryError || !state.names.length) {
            fail(state.discoveryError || "empty supply inventory or discovery did not start");
            finish();
        } else {
            readNext();
        }
    }

    FileView {
        id: file
        preload: true
        blockLoading: false
        blockAllReads: false
        printErrors: false
        // sysfs notifications are not ordinary file writes; use serialized polling.
        watchChanges: false
        onLoaded: {
            if (!state.expired && root.enabled) {
                try {
                    state.supplies.push(Kernel.supply(text()));
                    state.index++;
                } catch (error) {
                    root.fail(state.names[state.index] + ": " + String(error));
                    state.expired = true;
                }
            }
            Qt.callLater(root.readNext);
        }
        onLoadFailed: error => {
            if (!state.expired && root.enabled)
                root.fail(state.names[state.index] + ": " + FileViewError.toString(error));
            state.expired = true;
            Qt.callLater(root.readNext);
        }
    }

    Timer {
        interval: root.pollInterval
        running: root.enabled
        repeat: true
        onTriggered: root.refresh()
    }
    Timer {
        id: deadline
        interval: root.deadlineInterval
        onTriggered: {
            state.expired = true;
            root.fail("snapshot deadline exceeded");
            // Do not queue more FileView work while a kernel read is outstanding.
            // Failed process start has no outstanding I/O and can be retried.
            if (discovery.running)
                // Let timeout forward TERM and enforce its group kill grace.
                discovery.running = false;
            else if (!state.names.length)
                root.finish();
        }
    }
}
