import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    required property list<string> command
    required property var rowIsValid
    property string operationName: "query"
    property int debounceMs: 75
    property int minimumLength: 2
    property int maximumResults: 20
    property var acceptedStatuses: ["ok", "unavailable", "timeout", "error"]
    property var requestOptions: ({})
    property var prepareRows: response => response.rows
    property var decodeResponse: text => JSON.parse(text)
    property bool collectOutput: false
    property bool sendRequest: true
    property int timeoutMs: 0
    property int maximumOutputLength: 4 * 1024 * 1024
    property bool active: false
    property string query: ""
    property var rows: []
    property string resultQuery: ""
    property string status: "idle"
    property int generation: 0
    property int startedGeneration: -1
    readonly property bool busy: worker.running

    onQueryChanged: schedule()
    onActiveChanged: schedule()

    function schedule() {
        generation++;
        rows = [];
        resultQuery = "";
        debounce.stop();
        if (worker.running)
            worker.running = false;
        if (!active || query.trim().length < minimumLength) {
            status = "idle";
            return;
        }
        if (query.trim().length > 512) {
            status = "error";
            console.warn("harmony-launcher: query exceeds 512 characters; operation:", operationName);
            return;
        }
        status = "searching";
        debounce.restart();
    }

    function startPending() {
        if (!active || debounce.running || worker.running || startedGeneration === generation || status !== "searching")
            return;
        startedGeneration = generation;
        worker.requestGeneration = generation;
        worker.requestQuery = query.trim();
        worker.responseReceived = false;
        worker.running = true;
    }

    function acceptResponse(generationId, requestQuery, line) {
        if (!active || generationId !== generation || requestQuery !== query.trim())
            return;
        try {
            const response = decodeResponse(line);
            if (!acceptedStatuses.includes(response.status) || !Array.isArray(response.rows) || response.rows.length > maximumResults)
                throw new Error("Invalid response");
            if (!response.rows.every(row => root.rowIsValid(row)) || (response.status !== "ok" && response.rows.length > 0))
                throw new Error("Invalid result rows");
            worker.responseReceived = true;
            resultQuery = requestQuery;
            rows = response.status === "ok" ? prepareRows(response) : [];
            status = response.status;
        } catch (error) {
            rows = [];
            status = "error";
            worker.responseReceived = true;
            console.error("harmony-launcher: invalid provider response; operation:", operationName, "generation:", generationId);
        }
    }

    function finished() {
        if (active && worker.requestGeneration === generation && !worker.responseReceived) {
            status = "error";
            console.error("harmony-launcher: provider helper failed; operation:", operationName, "generation:", generation);
        }
        startPending();
    }

    Timer {
        id: debounce
        interval: root.debounceMs
        onTriggered: root.startPending()
    }

    Timer {
        interval: root.timeoutMs
        running: worker.running && root.timeoutMs > 0
        onTriggered: {
            if (root.active && worker.requestGeneration === root.generation) {
                worker.responseReceived = true;
                root.status = "timeout";
                console.error("harmony-launcher: provider timed out; operation:", root.operationName, "generation:", root.generation);
            }
            worker.signal(9);
        }
    }

    StdioCollector {
        id: collected
        waitForEnd: false
        onDataChanged: {
            if (root.collectOutput && root.active && worker.requestGeneration === root.generation && text.length > root.maximumOutputLength) {
                worker.responseReceived = true;
                root.status = "error";
                console.error("harmony-launcher: provider output exceeds limit; operation:", root.operationName);
                worker.signal(9);
            }
        }
    }

    SplitParser {
        id: lines
        onRead: line => root.acceptResponse(worker.requestGeneration, worker.requestQuery, line)
    }

    Process {
        id: worker
        command: root.command
        stdinEnabled: root.sendRequest
        property int requestGeneration: -1
        property string requestQuery: ""
        property bool responseReceived: false
        onStarted: {
            if (root.sendRequest)
                write(JSON.stringify(Object.assign({}, root.requestOptions, {
                    query: requestQuery
                })) + "\n");
        }
        onRunningChanged: {
            if (!running)
                Qt.callLater(root.finished);
        }
        stdout: root.collectOutput ? collected : lines
        // Installed metadata omits QProcess::ExitStatus's enum type.
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            if (root.collectOutput && !responseReceived && exitCode === 0 && exitStatus === 0)
                root.acceptResponse(requestGeneration, requestQuery, collected.text);
        }
        // qmllint enable signal-handler-parameters
        stderr: SplitParser {
            onRead: line => console.warn("harmony-launcher", root.operationName + ":", line)
        }
    }
}
