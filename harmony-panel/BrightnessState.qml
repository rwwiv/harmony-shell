import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var monitors: []
    property var rows: []
    property bool observing: true
    property bool interactionActive: false
    readonly property bool busy: pending
    readonly property bool observationBusy: pending && activeId === ""
    readonly property bool mutationBusy: pending && activeId !== ""
    // One root-owned transport; injectable without contacting hardware in tests.
    property var helperProcess: process
    property var identities: ({})
    property bool pending: false
    property bool started: false
    property bool queuedRefresh: false
    property string activeId: ""
    property string activeInventory: ""
    property string response: ""
    property int generation: 0
    property int activeGeneration: 0
    property bool configured: false

    function inventory() {
        // Keep connector identity first, even for identical models
        // or an elided visible description.

        return monitors.map(monitor => {
            return ({
                    "id": monitor.name,
                    "name": String(monitor.name + (monitor.description ? " · " + monitor.description : "")).slice(0, 256)
                });
        });
    }

    function invalidate() {
        identities = ({});
        rows = inventory().map(monitor => {
            return ({
                    "id": monitor.id,
                    "name": monitor.name,
                    "supported": null,
                    "available": false,
                    "value": null,
                    "error": "",
                    "busy": false
                });
        });
    }

    function launch(request) {
        pending = true;
        started = false;
        response = "";
        activeId = request.operation === "set" ? request.id : "";
        activeInventory = JSON.stringify(request.monitors);
        activeGeneration = generation;
        rows = rows.map(row => {
            return Object.assign({}, row, {
                "busy": row.id === activeId,
                "error": row.id === activeId ? "" : row.error
            });
        });
        helperProcess.command = ["timeout", "--kill-after=1s", "8s", "python3", "-B", Quickshell.shellPath("brightness_control.py"), JSON.stringify(request)];
        helperProcess.running = true;
    }

    function refresh() {
        if (!configured || !observing || monitors.length === 0)
            return false;

        if (interactionActive) {
            queuedRefresh = true;
            return false;
        }
        if (pending) {
            queuedRefresh = true;
            return false;
        }
        queuedRefresh = false;
        launch({
            "operation": "refresh",
            "monitors": inventory()
        });
        return true;
    }

    function setBrightness(id, percent) {
        const row = rows.find(candidate => {
            return candidate.id === id;
        });
        if (!observing || pending || !row || !row.available || !row.supported || !identities[id] || typeof percent !== "number" || !Number.isFinite(percent) || percent < 0 || percent > 100)
            return false;

        if (!inventory().some(monitor => {
            return monitor.id === id;
        }))
            return false;

        launch({
            "operation": "set",
            "monitors": inventory(),
            "id": id,
            "percent": percent,
            "identity": identities[id]
        });
        return true;
    }

    function beginInteraction() {
        interactionActive = true;
    }

    function endInteraction() {
        interactionActive = false;
        if (queuedRefresh && observing && !pending)
            Qt.callLater(refresh);
    }

    function accept(value) {
        const expected = activeId ? inventory().filter(row => {
            return row.id === activeId;
        }) : inventory();
        if (!value || !Array.isArray(value.rows) || value.rows.length !== expected.length || !value.identities || typeof value.identities !== "object")
            throw new Error("Invalid brightness response");

        const seen = ({});
        for (const row of value.rows) {
            if (!row || !expected.some(monitor => {
                return monitor.id === row.id && monitor.name === row.name;
            }) || seen[row.id] || typeof row.supported !== "boolean" || typeof row.available !== "boolean" || typeof row.busy !== "boolean" || row.busy || typeof row.error !== "string" || row.error.length > 4096 || (row.value !== null && (typeof row.value !== "number" || !Number.isFinite(row.value) || row.value < 0 || row.value > 100)) || (row.available && (!row.supported || row.value === null || row.error || !value.identities[row.id])) || (!row.available && row.value !== null))
                throw new Error("Invalid brightness row");

            seen[row.id] = true;
        }
        const nextIdentities = activeId ? Object.assign({}, identities) : ({});
        for (const row of value.rows) {
            if (row.available)
                nextIdentities[row.id] = value.identities[row.id];
            else
                delete nextIdentities[row.id];
            if (row.error)
                console.warn("harmony-panel: brightness connector:", row.id, row.error);
        }
        identities = nextIdentities;
        rows = activeId ? rows.map(row => {
            return value.rows.find(next => {
                return next.id === row.id;
            }) || row;
        }) : value.rows;
    }

    function fail(message) {
        const failedId = activeId;
        rows = rows.map(row => {
            return !failedId || row.id === failedId ? Object.assign({}, row, {
                "available": false,
                "value": null,
                "error": message,
                "busy": false
            }) : row;
        });
        const nextIdentities = Object.assign({}, identities);
        if (failedId)
            delete nextIdentities[failedId];

        identities = failedId ? nextIdentities : ({});
        console.error("harmony-panel: brightness request failed; connector:", failedId, message);
    }

    function complete(exitCode, exitStatus, text) {
        if (!pending)
            return;

        // Discard replies for a removed/replaced inventory or disabled observer.
        if (observing && activeGeneration === generation && activeInventory === JSON.stringify(inventory())) {
            try {
                if (exitCode !== 0 || exitStatus !== 0 || text.length > 32768)
                    throw new Error("Brightness status unavailable or change unconfirmed.");

                accept(JSON.parse(text));
            } catch (error) {
                fail(String(error));
            }
        }
        rows = rows.map(row => {
            return Object.assign({}, row, {
                "busy": false
            });
        });
        pending = false;
        activeId = "";
        if (queuedRefresh && observing) {
            queuedRefresh = false;
            Qt.callLater(refresh);
        }
    }

    onMonitorsChanged: {
        generation++;
        invalidate();
        if (observing)
            refresh();
    }
    onObservingChanged: {
        generation++;
        if (observing)
            refresh();
        else
            invalidate();
    }
    Component.onCompleted: {
        configured = true;
        invalidate();
        if (observing)
            refresh();
    }

    Connections {
        function onStarted() {
            root.started = true;
        }

        function onRunningChanged() {
            // Exited may arrive first; complete is idempotent.

            if (!root.helperProcess.running && root.pending && !root.started)
                Qt.callLater(() => {
                    if (!root.helperProcess.running && root.pending && !root.started)
                        root.complete(1, 0, "");
                });
        }

        function onExited(exitCode, exitStatus) {
            root.complete(exitCode, exitStatus, root.response);
        }

        target: root.helperProcess
    }

    Process {
        id: process

        stdout: StdioCollector {
            onStreamFinished: root.response = text
        }

        stderr: SplitParser {
            onRead: line => {
                return console.warn("harmony-panel: brightness helper:", line.slice(0, 1024));
            }
        }
    }

    Timer {
        interval: 10000
        running: root.observing && root.monitors.length > 0
        repeat: true
        onTriggered: root.refresh()
    }
}
