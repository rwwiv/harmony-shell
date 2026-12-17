.pragma library

let nextId = 0;

function identifier(pid) {
    return String(pid) + "-" + Date.now() + "-" + (++nextId);
}

function blockers(role, admitBars) {
    const result = {"qs-dmenu": "mapped"};
    if (role === "panel" || role === "history") {
        result["harmony-session"] = "mapped";
        result["harmony-session-static"] = "mapped";
        result["harmony-keybinds"] = "mapped";
    }
    if (role === "history")
        result["harmony-panel-popover"] = "mapped";
    if (admitBars)
        result["harmony-panel"] = "under-pointer";
    return result;
}

function lua(value) {
    if (value === null || value === undefined)
        return "nil";
    if (typeof value === "boolean" || typeof value === "number")
        return String(value);
    if (typeof value === "string")
        return '"' + value.replace(/[\\"\x00-\x1f\x7f]/g, character => "\\" + character.charCodeAt(0).toString().padStart(3, "0")) + '"';
    if (Array.isArray(value))
        return "{" + value.map(lua).join(",") + "}";
    return "{" + Object.keys(value).map(key => "[" + lua(key) + "]=" + lua(value[key])).join(",") + "}";
}

function parse(text) {
    if (typeof text !== "string" || text.length > 1024)
        return null;
    const fields = text.split("|");
    if (fields[0] !== "harmony-outside-v1")
        return null;
    if (fields.length === 2 && fields[1] === "reset")
        return {reset: true};
    if (fields.length !== 6 || !/^[0-9-]+$/.test(fields[1]))
        return null;
    const revision = Number(fields[2]);
    const sequence = Number(fields[4]);
    const inner = Number(fields[5]);
    if (!Number.isSafeInteger(revision) || revision < 1 || !Number.isSafeInteger(sequence) || sequence < 0 || !Number.isInteger(inner) || inner < 0 || inner > 32 || !["ack", "press"].includes(fields[3]))
        return null;
    return {id: fields[1], revision: revision, kind: fields[3], sequence: sequence, inner: inner};
}

function accepts(event, id, revision, armed, sequence) {
    return !!event && !event.reset && event.id === id && event.revision === revision && (event.kind === "ack" ? !armed : armed && event.sequence > sequence);
}

// Coordinates are window-local. The compositor supplies the native layer origin;
// neither Qt's synthetic Wayland global position nor a DPR conversion is needed.
function rect(window, item) {
    if (!window || !item || !item.visible || item.width <= 0 || item.height <= 0)
        return null;
    // mapToItem is not itself a binding to ancestor transforms.
    for (let parent = item; parent && parent !== window.contentItem; parent = parent.parent) {
        const transform = [parent.x, parent.y, parent.width, parent.height, parent.scale, parent.rotation];
        if (transform.some(value => !Number.isFinite(value)))
            return null;
    }
    const bounds = item.mapToItem(window.contentItem, 0, 0, item.width, item.height);
    const x = Math.max(0, bounds.x);
    const y = Math.max(0, bounds.y);
    const right = Math.min(window.width, bounds.x + bounds.width);
    const bottom = Math.min(window.height, bounds.y + bounds.height);
    return right > x && bottom > y ? {x: x, y: y, w: right - x, h: bottom - y} : null;
}
