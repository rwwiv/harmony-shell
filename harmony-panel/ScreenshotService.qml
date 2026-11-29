import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    required property string helperPath
    property bool active: true
    property string socketPath: ""
    property bool ready: false
    property int failures: 0
    property bool starting: false

    function start() {
        if (!active || worker.running || starting)
            return;
        starting = true;
        ready = false;
        socketPath = String(Quickshell.env("XDG_RUNTIME_DIR")) + "/harmony-screenshot-" + Date.now() + "-" + Math.floor(Math.random() * 1000000000) + ".sock";
        startup.start();
        worker.running = true;
    }
    function stopped() {
        ready = false;
        starting = false;
        startup.stop();
        stable.stop();
        if (active && !retry.running && failures < 3) {
            retry.interval = 1000 * Math.pow(2, failures++);
            retry.start();
        }
    }
    onActiveChanged: {
        retry.stop();
        if (active) {
            failures = 0;
            Qt.callLater(root.start);
        } else {
            ready = false;
            starting = false;
            startup.stop();
            stable.stop();
            worker.running = false;
            socketPath = "";
        }
    }
    Component.onCompleted: if (active)
        start()
    Timer {
        id: startup
        interval: 5000
        onTriggered: {
            console.error("harmony screenshot: listener startup timed out");
            root.ready = false;
            worker.running = false;
            root.stopped();
        }
    }
    Timer {
        id: retry
        onTriggered: root.start()
    }
    Timer {
        id: stable
        interval: 30000
        onTriggered: root.failures = 0
    }
    Process {
        id: worker
        command: ["/usr/bin/python3", "-B", root.helperPath, "--serve", root.socketPath]
        stdinEnabled: true
        onRunningChanged: if (!running)
            root.stopped()
        stdout: SplitParser {
            onRead: line => {
                try {
                    if (line.length > 4096 || JSON.parse(line).ready !== true)
                        throw new Error("Invalid listener readiness response");
                    if (!root.active)
                        return;
                    root.starting = false;
                    root.ready = true;
                    startup.stop();
                    stable.restart();
                } catch (error) {
                    console.error("harmony screenshot listener:", String(error));
                    root.ready = false;
                    worker.running = false;
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.error(line)
        }
        onExited: (code, status) => {
            console.error("harmony screenshot listener exited", code, status);
            root.stopped();
        }
    }
}
