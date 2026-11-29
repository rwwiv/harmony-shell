import QtQuick
import Quickshell
import Quickshell.Io

// The first backlight device (laptop panel), read from sysfs and set with brightnessctl.
Scope {
    id: root
    property string device: ""
    property real level: NaN
    property real maximum: NaN
    readonly property bool available: device.length > 0 && maximum > 0
    readonly property real fraction: available ? Math.max(0, Math.min(1, level / maximum)) : 0
    property real pending: -1
    property string errorText: ""

    function refresh() {
        if (device)
            current.reload();
    }
    // Coalesces slider drags: the latest value is applied when the last write finishes.
    function set(value) {
        pending = Math.max(0.01, Math.min(1, value));
        level = pending * maximum;
        flush();
    }
    function flush() {
        if (pending < 0 || writer.running)
            return;
        writer.command = ["brightnessctl", "--quiet", "--device=" + device, "set", Math.round(pending * 100) + "%"];
        pending = -1;
        writer.running = true;
    }

    Process {
        running: true
        command: ["sh", "-c", "ls /sys/class/backlight | head -n 1"]
        stdout: SplitParser {
            onRead: line => root.device = line.trim()
        }
    }
    FileView {
        path: root.device ? "/sys/class/backlight/" + root.device + "/max_brightness" : ""
        printErrors: false
        watchChanges: false
        onLoaded: root.maximum = Number(text())
    }
    FileView {
        id: current
        path: root.device ? "/sys/class/backlight/" + root.device + "/brightness" : ""
        printErrors: false
        // sysfs doesn't notify; the menu refreshes on open.
        watchChanges: false
        onLoaded: if (root.pending < 0 && !writer.running)
            root.level = Number(text())
    }
    Process {
        id: writer
        stderr: SplitParser {
            onRead: line => root.errorText = "Couldn't set brightness."
        }
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                root.errorText = "Couldn't set brightness.";
                console.warn("harmony-panel brightness: brightnessctl exit=" + exitCode);
            } else {
                root.errorText = "";
            }
            root.flush();
        }
        // qmllint enable signal-handler-parameters
    }
}
