pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "ScreenshotResult.js" as Result

Scope {
    id: root
    required property string entrypointPath
    required property var screenshotService
    required property var palette
    property string compositor: "default"
    property bool active: true
    property bool animationsEnabled: true
    property bool previewEnabled: Quickshell.env("HARMONY_SCREENSHOT_PREVIEW") !== "0"
    property string outlineStyle: "white"
    property string errorText: ""
    readonly property bool canRun: active && screenshotService.ready
    readonly property bool ready: canRun && workerReady && !!peer?.connected
    readonly property bool busy: requestId !== 0
    readonly property string runtimeDirectory: String(Quickshell.env("XDG_RUNTIME_DIR") || "").replace(/\/+$/, "")
    property string endpoint: ""
    property var peer: null
    property bool workerReady: false
    property int failures: 0
    property int serial: 0
    property int requestId: 0
    signal finished(bool success)
    signal saved(var result)

    onCanRunChanged: {
        if (canRun) {
            failures = 0;
            Qt.callLater(start);
        } else {
            retry.stop();
            stop("Screenshot listener went away");
        }
    }
    Component.onCompleted: Qt.callLater(start)

    function start() {
        if (!canRun || endpoint || runner.running)
            return;
        if (!runtimeDirectory.startsWith("/")) {
            errorText = "XDG_RUNTIME_DIR is unavailable";
            console.error("harmony screenshot worker:", errorText);
            return;
        }
        endpoint = runtimeDirectory + "/harmony-capture-" + Date.now() + "-" + Math.floor(Math.random() * 1000000000) + ".sock";
        startup.restart();
    }

    function launch() {
        if (!canRun || !endpoint || !server.active || !startup.running || runner.running)
            return;
        // Keep the capture scene graph's swap interval separate from the panel's.
        runner.environment = {
            QSG_NO_VSYNC: "1",
            HARMONY_CAPTURE_CONTROL: endpoint,
            HARMONY_SCREENSHOT_SOCKET: screenshotService.socketPath
        };
        runner.running = true;
    }

    function stop(message) {
        startup.stop();
        stable.stop();
        workerReady = false;
        peer = null;
        endpoint = "";
        runner.running = false;
        if (busy)
            complete(false, message);
    }

    function failWorker(message) {
        if (!endpoint)
            return;
        console.error("harmony screenshot worker:", message);
        errorText = message;
        stop(message);
        if (canRun && failures < 3) {
            retry.interval = 1000 * Math.pow(2, failures++);
            retry.restart();
        }
    }

    function open(displayName = "", profiling = false) {
        if (busy || !ready)
            return false;
        errorText = "";
        requestId = ++serial;
        const request = {
            version: 1,
            id: requestId,
            requestedAt: Date.now(),
            displayName: displayName,
            compositor: compositor,
            palette: palette,
            outlineStyle: outlineStyle,
            flash: animationsEnabled,
            preview: previewEnabled,
            profiling: profiling
        };
        deadline.interval = displayName ? 45000 : 600000;
        deadline.restart();
        peer.write(JSON.stringify(request) + "\n");
        peer.flush();
        return true;
    }

    function complete(success, message = "", result = null) {
        deadline.stop();
        errorText = message;
        requestId = 0;
        if (!success)
            console.error("harmony screenshot:", message);
        finished(success);
        if (result)
            saved(result);
    }

    function receive(socket, line) {
        if (socket !== peer)
            return;
        try {
            if (line.length > 16384)
                throw new Error("Oversized screenshot worker reply");
            const reply = JSON.parse(line);
            if (reply.version !== 1)
                throw new Error("Unsupported screenshot worker protocol");
            if (!workerReady && reply.type === "ready") {
                workerReady = true;
                errorText = "";
                startup.stop();
                stable.restart();
                return;
            }
            if (!busy || reply.id !== requestId || reply.type !== "finished" || typeof reply.ok !== "boolean" || typeof reply.error !== "string")
                throw new Error("Unexpected screenshot worker reply");
            const result = reply.ok && reply.result ? Result.validate(reply.result, runtimeDirectory) : null;
            complete(reply.ok, reply.error, result);
        } catch (error) {
            failWorker(String(error));
        }
    }

    Timer {
        id: startup
        interval: 5000
        onTriggered: root.failWorker("Capture worker did not become ready")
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
    Timer {
        id: deadline
        onTriggered: root.failWorker("Screen capture exceeded its deadline")
    }
    SocketServer {
        id: server
        path: root.endpoint
        active: path !== ""
        onActiveStatusChanged: Qt.callLater(root.launch)
        handler: Socket {
            id: connection
            onConnectionStateChanged: {
                if (connected) {
                    if (root.peer || !root.endpoint)
                        connected = false;
                    else
                        root.peer = connection;
                } else if (root.peer === connection) {
                    root.failWorker("Capture worker disconnected");
                }
            }
            parser: SplitParser {
                onRead: line => root.receive(connection, line)
            }
        }
    }
    Process {
        id: runner
        command: ["quickshell", "--no-duplicate", "--no-color", "--path", root.entrypointPath]
        onExited: (code, status) => {
            if (root.endpoint)
                root.failWorker("Capture worker exited (code " + code + ", status " + status + ")");
            else if (root.canRun && !retry.running && root.failures < 3)
                Qt.callLater(root.start);
        }
        stdout: SplitParser {
            onRead: line => console.info("harmony screenshot worker:", line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony screenshot worker:", line)
        }
    }
}
