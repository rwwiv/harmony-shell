import QtQuick
import Quickshell
import Quickshell.Io
import "AudioRoutes.js" as Routes

Scope {
    id: root
    required property bool enabled
    required property bool visible
    required property bool microphone
    required property int defaultNode
    readonly property string deviceLabel: microphone ? "input" : "output"
    property var snapshot: null
    property string pending: ""
    property string errorText: ""
    property string stage: ""
    property bool inventoryFailed: false

    onEnabledChanged: {
        if (enabled) {
            refresh();
        } else {
            if (pending)
                console.warn("harmony-panel:", deviceLabel, "route:", pending, "stage:", stage, "switch cancelled; route controller unavailable");
            pending = "";
            snapshot = null;
            errorText = "";
            deadline.stop();
        }
    }
    onVisibleChanged: refresh()
    onDefaultNodeChanged: refresh()

    function refresh() {
        if (enabled && (visible || pending) && !inventory.running && !writerBusy)
            inventory.running = true;
    }

    function select(id) {
        if (!enabled || pending || writerBusy)
            return;
        errorText = "";
        pending = id;
        stage = "";
        deadline.restart();
        refresh();
    }

    function finish(error) {
        if (error)
            console.warn("harmony-panel:", deviceLabel, "route:", pending, "stage:", stage, error);
        errorText = error;
        pending = "";
        deadline.stop();
    }

    function advance() {
        if (!pending)
            return;
        const route = snapshot.routes.find(route => route.id === pending);
        if (!route) {
            finish("That " + deviceLabel + " is no longer available.");
            return;
        }
        if (route.needsProfile) {
            if (stage === "") {
                stage = "profile";
                write(["set-profile", String(route.cardId), String(route.profileIndex)]);
            }
            return;
        }
        if (route.activeNodes.includes(defaultNode)) {
            finish("");
        } else if (route.activeNodes.length && stage !== "default") {
            stage = "default";
            write(["set-default", String(route.activeNodes[0])]);
        } else if (route.nodes.length && !route.activeNodes.length && (stage === "" || stage === "profile")) {
            stage = "route";
            const node = route.nodes.includes(defaultNode) ? defaultNode : route.nodes[0];
            write(["set-route", String(node), String(route.routeIndex)]);
        }
    }

    property bool writerBusy: false
    function write(args) {
        writerBusy = true;
        writer.run(["wpctl"].concat(args));
    }

    function readFailed(reason) {
        snapshot = null;
        if (!inventoryFailed)
            console.warn("harmony-panel: could not read PipeWire", deviceLabel, "routes; using live nodes:", reason);
        inventoryFailed = true;
        if (pending)
            finish("Could not read available " + deviceLabel + "s.");
    }

    Timer {
        interval: root.pending ? 150 : 2000
        running: root.enabled && (root.visible || !!root.pending)
        repeat: true
        onTriggered: root.refresh()
    }
    Timer {
        id: deadline
        interval: 8000
        onTriggered: root.finish("Device switch was not confirmed.")
    }
    CommandRunner {
        id: writer
        operation: "switch audio " + root.deviceLabel
        timeoutSeconds: 2
        onFinished: success => {
            root.writerBusy = false;
            if (!success && root.pending)
                root.finish("Could not switch audio " + root.deviceLabel + ".");
            Qt.callLater(root.refresh);
        }
    }
    Process {
        id: inventory
        command: ["timeout", "--kill-after=1s", "2s", "pw-dump"]
        stdout: StdioCollector { id: output }
        stderr: SplitParser {
            onRead: line => {
                if (!root.inventoryFailed)
                    console.warn("harmony-panel: pw-dump:", line);
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            if (!root.enabled)
                return;
            if (code !== 0 || status !== 0) {
                root.readFailed("pw-dump exit " + code + ", status " + status);
                return;
            }
            try {
                root.snapshot = Routes.graph(JSON.parse(output.text), root.microphone);
            } catch (_) {
                root.readFailed("invalid pw-dump JSON snapshot");
                return;
            }
            root.inventoryFailed = false;
            root.advance();
        }
        // qmllint enable signal-handler-parameters
    }
}
