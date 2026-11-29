.pragma library

var marker = "HARMONY_SCREENSHOT_RESULT ";

function parse(line, runtimeDirectory) {
    const index = line.indexOf(marker);
    if (index < 0)
        return null;
    if (line.length > 16384)
        throw new Error("Screenshot result is too large");
    const value = JSON.parse(line.slice(index + marker.length));
    const runtime = String(runtimeDirectory || "").replace(/\/+$/, "");
    const filename = /^screenshot-\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}-\d{6}\.png$/;
    if (!value || value.version !== 2 || value.staged !== true || typeof value.path !== "string" || !runtime.startsWith("/") || !value.path.startsWith(runtime + "/"))
        throw new Error("Invalid screenshot result path");
    const parts = value.path.slice(runtime.length + 1).split("/");
    if (parts.length !== 2 || !/^harmony-shot-[A-Za-z0-9_-]+$/.test(parts[0]) || !filename.test(parts[1]))
        throw new Error("Invalid staged screenshot path");
    if (typeof value.screenName !== "string" || value.screenName.length > 512 || typeof value.warning !== "string" || value.warning.length > 2048)
        throw new Error("Invalid screenshot result metadata");
    return { path: value.path, staged: true, screenName: value.screenName, warning: value.warning };
}

function fileUrl(path) {
    return path ? "file://" + encodeURIComponent(path).replace(/%2F/g, "/") : "";
}
