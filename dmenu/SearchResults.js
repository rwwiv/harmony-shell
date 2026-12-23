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

function parentFolder(path, home) {
    const folder = path.slice(0, path.lastIndexOf("/")) || "/";
    const display = home && (folder === home || folder.startsWith(home + "/")) ? "~" + folder.slice(home.length) : folder;
    return display.replace(/[\r\n\t]/g, " ");
}

function fileRows(rows, iconSource, resolveBadge, content, home) {
    return rows.map(row => ({
        kind: "file",
        text: row.name.replace(/[\r\n\t]/g, " "),
        detail: parentFolder(row.path, home),
        contentMatch: content,
        path: row.path,
        uri: row.uri,
        iconSource: iconSource,
        badgeSource: resolveBadge(row.badge)
    }));
}

function combinedFiles(filenameProvider, contentProvider, query, iconSource, resolveBadge, home) {
    const filenames = filenameProvider.resultQuery === query ? filenameProvider.rows : [];
    // Hold out-of-order content until filenames settle. Failures still allow
    // content results, and each provider retains its own stale-response gate.
    const contents = filenameProvider.status !== "searching" && contentProvider.resultQuery === query ? contentProvider.rows : [];
    const seen = new Set(filenames.map(row => row.uri));
    return fileRows(filenames, iconSource, resolveBadge, false, home).concat(fileRows(contents.filter(row => {
        if (seen.has(row.uri))
            return false;
        seen.add(row.uri);
        return true;
    }), iconSource, resolveBadge, true, home));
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
