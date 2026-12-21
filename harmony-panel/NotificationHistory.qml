import QtQuick
import Quickshell
import Quickshell.Io

// Panel-side presentation model. Pull a single snapshot after opening and
// coalesce subsequent invalidations while a read is already in flight.
Scope {
    id: root
    required property var bridge
    property var entries: []
    readonly property var electronApps: electronRegistry.apps
    property bool loading: true
    property bool mapped: false
    property string errorText: ""
    property int revision: -1
    property int generation: 0
    readonly property bool active: bridge.historyOpen && bridge.historyAvailable
    signal invoked

    ElectronApps { id: electronRegistry }

    onActiveChanged: {
        generation++;
        mapped = false;
        retry.stop();
        // The exiting view still paints the last status, even after we
        // discard its data and invalidate any in-flight reads.
        if (active) {
            loading = true;
            errorText = "";
        }
        entries = [];
        revision = -1;
        if (active)
            Qt.callLater(refresh);
    }
    Connections {
        target: root.bridge
        function onHistoryRevisionChanged() { Qt.callLater(root.refresh); }
        function onContextSyncedChanged() { Qt.callLater(root.refresh); }
    }

    function refresh() {
        if (!active || !bridge.contextSynced || reader.running || revision >= bridge.historyRevision)
            return;
        reader.generation = generation;
        reader.command = bridge.ipc("notifications", "historySnapshot", []);
        reader.running = true;
    }
    function received(text, success, requestGeneration) {
        if (!active || generation !== requestGeneration) {
            Qt.callLater(refresh);
            return;
        }
        let value;
        try {
            if (success && text.length <= 8 * 1024 * 1024)
                value = JSON.parse(text);
        } catch (error) {
            // Never include parser output: it may contain message text.
        }
        if (!value || value.epoch !== bridge.epoch || !Number.isInteger(value.revision) || !Array.isArray(value.entries)
                || !value.entries.every(row => Number.isSafeInteger(row?.token) && Array.isArray(row.actions) && Array.isArray(row.members))) {
            errorText = qsTr("Could not load notification history.");
            loading = false;
            console.warn("harmony-panel: history snapshot unavailable revision=" + bridge.historyRevision);
            retry.restart();
            return;
        }
        retry.stop();
        revision = value.revision;
        errorText = "";
        const previous = new Map(entries.map(entry => [entry.token, entry]));
        // Preserve action identity while a pointer is down on an unchanged row.
        for (const entry of value.entries) {
            entry.epoch = value.epoch;
            const same = previous.get(entry.token);
            if (same)
                entry.actions = same.actions;
        }
        entries = value.entries;
        loading = false;
        Qt.callLater(refresh);
    }
    function listMapped() {
        if (active && !loading && revision >= 0)
            mapped = true;
    }
    function captureClear(entry) {
        return {entry: entry};
    }
    function clearPending(target) {
        return entries.some(entry => entry.token === target.entry.token);
    }
    function dismissBatch(batch) {
        const tokens = batch.filter(target => target.entry.epoch === bridge.epoch).map(target => target.entry.token);
        // Quickshell's CLI expands a bracketed array into separate arguments.
        return tokens.length > 0 && send("historyDismiss", [tokens.join(",")], false);
    }
    function dismissCaptured(target) {
        return dismissBatch([target]);
    }
    function dismissEntry(entry) {
        return !!entry && dismissCaptured(captureClear(entry));
    }
    function invokeEntry(entry, identifier) {
        if (entry.epoch !== bridge.epoch)
            return false;
        const index = entry.actions.findIndex(action => action.identifier === identifier);
        return index >= 0 && send("historyInvoke", [String(entry.token), String(index)], identifier === "default");
    }
    function send(method, args, close) {
        if (bridge.historyAvailable && bridge.request("notifications", method, [bridge.epoch].concat(args), {generation: generation, close: close}))
            return true;
        errorText = qsTr("Notification request unavailable.");
        console.warn("harmony-panel: notification request not admitted method=" + method);
        return false;
    }
    function completed(operation, success) {
        if (!active || operation.history.generation !== generation)
            return;
        if (!success)
            errorText = qsTr("Notification changed or is no longer available.");
        else if (operation.history.close)
            invoked();
    }

    Timer {
        id: retry
        interval: 2000
        onTriggered: root.refresh()
    }
    Process {
        id: reader
        property int generation: 0
        property string reply: ""
        stdout: SplitParser {
            onRead: line => reader.reply = line
        }
        onExited: (code, status) => {
            root.received(reply, code === 0 && status === 0, generation);
            reply = "";
        }
    }
}
