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
        const match = /'([^']*)'/.exec(line);
        return match ? match[1] : "";
    }
    function set(next) {
        if (writer.running || next === scheme)
            return;
        scheme = next;
        writer.command = ["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", next];
        writer.running = true;
    }

    property Process reader: Process {
        running: root.running
        command: ["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"]
        stdout: SplitParser {
            onRead: line => {
                const value = root.parse(line);
                if (value)
                    root.scheme = value;
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0)
                console.warn("harmony color scheme: gsettings get exit=" + exitCode);
        }
        // qmllint enable signal-handler-parameters
    }
    property Process monitor: Process {
        running: root.running
        command: ["gsettings", "monitor", "org.gnome.desktop.interface", "color-scheme"]
        stdout: SplitParser {
            onRead: line => {
                const value = root.parse(line);
                if (value)
                    root.scheme = value;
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
            root.reader.running = true;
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
    property Process writer: Process {
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                console.warn("harmony color scheme: gsettings set exit=" + exitCode);
                // Reread so the optimistic value can't outlive a failed write.
                root.reader.running = true;
            }
        }
        // qmllint enable signal-handler-parameters
    }
}
