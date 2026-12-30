.pragma library

var states = ["stopped", "connecting", "up", "dropped", "failed", "legacy", "trial"];

function object(value) {
    return !!value && typeof value === "object" && !Array.isArray(value);
}

function nameValid(value) {
    return typeof value === "string" && /^[A-Za-z0-9][A-Za-z0-9_-]{0,47}$/.test(value);
}

function failureValid(value) {
    return value === null || object(value) && Number.isFinite(value.at) && value.at >= 0 && typeof value.message === "string";
}

function tunnelValid(value) {
    return object(value) && nameValid(value.name) && typeof value.host === "string" && typeof value.local === "string"
        && typeof value.remote === "string" && ["local", "remote"].includes(value.direction)
        && typeof value.enabled === "boolean" && states.includes(value.state)
        && typeof value.retrying === "boolean" && failureValid(value.lastFailure);
}

function validSnapshot(value) {
    return object(value) && value.version === 1 && Array.isArray(value.tunnels)
        && value.tunnels.every(tunnelValid) && new Set(value.tunnels.map(tunnel => tunnel.name)).size === value.tunnels.length;
}

function validReply(value) {
    return object(value) && value.version === 1 && Number.isSafeInteger(value.id) && value.id > 0
        && typeof value.ok === "boolean" && typeof value.error === "string";
}

function conflicted(tunnel) {
    return tunnel.state === "legacy" || tunnel.state === "trial";
}

function status(tunnel, current) {
    if (!current)
        return "Unknown";
    return ({stopped: "Stopped", connecting: "Connecting…", up: "Connected", dropped: "Dropped", failed: "Connection failed",
            legacy: "Legacy tunnel", trial: "Trial tunnel"})[tunnel.state] || "Unknown";
}

function summary(tunnels, available) {
    if (!available)
        return "Status unavailable";
    const connected = tunnels.filter(tunnel => tunnel.state === "up").length;
    const enabled = tunnels.filter(tunnel => tunnel.enabled).length;
    return connected ? connected + " connected" : enabled ? enabled + " enabled · none connected" : tunnels.length ? tunnels.length + " saved · none enabled" : "No saved tunnels";
}

function needsAttention(tunnel, current) {
    return current && (conflicted(tunnel) || (tunnel.enabled &&
        (["dropped", "failed"].includes(tunnel.state) || tunnel.retrying)));
}

function matchesDraft(tunnel, draft) {
    // The controller saves port numbers in decimal without leading zeros.
    const endpoint = value => value.startsWith("/") ? value : String(Number(value));
    return tunnel.name === draft.name && tunnel.host === draft.host && tunnel.direction === draft.direction && tunnel.local === endpoint(draft.local) && tunnel.remote === endpoint(draft.remote);
}

function creationError(draft, tunnels) {
    if (!nameValid(draft.name))
        return "Name must start with a letter or digit and use at most 48 letters, digits, hyphens or underscores.";
    if (tunnels.some(tunnel => tunnel.name === draft.name))
        return "A tunnel with this name already exists.";
    if (!draft.host || draft.host.startsWith("-") || /[\s\x00-\x1f]/.test(draft.host))
        return "Enter an SSH host or config alias, without spaces or options.";
    const localSocket = draft.local.startsWith("/");
    const remoteSocket = draft.remote.startsWith("/");
    if (localSocket !== remoteSocket)
        return "Use two port numbers or two absolute socket paths.";
    if (localSocket) {
        if (/[\x00\r\n:]/.test(draft.local + draft.remote))
            return "Socket paths cannot contain colons or newlines.";
    } else if (![draft.local, draft.remote].every(port => /^[0-9]+$/.test(port) && Number(port) >= 1 && Number(port) <= 65535)) {
        return "Ports must be numbers from 1 to 65535.";
    }
    if (!["local", "remote"].includes(draft.direction))
        return "Choose a forwarding direction.";
    return "";
}
