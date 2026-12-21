import QtQuick
import Quickshell
import Quickshell.Io

// The first backlight device (laptop panel), read from sysfs and set with brightnessctl.
Scope {
    id: root
    property string device: ""
    property real level: NaN
    property real maximum: NaN
    readonly property bool available: device.length > 0 && Number.isFinite(maximum) && maximum > 0 && Number.isFinite(level)
    readonly property real fraction: pending >= 0 ? pending : writing >= 0 ? writing : available ? Math.min(1, level / maximum) : 0
    property real writing: -1
    property real pending: -1
    property string errorText: ""

    function refresh() {
        if (device && pending < 0 && writing < 0)
            current.reload();
    }
    // Coalesces slider drags: the latest value is applied when the last write finishes.
    function set(value) {
        if (!available || !Number.isFinite(value))
            return;
        pending = Math.max(0.01, Math.min(1, value));
        flush();
    }
    function flush() {
        if (pending < 0 || writing >= 0)
            return;
        writing = Math.round(pending * 100) / 100;
        pending = -1;
        errorText = "";
        writer.run(["brightnessctl", "--quiet", "--device=" + device, "set", Math.round(writing * 100) + "%"]);
    }
    function finish(success) {
        if (writing < 0)
            return;
        if (success)
            level = writing * maximum;
        else
            errorText = "Couldn't set brightness.";
        writing = -1;
        if (pending >= 0)
            Qt.callLater(flush);
        else
            refresh();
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
        property bool readFailed: false

        function reportReadFailure(error) {
            if (!readFailed)
                console.warn("harmony-panel brightness: read failed", root.device, error);
            readFailed = true;
        }

        path: root.device ? "/sys/class/backlight/" + root.device + "/brightness" : ""
        printErrors: false
        watchChanges: false
        onLoaded: {
            const value = text().trim();
            if (!/^\d+$/.test(value)) {
                reportReadFailure("invalid value");
                return;
            }
            readFailed = false;
            if (root.pending < 0 && root.writing < 0)
                root.level = Number(value);
        }
        onLoadFailed: error => reportReadFailure(error)
    }
    CommandRunner {
        id: writer
        operation: "set brightness"
        timeoutSeconds: 2
        onFinished: success => root.finish(success)
    }
}
