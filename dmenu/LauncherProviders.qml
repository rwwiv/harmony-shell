import QtQuick
import Quickshell
import Quickshell.Io
import "Emoji.js" as Emoji
import "Icons.js" as Icons

Scope {
    id: providers
    required property list<string> calculatorCommand
    required property string mediaHelper
    required property string query
    required property bool filesActive
    required property bool contentActive
    required property bool calculatorActive
    required property bool clipboardActive
    required property bool iconsActive
    required property bool opened
    required property var iconNames
    required property var initialLooseIcons

    readonly property alias files: fileQuery
    readonly property alias content: contentQuery
    readonly property alias calculator: calculationQuery
    readonly property alias clipboard: clipboardResults
    readonly property alias icons: iconResults
    readonly property alias emoji: emojiCatalogue
    readonly property bool busy: fileQuery.busy || contentQuery.busy || calculationQuery.busy || clipboardResults.busy || iconResults.busy

    FileQuery {
        id: fileQuery
        command: [providers.mediaHelper, "--search-files"]
        active: providers.filesActive
        query: providers.query
    }

    FileQuery {
        id: contentQuery
        command: [providers.mediaHelper, "--search-contents"]
        operationName: "content-search"
        debounceMs: 600
        active: providers.contentActive
        query: providers.query
    }

    QueryWorker {
        id: calculationQuery
        command: providers.calculatorCommand
        operationName: "calculator"
        debounceMs: 60
        minimumLength: 1
        maximumResults: 1
        timeoutMs: 1000
        acceptedStatuses: ["ok", "invalid", "unavailable", "timeout", "error"]
        rowIsValid: row => row !== null && typeof row.value === "string" && row.value.length > 0 && row.value.length <= 4096 && !/[\r\n\u0000]/.test(row.value)
        active: providers.calculatorActive
        query: providers.query
    }

    ClipboardResults {
        id: clipboardResults
        previewCommand: [providers.mediaHelper, "--preview-clipboard"]
        active: providers.clipboardActive
        query: providers.query
    }

    IconResults {
        id: iconResults
        command: [providers.mediaHelper, "--refresh-icons"]
        watchCommand: [providers.mediaHelper, "--watch-icons"]
        active: providers.iconsActive
        opened: providers.opened
        names: providers.iconNames
        initialLooseIcons: providers.initialLooseIcons
    }

    QtObject {
        id: emojiCatalogue
        property var rows: []
        readonly property var groups: Emoji.groups(rows)
        property string status: "idle"
        property FileView source: FileView {
            path: Quickshell.shellPath("assets/emoji.json")
            onLoaded: {
                try {
                    const parsed = JSON.parse(text());
                    if (!Array.isArray(parsed) || !parsed.length || !parsed.every(row => row.kind === "emoji" && typeof row.value === "string" && row.value.length > 0 && typeof row.text === "string" && typeof row.detail === "string" && Array.isArray(row.keywords) && row.keywords.every(word => typeof word === "string")))
                        throw new Error("Invalid emoji catalogue");
                    emojiCatalogue.rows = parsed;
                    emojiCatalogue.status = "ready";
                } catch (error) {
                    emojiCatalogue.status = "error";
                    console.error("harmony-launcher: cannot parse emoji catalogue:", error);
                }
            }
            onLoadFailed: error => {
                emojiCatalogue.status = "error";
                console.error("harmony-launcher: cannot load emoji catalogue:", error);
            }
        }
    }

    component FileQuery: QueryWorker {
        operationName: "file-search"
        timeoutMs: 2000
        rowIsValid: row => row !== null && typeof row.name === "string" && typeof row.path === "string" && row.path.startsWith("/") && typeof row.uri === "string" && row.uri.startsWith("file:///")
    }

    component QueryWorker: Scope {
        id: request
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
                if (!response.rows.every(row => request.rowIsValid(row)) || (response.status !== "ok" && response.rows.length > 0))
                    throw new Error("Invalid result rows");
                worker.responseReceived = true;
                resultQuery = requestQuery;
                rows = response.status === "ok" ? prepareRows(response) : [];
                status = response.status;
            } catch (error) {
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
            interval: request.debounceMs
            onTriggered: request.startPending()
        }

        Timer {
            interval: request.timeoutMs
            running: worker.running && request.timeoutMs > 0
            onTriggered: {
                if (request.active && worker.requestGeneration === request.generation) {
                    worker.responseReceived = true;
                    request.status = "timeout";
                    console.error("harmony-launcher: provider timed out; operation:", request.operationName, "generation:", worker.requestGeneration);
                }
                worker.signal(9);
            }
        }

        StdioCollector {
            id: collected
            waitForEnd: false
            onDataChanged: {
                if (request.collectOutput && request.active && worker.requestGeneration === request.generation && text.length > request.maximumOutputLength) {
                    worker.responseReceived = true;
                    request.status = "error";
                    console.error("harmony-launcher: provider output exceeds limit; operation:", request.operationName);
                    worker.signal(9);
                }
            }
        }

        SplitParser {
            id: lines
            onRead: line => request.acceptResponse(worker.requestGeneration, worker.requestQuery, line)
        }

        Process {
            id: worker
            command: request.command
            stdinEnabled: request.sendRequest
            property int requestGeneration: -1
            property string requestQuery: ""
            property bool responseReceived: false
            onStarted: {
                if (request.sendRequest)
                    write(JSON.stringify(Object.assign({}, request.requestOptions, {
                        query: requestQuery
                    })) + "\n");
            }
            onRunningChanged: {
                if (!running)
                    Qt.callLater(request.finished);
            }
            stdout: request.collectOutput ? collected : lines
            // Installed metadata omits QProcess::ExitStatus's enum type.
            // qmllint disable signal-handler-parameters
            onExited: (exitCode, exitStatus) => {
                if (request.collectOutput && !responseReceived && exitCode === 0 && exitStatus === 0)
                    request.acceptResponse(requestGeneration, requestQuery, collected.text);
            }
            // qmllint enable signal-handler-parameters
            stderr: SplitParser {
                onRead: line => console.warn("harmony-launcher", request.operationName + ":", line)
            }
        }
    }

    component ClipboardResults: Scope {
        id: history
        property bool active: false
        property string query: ""
        property list<string> command: ["cliphist", "list"]
        required property list<string> previewCommand
        property int timeoutMs: 5000
        property int maximumCachedPreviews: 64
        property int maximumCachedBytes: 4 * 1024 * 1024
        property var previewCache: ({})
        property var previewOrder: []
        property var previewIds: []
        property string historyListing: ""
        readonly property bool busy: listing.busy || previews.busy
        readonly property string status: listing.status
        readonly property string resultQuery: listing.resultQuery
        readonly property var rows: listing.rows
        readonly property var thumbnailSources: previewCache

        function parseHistory(text) {
            if (text !== historyListing) {
                previewCache = {};
                previewOrder = [];
                historyListing = text;
            }
            const rows = [];
            const needle = query.trim().toLowerCase();
            const imagePattern = /^\[\[ binary data (\d+(?:\.\d+)? \w+) (png|jpeg|jpg|bmp|tiff|webp) (\d+)x(\d+) \]\]$/i;
            for (const line of text.split("\n")) {
                const tab = line.indexOf("\t");
                if (tab < 0 || !/^[0-9]+$/.test(line.slice(0, tab)))
                    continue;
                const id = line.slice(0, tab);
                const preview = line.slice(tab + 1).replace(/\s+/g, " ").trim() || "(whitespace)";
                const image = imagePattern.exec(preview);
                const label = image ? image[2].toUpperCase() + " image · " + image[3] + " × " + image[4] : preview.startsWith("[[ binary data ") && preview.endsWith("]]") ? "Binary data" : preview;
                if (!(preview + " " + label).toLowerCase().includes(needle))
                    continue;
                rows.push({
                    kind: "clipboard",
                    clipboardId: id,
                    text: label,
                    detail: image ? image[1] : "Clipboard",
                    iconSource: "",
                    thumbnailSource: "",
                    image: !!image
                });
                if (rows.length === 1000)
                    break;
            }
            return {
                status: "ok",
                rows: rows
            };
        }

        function remember(rows) {
            const cache = Object.assign({}, previewCache);
            let order = previewOrder.slice();
            for (const row of rows) {
                cache[row.clipboardId] = row.thumbnailSource;
                order = order.filter(id => id !== row.clipboardId);
                order.push(row.clipboardId);
            }
            let bytes = order.reduce((total, id) => total + cache[id].length * 2, 0);
            while (order.length > maximumCachedPreviews || bytes > maximumCachedBytes) {
                const id = order.shift();
                bytes -= cache[id].length * 2;
                delete cache[id];
            }
            previewCache = cache;
            previewOrder = order;
        }

        // Listing text is independent of image decoding.
        QueryWorker {
            id: listing
            command: history.command
            operationName: "clipboard"
            collectOutput: true
            sendRequest: false
            timeoutMs: history.timeoutMs
            minimumLength: 0
            maximumResults: 1000
            debounceMs: history.query.trim().length === 0 ? 0 : 75
            active: history.active
            query: history.query
            decodeResponse: text => history.parseHistory(text)
            rowIsValid: row => typeof row.clipboardId === "string" && typeof row.text === "string"
            prepareRows: response => {
                history.previewIds = response.rows.filter(row => row.image && !history.previewCache[row.clipboardId]).slice(0, 64).map(row => row.clipboardId);
                return response.rows;
            }
        }

        QueryWorker {
            id: previews
            command: history.previewCommand
            operationName: "clipboard previews"
            active: history.active && listing.status === "ok" && history.previewIds.length > 0
            query: String(listing.generation)
            requestOptions: ({
                    ids: history.previewIds
                })
            minimumLength: 0
            maximumResults: 64
            debounceMs: 0
            timeoutMs: 5000
            rowIsValid: row => row !== null && typeof row.clipboardId === "string" && history.previewIds.includes(row.clipboardId) && typeof row.thumbnailSource === "string" && row.thumbnailSource.startsWith("data:image/png;base64,") && row.thumbnailSource.length <= 100000
            prepareRows: response => {
                history.remember(response.rows);
                return response.rows;
            }
        }
    }

    component IconResults: Scope {
        id: cache
        property bool active: true
        property bool opened: false
        property var names: []
        property var initialLooseIcons: ({})
        required property list<string> command
        required property list<string> watchCommand
        property int intervalMs: 60000
        property int debounceMs: 500
        property int timeoutMs: 5000
        property bool rendering: false
        readonly property bool busy: rendering || monitor.running
        property bool dirty: true
        property var snapshot: null
        property var pending: null
        property string fingerprint: ""
        property bool cancelled: false
        property bool timedOut: false
        property var requestedNames: []

        function resolveBadge(name) {
            if (!name)
                return "";
            const loose = snapshot ? snapshot.loose : initialLooseIcons;
            const themed = snapshot?.themed[name] || Quickshell.iconPath(name, true);
            return themed || (Object.prototype.hasOwnProperty.call(loose, name) ? loose[name] : "");
        }

        function resolve(icon) {
            return Icons.resolve(icon, name => {
                if (snapshot && Object.prototype.hasOwnProperty.call(snapshot.themed, name))
                    return snapshot.themed[name];
                return Quickshell.iconPath(name, true);
            }, snapshot ? snapshot.loose : initialLooseIcons);
        }

        function refresh() {
            if (!active || rendering || debounce.running)
                return;
            dirty = false;
            requestedNames = Array.from(new Set(names.concat(["application-x-executable", "text-x-generic", "accessories-calculator"]))).sort();
            cancelled = false;
            timedOut = false;
            worker.startedSuccessfully = false;
            worker.stdinEnabled = true;
            rendering = true;
            deadline.restart();
            worker.running = true;
        }

        function invalidate() {
            dirty = true;
            if (active)
                debounce.restart();
        }

        function startMonitor() {
            if (active && !monitor.running && watchCommand.length > 0)
                monitor.running = true;
        }

        function applyPending() {
            if (opened || !active || pending === null)
                return;
            const next = JSON.stringify(pending);
            if (next !== fingerprint) {
                fingerprint = next;
                snapshot = pending;
            }
            pending = null;
        }

        function finish(exitCode, exitStatus) {
            deadline.stop();
            if (!cancelled && !timedOut) {
                try {
                    if (exitCode !== 0 || exitStatus !== 0)
                        throw new Error("worker exitCode=" + exitCode + " exitStatus=" + exitStatus);
                    if (output.text.length > 32 * 1024 * 1024)
                        throw new Error("response exceeds 32 Mi characters");
                    const result = JSON.parse(output.text);
                    for (const field of ["themed", "loose"]) {
                        const values = result[field];
                        if (!values || typeof values !== "object" || Array.isArray(values) || !Object.values(values).every(value => typeof value === "string"))
                            throw new Error("invalid " + field + " map");
                    }
                    if (!requestedNames.every(name => Object.prototype.hasOwnProperty.call(result.themed, name)))
                        throw new Error("incomplete themed map");
                    pending = result;
                    applyPending();
                } catch (error) {
                    dirty = true;
                    console.error("harmony-launcher: icon refresh failed; retaining previous icons:", error.message);
                    rendering = false;
                    return;
                }
            }
            rendering = false;
            if (!cancelled && !timedOut && dirty)
                Qt.callLater(refresh);
        }

        Component.onCompleted: {
            Qt.callLater(startMonitor);
            invalidate();
        }
        onNamesChanged: invalidate()
        onOpenedChanged: applyPending()
        onActiveChanged: {
            if (active) {
                Qt.callLater(startMonitor);
                invalidate();
            } else {
                debounce.stop();
                pending = null;
                cancelled = true;
                if (worker.running)
                    worker.signal(9);
                if (monitor.running)
                    monitor.signal(9);
            }
        }

        Timer {
            id: debounce
            interval: cache.debounceMs
            onTriggered: cache.refresh()
        }
        Timer {
            interval: cache.intervalMs
            running: cache.active
            repeat: true
            onTriggered: {
                cache.startMonitor();
                if (cache.dirty)
                    cache.refresh();
            }
        }
        Timer {
            id: deadline
            interval: cache.timeoutMs
            onTriggered: {
                cache.timedOut = true;
                cache.dirty = true;
                console.error("harmony-launcher: icon refresh timed out; retaining previous icons; timeoutMs:", cache.timeoutMs);
                worker.signal(9);
            }
        }
        Process {
            id: worker
            command: cache.command
            stdinEnabled: true
            property bool startedSuccessfully: false
            onStarted: {
                startedSuccessfully = true;
                write(JSON.stringify(cache.requestedNames) + "\n");
                stdinEnabled = false;
            }
            onRunningChanged: {
                if (!running) {
                    Qt.callLater(() => {
                        if (cache.rendering && !worker.running && !worker.startedSuccessfully)
                            cache.finish(-1, -1);
                    });
                }
            }
            stdout: StdioCollector {
                id: output
            }
            stderr: SplitParser {
                onRead: line => console.warn("harmony-launcher icon refresh:", line)
            }
            // Installed metadata omits QProcess::ExitStatus's enum type.
            // qmllint disable signal-handler-parameters
            onExited: (exitCode, exitStatus) => cache.finish(exitCode, exitStatus)
            // qmllint enable signal-handler-parameters
        }

        Process {
            id: monitor
            command: cache.watchCommand
            stdout: SplitParser {
                onRead: line => {
                    if (line === "changed")
                        cache.invalidate();
                    else
                        console.error("harmony-launcher: invalid icon watcher response:", line);
                }
            }
            stderr: SplitParser {
                onRead: line => console.warn("harmony-launcher icon watcher:", line)
            }
            onRunningChanged: {
                if (!running && cache.active)
                    console.error("harmony-launcher: icon watcher stopped; retrying in", cache.intervalMs, "ms");
            }
        }
    }
}
