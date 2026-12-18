import QtQuick
import Quickshell
import Quickshell.Io
import "ScreenshotResult.js" as Result

Scope {
    id: root
    required property string entrypointPath
    required property string helperPath
    property var screenshotService: null
    required property var palette
    property var notificationBridge: null
    property bool includeNotifications: false
    property bool captureIncludesNotifications: false
    property bool pending: false
    property bool started: false
    property string errorText: ""
    property bool profiling: false
    property string profileLogPath: ""
    property string outlineStyle: "white"
    property double requestedAt: 0
    property bool previewEnabled: Quickshell.env("HARMONY_SCREENSHOT_PREVIEW") !== "0"
    property var savedResult: null
    readonly property bool busy: pending || runner.running
    signal finished(bool success)
    signal saved(var result)

    function open() {
        if (busy || !screenshotService || !screenshotService.ready)
            return false;
        errorText = "";
        savedResult = null;
        profiling = false;
        profileLogPath = "";
        started = false;
        // Keep the shell context and worker policy in sync if settings reload.
        captureIncludesNotifications = includeNotifications;
        pending = true;
        requestedAt = Date.now();
        gateClock.restart();
        gate.start();
        return true;
    }

    function complete(success, message = "") {
        if (!pending)
            return;
        gate.stop();
        deadline.stop();
        pending = false;
        const result = savedResult;
        savedResult = null;
        errorText = message;
        runner.running = false;
        if (profiling && profileLogPath)
            console.info("harmony screenshot profile: log=" + profileLogPath);
        profiling = false;
        if (!success)
            console.error("harmony screenshot launcher:", message);
        finished(success);
        if (result) {
            if (success && previewEnabled)
                saved(result);
            else
                client.request("save", {
                    path: result.path
                });
        }
    }

    function forward(line, warning = false) {
        if (line.includes(Result.marker)) {
            if (!pending)
                return;
            try {
                const result = Result.parse(line, String(Quickshell.env("XDG_RUNTIME_DIR")));
                if (savedResult !== null)
                    throw new Error("Duplicate screenshot result");
                savedResult = result;
            } catch (error) {
                complete(false, "Invalid capture result: " + String(error));
            }
            return;
        }
        const path = /Saving logs to "([^"]+)"/.exec(line);
        if (path)
            profileLogPath = path[1];
        // Per-frame records remain in the child's native log. Avoid forwarding
        // thousands of profiling lines through the panel and journald.
        if (profiling && line.includes("qt.scenegraph.time."))
            return;
        if (warning)
            console.warn("harmony screenshot process:", line);
        else
            console.info("harmony screenshot process:", line);
    }

    ElapsedTimer {
        id: gateClock
    }
    Timer {
        id: gate
        interval: 25
        repeat: true
        onTriggered: {
            if (root.notificationBridge && !root.notificationBridge.contextSynced) {
                if (gateClock.elapsedMs() >= 2500)
                    root.complete(false, "Notification service did not acknowledge screenshot context");
                return;
            }
            stop();
            // Scope the swap-interval change to capture, never the bar's windows.
            // Resolve the theme in the panel, then pass its current snapshot.
            const environment = {
                QSG_NO_VSYNC: "1",
                HARMONY_CAPTURE_PALETTE: JSON.stringify(root.palette),
                HARMONY_SCREENSHOT_HELPER: root.helperPath,
                HARMONY_SCREENSHOT_SOCKET: root.screenshotService.socketPath,
                HARMONY_CAPTURE_OUTLINE: root.outlineStyle,
                HARMONY_CAPTURE_PREVIEW: root.previewEnabled ? "1" : "0",
                HARMONY_CAPTURE_INCLUDE_NOTIFICATIONS: root.captureIncludesNotifications ? "1" : "0",
                HARMONY_CAPTURE_REQUESTED_AT: String(root.requestedAt),
                HARMONY_CAPTURE_LAUNCH_AT: String(Date.now())
            };
            if (root.profiling) {
                environment.QSG_RHI_PROFILE = "1";
                environment.HARMONY_CAPTURE_PROFILE = "1";
            }
            runner.environment = environment;
            deadline.interval = 5000;
            deadline.start();
            runner.running = true;
        }
    }
    Timer {
        id: deadline
        onTriggered: root.complete(false, root.started ? "Screen capture exceeded its 10-minute deadline" : "Could not start the screen capture process")
    }
    ScreenshotClient {
        id: client
        socketPath: root.screenshotService ? root.screenshotService.socketPath : ""
    }
    Process {
        id: runner
        command: ["quickshell", "--no-duplicate", "--no-color", "--path", root.entrypointPath].concat(root.profiling ? ["--log-rules", "qt.scenegraph.time.renderloop.debug=true;qt.scenegraph.time.renderer.debug=true;qt.scenegraph.general.debug=true;qt.rhi.general.debug=true"] : [])
        onStarted: {
            root.started = true;
            deadline.interval = 600000;
            deadline.restart();
        }
        onRunningChanged: {
            if (!running && root.pending && !root.started)
                root.complete(false, "Could not start the screen capture process");
        }
        onExited: (code, status) => {
            const success = code === 0 && status === 0;
            root.complete(success, success ? "" : "Screen capture failed; see panel logs (exit " + code + ", status " + status + ")");
        }
        stdout: SplitParser {
            onRead: line => root.forward(line)
        }
        stderr: SplitParser {
            onRead: line => root.forward(line, true)
        }
    }
}
