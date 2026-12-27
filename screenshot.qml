import QtQuick
import Quickshell
import Quickshell.Io
import "harmony-panel" as Panel
import "harmony-panel/components" as Shared

ShellRoot {
    id: root
    property int requestId: 0
    property bool announced: false
    property var staged: null

    function send(message) {
        control.write(JSON.stringify(Object.assign({version: 1}, message)) + "\n");
        control.flush();
    }

    function announce() {
        if (announced || !control.connected || !capture.listenerReady)
            return;
        announced = true;
        startup.stop();
        send({type: "ready"});
    }

    function finish(ok, error = "") {
        send({
            type: "finished",
            id: requestId,
            ok: ok,
            error: error.slice(0, 2048),
            result: staged
        });
        requestId = 0;
        staged = null;
    }

    function receive(line) {
        try {
            if (line.length > 16384 || requestId || !announced)
                throw new Error("Unexpected capture request");
            const request = JSON.parse(line);
            // Older running panels did not include a compositor in the request.
            const compositor = request.compositor ?? (request.compositorSnapshot === false ? "default" : "hyprland");
            if (request.version !== 1 || !Number.isSafeInteger(request.id) || request.id <= 0
                    || !Number.isFinite(request.requestedAt) || typeof request.displayName !== "string"
                    || request.displayName.length > 512 || !request.palette?.text || !request.palette?.surface
                    || !["default", "hyprland"].includes(compositor)
                    || (compositor === "default" && (!request.displayName || request.profiling))
                    || !request.palette?.accent || !["white", "accent"].includes(request.outlineStyle)
                    || typeof request.flash !== "boolean" || typeof request.preview !== "boolean"
                    || typeof request.profiling !== "boolean")
                throw new Error("Invalid capture request");
            requestId = request.id;
            request.compositor = compositor;
            Shared.PopupStyle.palette = request.palette;
            if (!capture.open(request))
                finish(false, "Capture worker is not ready for a new request");
        } catch (error) {
            console.error("harmony screenshot worker:", String(error));
            Qt.exit(1);
        }
    }

    Panel.PanelSettings {}
    Panel.ScreenshotSurface {
        id: capture
        onListenerReadyChanged: root.announce()
        onSaved: result => {
            root.staged = Object.assign({version: 2, staged: true}, result);
        }
        onFinished: success => root.finish(success, errorText)
    }

    Timer {
        id: startup
        interval: 5000
        running: true
        onTriggered: {
            console.error("harmony screenshot worker: connections did not become ready");
            Qt.exit(1);
        }
    }
    Socket {
        id: control
        path: Quickshell.env("HARMONY_CAPTURE_CONTROL") || ""
        onConnectionStateChanged: {
            if (connected)
                root.announce();
            else if (root.announced)
                Qt.quit();
        }
        onError: error => {
            console.error("harmony screenshot worker: control socket error", error);
            Qt.exit(1);
        }
        parser: SplitParser {
            onRead: line => root.receive(line)
        }
    }
    Component.onCompleted: {
        if (!control.path || !Quickshell.env("HARMONY_SCREENSHOT_SOCKET")) {
            console.error("harmony screenshot worker: missing socket configuration");
            Qt.exit(1);
        } else {
            control.connected = true;
        }
    }
}
