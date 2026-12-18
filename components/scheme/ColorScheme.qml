pragma Singleton
import QtQuick
import Quickshell.Io

// The desktop's light/dark preference (org.gnome.desktop.interface
// color-scheme), watched live; one watcher per process. "light" stays false
// until the first read, so a missing gsettings keeps the dark palette.
// Its own module: Quickshell.Io exists only inside the quickshell binary, so
// only runtime roots import it, never files that qmltestrunner loads.
QtObject {
    id: root
    // "prefer-dark", "prefer-light", "default" or "" before the first read.
    property string scheme: ""
    property string requested: ""
    property string errorText: ""
    readonly property string shown: requested || scheme
    readonly property bool known: scheme.length > 0
    readonly property bool dark: scheme === "prefer-dark"
    readonly property bool light: known && !dark
    property bool running: true
    // One process (the panel) sets this to color_scheme_apply.py, which mirrors
    // every scheme change into GTK, icon and Hyprland settings.
    property string applyHelper: ""

    onSchemeChanged: applyScheme()
    onApplyHelperChanged: applyScheme()
    property bool applyPending: false
    function applyScheme() {
        if (!applyHelper || !known)
            return;
        // A change during a running apply is sent once it exits.
        if (applier.running) {
            applyPending = true;
            return;
        }
        applier.command = ["python3", "-B", applyHelper, light ? "light" : "dark"];
        applier.running = true;
    }

    function parse(line) {
        // `get` prints 'prefer-dark'; `monitor` prints color-scheme: 'prefer-dark'.
        const match = /^(?:color-scheme:\s*)?'(prefer-dark|prefer-light|default)'$/.exec(line.trim());
        return match ? match[1] : "";
    }
    function set(next) {
        if (!running || !known || next === shown || !["prefer-dark", "prefer-light"].includes(next))
            return;
        requested = next;
        errorText = "";
        writeNeeded = true;
        dispatch();
    }

    // Serialize writes and readbacks. Monitor events invalidate a read rather
    // than publishing potentially delayed echoes of a superseded write.
    property bool writeNeeded: false
    property bool readNeeded: false
    property string operation: ""
    function refresh() {
        readNeeded = true;
        dispatch();
    }
    function dispatch() {
        if (!running || operation || (!writeNeeded && !readNeeded))
            return;
        operation = writeNeeded ? "set" : "get";
        const args = ["timeout", "--kill-after=1s", "3s", "gsettings", operation, "org.gnome.desktop.interface", "color-scheme"];
        if (writeNeeded)
            args.push(requested);
        writeNeeded = false;
        readNeeded = false;
        worker.command = args;
        worker.running = true;
    }
    function finish(success, output) {
        if (!operation)
            return;
        const writing = operation === "set";
        operation = "";
        if (!success)
            console.warn("harmony color scheme: gsettings " + (writing ? "set" : "get") + " failed");
        if (writing) {
            readNeeded = true;
            if (!writeNeeded && !success) {
                errorText = "Couldn't save the preference.";
                requested = "";
            }
        } else if (!writeNeeded && !readNeeded) {
            const value = success ? parse(output) : "";
            if (value)
                scheme = value;
            if (requested && requested !== value)
                errorText = "The change wasn't confirmed.";
            requested = "";
            if (!value) {
                if (success)
                    console.warn("harmony color scheme: invalid gsettings readback");
                restart.start();
            }
        }
        Qt.callLater(dispatch);
    }
    Component.onCompleted: refresh()
    onRunningChanged: if (running)
        refresh()
    property Process worker: Process {
        stdout: StdioCollector {
            id: result
        }
        onRunningChanged: if (!running)
            Qt.callLater(checkStopped)
        function checkStopped() {
            if (!running && root.operation)
                root.finish(false, "");
        }
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => root.finish(exitCode === 0 && exitStatus === 0, result.text)
        // qmllint enable signal-handler-parameters
    }
    property Process monitor: Process {
        running: root.running
        command: ["gsettings", "monitor", "org.gnome.desktop.interface", "color-scheme"]
        stdout: SplitParser {
            onRead: line => {
                if (root.parse(line))
                    root.refresh();
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            console.warn("harmony color scheme: gsettings monitor exit=" + exitCode + "; restarting");
            root.restart.start();
        }
        // qmllint enable signal-handler-parameters
    }
    property Timer restart: Timer {
        interval: 5000
        onTriggered: if (root.running) {
            root.refresh();
            if (!root.monitor.running)
                root.monitor.running = true;
        }
    }
    property Process applier: Process {
        stderr: StdioCollector {
            id: applierErrors
        }
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0)
                console.warn("harmony color scheme: apply exit=" + exitCode + " " + applierErrors.text.trim());
            if (root.applyPending) {
                root.applyPending = false;
                root.applyScheme();
            }
        }
        // qmllint enable signal-handler-parameters
    }
}
