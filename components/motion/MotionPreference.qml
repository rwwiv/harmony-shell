pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// One preference per process. Never delay mapping or input on portal startup.
QtObject {
    id: root
    readonly property bool forced: Quickshell.env("HARMONY_REDUCED_MOTION") === "1"
    readonly property bool animationsEnabled: !forced && !reduced
    property bool reduced: false
    property bool dirty: false
    readonly property string service: "org.freedesktop.portal.Desktop"
    readonly property string path: "/org/freedesktop/portal/desktop"

    function refresh() {
        if (forced)
            return;
        dirty = true;
        if (!reader.running) {
            dirty = false;
            reader.running = true;
        }
    }
    Component.onCompleted: refresh()

    property Process reader: Process {
        command: ["timeout", "--kill-after=1s", "3s", "gdbus", "call", "--session",
            "--dest", root.service, "--object-path", root.path,
            "--method", "org.freedesktop.portal.Settings.ReadOne", "org.freedesktop.appearance", "reduced-motion"]
        stdout: StdioCollector { id: reply }
        stderr: StdioCollector { id: errors }
        onExited: (code, status) => {
            if (root.dirty) {
                Qt.callLater(root.refresh);
                return;
            }
            const result = /^\(<uint32 (\d+)>,\)$/.exec(reply.text.trim());
            if (code === 0 && status === 0 && result) {
                root.reduced = result[1] === "1";
            } else if (/NotFound|UnknownMethod|UnknownInterface|ServiceUnknown/.test(errors.text)) {
                root.reduced = false;
            } else {
                console.warn("harmony motion: portal read failed exit=" + code, errors.text.trim());
                root.retry.restart();
            }
        }
    }
    property Process monitor: Process {
        running: !root.forced
        command: ["env", "LC_ALL=C", "gdbus", "monitor", "--session", "--dest", root.service, "--object-path", root.path]
        stdout: SplitParser {
            onRead: line => {
                // The signal invalidates the read. Never parse arbitrary signal
                // payloads as a preference, including after portal replacement.
                if (line.includes("org.freedesktop.portal.Settings.SettingChanged") && line.includes("org.freedesktop.appearance") && line.includes("reduced-motion")
                        || line.startsWith("The name " + root.service + " is owned by "))
                    root.refresh();
            }
        }
        onExited: code => {
            console.warn("harmony motion: portal monitor stopped exit=" + code);
            root.retry.restart();
        }
    }
    property Timer retry: Timer {
        interval: 15000
        onTriggered: {
            if (!root.forced && !root.monitor.running)
                root.monitor.running = true;
            root.refresh();
        }
    }
}
