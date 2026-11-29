import QtQuick
import Quickshell.Io

// EasyEffects presets, read on demand through easyeffects_presets.py.
// Nothing here starts EasyEffects; when it isn't running, `running` is false.
QtObject {
    id: root
    required property string helperPath
    property int timeoutMs: 4000
    property bool running: false
    property var presets: ({output: [], input: []})
    property var active: ({output: "", input: ""})
    // "output" or "input" while a load is in flight.
    property string pendingKind: ""
    property string errorText: ""
    property var response: null
    readonly property bool busy: root.process.running

    function refresh() {
        if (busy)
            return;
        errorText = "";
        run(["status"]);
    }
    function load(kind, name) {
        if (busy || !running || active[kind] === name)
            return;
        pendingKind = kind;
        errorText = "";
        run(["load", kind, name]);
    }
    function run(args) {
        response = null;
        root.process.command = ["python3", "-B", helperPath].concat(args);
        root.process.running = true;
        root.deadline.restart();
    }
    function apply(value) {
        if (!value || value.version !== 1 || typeof value.ok !== "boolean")
            throw new Error("invalid response");
        if (!value.ok) {
            errorText = typeof value.error === "string" ? value.error : "EasyEffects request failed.";
            return;
        }
        running = value.running === true;
        if (!running) {
            presets = {output: [], input: []};
            active = {output: "", input: ""};
            return;
        }
        presets = {output: value.presets.output || [], input: value.presets.input || []};
        active = {output: value.active.output || "", input: value.active.input || ""};
    }

    property Process process: Process {
        stdout: SplitParser {
            onRead: line => {
                try {
                    root.response = JSON.parse(line);
                } catch (error) {
                    root.response = null;
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel easyeffects", line.slice(0, 512))
        }
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            root.deadline.stop();
            const kind = root.pendingKind;
            root.pendingKind = "";
            try {
                root.apply(root.response);
            } catch (error) {
                root.errorText = "EasyEffects returned an unreadable response.";
            }
            if (root.errorText)
                console.warn("harmony-panel easyeffects", "kind=" + (kind || "status"), "exit=" + exitCode, root.errorText);
        }
        // qmllint enable signal-handler-parameters
    }
    property Timer deadline: Timer {
        interval: root.timeoutMs
        onTriggered: {
            root.errorText = "EasyEffects didn't respond.";
            root.process.signal(9);
        }
    }
}
