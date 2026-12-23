import QtQuick
import Quickshell
import Quickshell.Io

// Keep a revisioned paint copy, including confirmed empty results. Obtain
// actionable versions separately after the service observes each opening.
Scope {
    id: root
    required property var bridge
    property var entries: []
    readonly property var electronApps: electronRegistry.apps
    readonly property bool loading: revision < 0 && !snapshotError
    property int mappedRevision: -1
    readonly property bool mapped: mappedRevision >= 0
    property string commandError: ""
    property string snapshotError: ""
    property int failedRevision: -1
    readonly property string errorText: snapshotError || commandError
    property int revision: -1
    property int generation: 0
    readonly property bool active: bridge.historyOpen && bridge.historyAvailable
    property int authorizedOpening: -1
    readonly property bool fresh: bridge.historyAvailable && revision === bridge.historyRevision
    readonly property bool presentable: fresh || (snapshotError.length > 0 && failedRevision === bridge.historyRevision)
    readonly property bool current: active && bridge.contextSynced && fresh && authorizedOpening === generation
    readonly property bool actionable: current && mapped
    signal invoked

    ElectronApps { id: electronRegistry }

    onActiveChanged: {
        generation++;
        mappedRevision = -1;
        retry.stop();
        commandError = "";
        if (!active && fresh)
            snapshotError = "";
        Qt.callLater(refresh);
    }
    function discard() {
        generation++;
        mappedRevision = -1;
        revision = -1;
        entries = [];
        snapshotError = "";
        commandError = "";
        retry.stop();
    }
    Connections {
        target: root.bridge
        function onEpochChanged() {
            root.discard();
            Qt.callLater(root.refresh);
        }
        function onHistoryAvailableChanged() {
            if (!root.bridge.historyAvailable)
                root.discard();
            else
                Qt.callLater(root.refresh);
        }
        function onHistoryRevisionChanged() {
            // A rejected first frame must be submitted again. Once accepted,
            // ordinary refreshes need no new context handshake.
            if (!root.bridge.historyAcknowledged)
                root.mappedRevision = -1;
            Qt.callLater(root.refresh);
        }
        function onContextSyncedChanged() { Qt.callLater(root.refresh); }
    }

    function refresh() {
        if (!bridge.historyAvailable || reader.running || (active ? !bridge.contextSynced || current : fresh))
            return;
        reader.generation = generation;
        reader.requestRevision = bridge.historyRevision;
        reader.command = bridge.ipc("notifications", active ? "historySnapshot" : "historyPaint", []);
        reader.running = true;
    }
    function failed() {
        if (!active && !fresh) {
            revision = -1;
            entries = [];
        }
        failedRevision = bridge.historyRevision;
        snapshotError = qsTr("Could not load notification history.");
        console.warn("harmony-panel: history snapshot unavailable revision=" + bridge.historyRevision + " open=" + active);
        retry.restart();
    }
    function received(text, success, requestGeneration) {
        if (!bridge.historyAvailable || (active && !bridge.contextSynced) || generation !== requestGeneration
                || reader.requestRevision !== bridge.historyRevision) {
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
        if (!value || value.epoch !== bridge.epoch || !Number.isInteger(value.revision) || value.revision < 0 || !Array.isArray(value.entries)
                || !value.entries.every(row => Number.isSafeInteger(row?.token) && (active ? row.token > 0 : row.token < 0)
                    && Array.isArray(row.actions) && Array.isArray(row.members))) {
            failed();
            return;
        }
        if (value.revision !== bridge.historyRevision) {
            // Status and the snapshot travel independently. Don't spin while
            // waiting for a newer status, or install a superseded reply.
            retry.restart();
            return;
        }
        retry.stop();
        snapshotError = "";
        commandError = "";
        const previous = new Map(entries.filter(entry => entry.token > 0).map(entry => [entry.token, entry]));
        // Preserve action identity while a pointer is down on an unchanged row.
        for (const entry of value.entries) {
            entry.epoch = value.epoch;
            const same = previous.get(entry.token);
            if (same)
                entry.actions = same.actions;
        }
        entries = value.entries;
        authorizedOpening = active ? generation : -1;
        revision = value.revision;
    }
    function listMapped() {
        if (current && !loading && !errorText)
            mappedRevision = revision;
    }
    function captureClear(entry) {
        return {entry: entry, admitted: actionable && entries.some(row => row.token === entry.token)};
    }
    function clearPending(target) {
        return entries.some(entry => entry.token === target.entry.token);
    }
    function dismissBatch(batch) {
        // Admission happens at gesture commit, before the exit animation.
        const tokens = batch.filter(target => target.admitted && target.entry.epoch === bridge.epoch).map(target => target.entry.token);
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
        if (!actionable || entry.epoch !== bridge.epoch || !entries.some(row => row.token === entry.token))
            return false;
        const index = entry.actions.findIndex(action => action.identifier === identifier);
        return index >= 0 && send("historyInvoke", [String(entry.token), String(index)], identifier === "default");
    }
    function send(method, args, close) {
        if (bridge.historyAvailable && bridge.request("notifications", method, [bridge.epoch].concat(args), {generation: generation, close: close}))
            return true;
        commandError = qsTr("Notification request unavailable.");
        console.warn("harmony-panel: notification request not admitted method=" + method);
        return false;
    }
    function completed(operation, success) {
        if (!active || operation.history.generation !== generation)
            return;
        if (!success)
            commandError = qsTr("Notification changed or is no longer available.");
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
        property int requestRevision: -1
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
