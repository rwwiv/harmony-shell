.pragma library

// hyprctl --batch emits successive JSON documents, not one enclosing array.
function parseBatch(text) {
    if (text.length > 4 * 1024 * 1024)
        throw new Error("Compositor snapshot exceeds 4 MiB");
    const values = [];
    let index = 0;
    while (index < text.length) {
        while (index < text.length && /\s/.test(text[index]))
            index++;
        if (index === text.length)
            break;
        if (text[index] !== "{" && text[index] !== "[")
            throw new Error("Invalid compositor batch response");
        const start = index;
        let depth = 0;
        let quoted = false;
        let escaped = false;
        do {
            const character = text[index++];
            if (quoted) {
                if (escaped)
                    escaped = false;
                else if (character === "\\")
                    escaped = true;
                else if (character === '"')
                    quoted = false;
            } else if (character === '"') {
                quoted = true;
            } else if (character === "{" || character === "[") {
                depth++;
            } else if (character === "}" || character === "]") {
                depth--;
            }
        } while (index < text.length && (depth > 0 || quoted));
        if (depth !== 0 || quoted)
            throw new Error("Incomplete compositor batch response");
        values.push(JSON.parse(text.slice(start, index)));
        if (values.length > 4)
            throw new Error("Too many compositor batch responses");
    }
    if (values.length !== 4)
        throw new Error("Incomplete compositor snapshot");
    return values;
}

function overlaysMapped(value, includeNotifications) {
    if (!value || typeof value !== "object")
        return false;
    if (["harmony-screenshot", "harmony-screenshot-preview"].includes(value.namespace))
        return true;
    if (!includeNotifications && ["harmony-notifications", "harmony-notification-list"].includes(value.namespace))
        return true;
    return Object.values(value).some(child => overlaysMapped(child, includeNotifications));
}

function visibleWindows(monitors, clients) {
    const visible = [];
    for (const client of clients) {
        if (!client || typeof client.mapped !== "boolean" || typeof client.hidden !== "boolean")
            throw new Error("Invalid compositor window state");
        const monitor = monitors.find(candidate => candidate.id === client.monitor);
        if (!monitor || !client.mapped || client.hidden)
            continue;
        if (!client.workspace || !Number.isInteger(client.workspace.id) || typeof client.pinned !== "boolean" || typeof client.floating !== "boolean")
            throw new Error("Invalid compositor window workspace");
        const workspaces = [monitor.activeWorkspace?.id, monitor.specialWorkspace?.id].filter(Number.isInteger);
        if (!client.pinned && !workspaces.includes(client.workspace.id) || client.visible === false)
            continue;
        if (!Array.isArray(client.at) || !Array.isArray(client.size) || client.at.length !== 2 || client.size.length !== 2 || !client.at.every(Number.isFinite) || !client.size.every(value => Number.isFinite(value) && value > 0))
            throw new Error("Invalid compositor window bounds");
        visible.push(client);
    }
    function order(client) {
        return [client.workspace.id < 0 ? 0 : 1, client.fullscreen ? 0 : 1, client.floating ? 0 : 1, Number.isFinite(client.focusHistoryID) ? client.focusHistoryID : 9999];
    }
    visible.sort((a, b) => {
        const left = order(a);
        const right = order(b);
        for (let index = 0; index < left.length; index++) {
            if (left[index] !== right[index])
                return left[index] - right[index];
        }
        return 0;
    });
    return visible.map(client => ({ x: client.at[0], y: client.at[1], width: client.size[0], height: client.size[1] }));
}

function snapshot(text, includeNotifications) {
    const values = parseBatch(text);
    const [layers, monitors, clients, cursor] = values;
    if (!layers || typeof layers !== "object" || Array.isArray(layers) || !Array.isArray(monitors) || !monitors.length || !Array.isArray(clients) || !cursor || !Number.isFinite(cursor.x) || !Number.isFinite(cursor.y))
        throw new Error("Invalid compositor snapshot shape");
    for (const monitor of monitors) {
        if (!monitor || !Number.isInteger(monitor.id) || !monitor.activeWorkspace || typeof monitor.activeWorkspace !== "object")
            throw new Error("Invalid compositor monitor state");
    }
    if (overlaysMapped(layers, includeNotifications))
        return { blocked: true };
    return { blocked: false, cursor: cursor, windows: visibleWindows(monitors, clients) };
}
