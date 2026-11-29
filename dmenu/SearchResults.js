function key(row) {
    if (!row)
        return "";
    if (row.kind === "mode")
        return "mode:" + row.mode;
    if (row.kind === "emoji")
        return "emoji:" + row.value;
    if (row.kind === "clipboard")
        return "clipboard:" + row.clipboardId;
    if (row.kind === "calculation")
        return "calculation:" + row.detail;
    if (row.kind === "file")
        return "file:" + row.uri;
    if (row.desktopId)
        return "app:" + row.desktopId;
    return "stdin:" + row.index;
}

function calculationRows(rows, expression, iconSource) {
    return rows.map(row => ({
        kind: "calculation",
        text: row.value,
        value: row.value,
        detail: expression,
        iconSource: iconSource
    }));
}

function fileRows(rows, iconSource, content) {
    return rows.map(row => ({
        kind: "file",
        text: row.name.replace(/[\r\n\t]/g, " "),
        detail: (content ? "File contents · " : "File · ") + row.path.replace(/[\r\n\t]/g, " "),
        path: row.path,
        uri: row.uri,
        iconSource: iconSource
    }));
}

function combinedFiles(filenameProvider, contentProvider, query, iconSource) {
    const filenames = filenameProvider.resultQuery === query ? filenameProvider.rows : [];
    // Hold out-of-order content until filenames settle. Failures still allow
    // content results, and each provider retains its own stale-response gate.
    const contents = filenameProvider.status !== "searching" && contentProvider.resultQuery === query ? contentProvider.rows : [];
    const seen = new Set(filenames.map(row => row.uri));
    return fileRows(filenames, iconSource).concat(fileRows(contents.filter(row => {
        if (seen.has(row.uri))
            return false;
        seen.add(row.uri);
        return true;
    }), iconSource, true));
}

function hasCurrentFile(provider, query, path) {
    return provider.active && provider.resultQuery === query && provider.rows.some(row => row.path === path);
}

function fileStatus(filenameStatus, contentStatus) {
    for (const status of ["error", "timeout", "unavailable", "searching"])
        if (filenameStatus === status || contentStatus === status)
            return status;
    return filenameStatus;
}
