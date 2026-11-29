import QtQuick
import Quickshell

Scope {
    id: root
    property bool active: false
    property string query: ""
    property list<string> command: ["cliphist", "list"]
    property list<string> previewCommand: ["harmony-launcher", "--preview-clipboard"]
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
        const imagePattern = /^\[\[ binary data (\d+(?:\.\d+)? \w+) (png|jpeg|jpg|gif|bmp|tiff|webp) (\d+)x(\d+) \]\]$/i;
        for (const line of text.split("\n")) {
            const tab = line.indexOf("\t");
            if (tab < 0 || !/^[0-9]+$/.test(line.slice(0, tab)))
                continue;
            const id = line.slice(0, tab);
            const preview = line.slice(tab + 1).replace(/\s+/g, " ").trim() || "(whitespace)";
            const image = imagePattern.exec(preview);
            const label = image ? image[2].toUpperCase() + " image · " + image[3] + " × " + image[4] : preview.startsWith("[[ binary data") && preview.endsWith("]]") ? "Binary data" : preview;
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

    QueryProvider {
        id: listing
        command: root.command
        operationName: "clipboard"
        collectOutput: true
        sendRequest: false
        timeoutMs: root.timeoutMs
        minimumLength: 0
        maximumResults: 1000
        debounceMs: root.query.trim().length === 0 ? 0 : 75
        active: root.active
        query: root.query
        decodeResponse: text => root.parseHistory(text)
        rowIsValid: row => typeof row.clipboardId === "string" && typeof row.text === "string"
        prepareRows: response => {
            root.previewIds = response.rows.filter(row => row.image && !root.previewCache[row.clipboardId]).slice(0, 64).map(row => row.clipboardId);
            return response.rows;
        }
    }

    QueryProvider {
        id: previews
        command: root.previewCommand
        operationName: "clipboard previews"
        active: root.active && listing.status === "ok" && root.previewIds.length > 0
        query: String(listing.generation)
        requestOptions: ({
                ids: root.previewIds
            })
        minimumLength: 0
        maximumResults: 64
        debounceMs: 0
        timeoutMs: 5000
        rowIsValid: row => row !== null && typeof row.clipboardId === "string" && root.previewIds.includes(row.clipboardId) && typeof row.thumbnailSource === "string" && row.thumbnailSource.startsWith("data:image/png;base64,") && row.thumbnailSource.length <= 100000
        prepareRows: response => {
            root.remember(response.rows);
            return response.rows;
        }
    }
}
