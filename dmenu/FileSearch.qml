import QtQuick

QueryProvider {
    property bool content: false
    command: ["harmony-launcher", content ? "--search-contents" : "--search-files"]
    operationName: content ? "content-search" : "file-search"
    debounceMs: content ? 600 : 75
    rowIsValid: row => row !== null && typeof row.name === "string" && typeof row.path === "string" && row.path.startsWith("/") && typeof row.uri === "string" && row.uri.startsWith("file:///")
}
