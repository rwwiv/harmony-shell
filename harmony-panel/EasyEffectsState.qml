import QtQuick
import Quickshell.Io

// The bridge stays resident but only contacts an already running EasyEffects.
QtObject {
    id: root
    required property string helperPath
    property int timeoutMs: 4000
    property bool running: false
    property var presets: ({output: [], input: []})
    property var active: ({output: "", input: ""})
    property string errorText: ""
    property bool ready: false
    property int serial: 0
    property var pending: null
    readonly property string pendingKind: pending?.kind || ""
    readonly property bool busy: pending !== null

    function refresh() {
        run(["status"]);
    }
    function load(kind, name) {
        if (running && presets[kind]?.includes(name) && active[kind] !== name)
            run(["load", kind, name]);
    }
    function run(args) {
        if (busy)
            return;
        if (!ready || !process.running) {
            errorText = "EasyEffects helper unavailable.";
            return;
        }
        errorText = "";
        pending = {id: ++serial, kind: args[1], name: args[2]};
        deadline.restart();
        process.write(JSON.stringify({id: serial, args: args}) + "\n");
    }
    function finish(error) {
        if (!pending)
            return;
        deadline.stop();
        if (error) {
            console.warn("harmony-panel easyeffects", pending.id, pendingKind || "status", error);
            errorText = error;
        }
        pending = null;
    }
    function validPipeline(value, kind) {
        return Array.isArray(value.presets[kind]) && value.presets[kind].every(name => typeof name === "string") && typeof value.active[kind] === "string";
    }
    function receive(line) {
        if (!ready || !pending)
            return;
        try {
            const value = JSON.parse(line);
            if (!Number.isInteger(value.id))
                throw new Error("missing request id");
            if (value.id !== pending.id)
                return;
            if (value.version !== 1 || typeof value.ok !== "boolean")
                throw new Error("invalid response");
            if (!value.ok) {
                finish(typeof value.error === "string" && value.error || "EasyEffects request failed.");
                return;
            }
            if (typeof value.running !== "boolean" || (value.running && !["input", "output"].every(kind => validPipeline(value, kind))))
                throw new Error("invalid status");
            if (pendingKind && (!value.running || value.active[pendingKind] !== pending.name)) {
                finish("EasyEffects didn't confirm the preset.");
                return;
            }
            presets = value.running ? value.presets : {output: [], input: []};
            active = value.running ? value.active : {output: "", input: ""};
            running = value.running;
            finish("");
        } catch (_) {
            finish("EasyEffects returned an unreadable response.");
        }
    }

    property Process process: Process {
        command: ["python3", "-B", root.helperPath, "listen"]
        stdinEnabled: true
        running: true
        onStarted: root.ready = true
        onRunningChanged: if (!running) {
            root.ready = false;
            root.running = false;
            root.finish("EasyEffects helper stopped.");
            if (!root.errorText)
                root.errorText = "EasyEffects helper unavailable.";
            root.retry.restart();
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel easyeffects", line.slice(0, 512))
        }
    }
    property Timer retry: Timer {
        interval: 5000
        onTriggered: root.process.running = true
    }
    property Timer deadline: Timer {
        interval: root.timeoutMs
        onTriggered: {
            root.ready = false;
            root.running = false;
            root.finish("EasyEffects didn't respond.");
            root.process.signal(9);
        }
    }
}
