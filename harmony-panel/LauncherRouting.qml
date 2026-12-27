pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property string socketPath: Quickshell.env("HARMONY_SHELL_CONTROL_SOCKET") || ""
    property string pending: ""
    property string errorText: ""

    function request(operation, value) {
        if (pending || socket.connected)
            return false;
        if (!socketPath) {
            finish("Launcher coordinator unavailable");
            return false;
        }
        errorText = "";
        pending = "launcher " + operation + " " + value + "\n";
        deadline.restart();
        socket.connected = true;
        return true;
    }

    function toggle() {
        return request("toggle", "auto");
    }

    function finish(error) {
        pending = "";
        deadline.stop();
        if (error) {
            errorText = error;
            console.warn("harmony launcher IPC:", error, "(not retried)");
        }
        socket.connected = false;
    }

    IpcHandler {
        target: "launcher"
        function toggle(): bool {
            return root.toggle();
        }
        function toggleMode(mode: string): bool {
            return ["auto", "clipboard", "emoji"].includes(mode) && root.request("toggle", mode);
        }
        function setSelectionMotion(mode: string): bool {
            return ["snap", "slide"].includes(mode) && root.request("motion", mode);
        }
    }

    Timer {
        id: deadline
        interval: 9000
        onTriggered: root.finish("Launcher request timed out")
    }

    Socket {
        id: socket
        path: root.socketPath
        onConnectedChanged: {
            if (!root.pending)
                return;
            if (connected) {
                write(root.pending);
                flush();
            } else {
                root.finish("Launcher coordinator disconnected");
            }
        }
        onError: {
            if (root.pending)
                root.finish("Could not reach launcher coordinator");
        }
        parser: SplitParser {
            onRead: line => {
                if (root.pending)
                    root.finish(line === "ok" ? "" : "Launcher request failed: " + line);
            }
        }
    }
}
