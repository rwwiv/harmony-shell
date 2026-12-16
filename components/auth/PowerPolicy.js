.pragma library

// Only logind's canonical, single-string busctl reply is accepted. Unknown
// future values fail closed instead of acquiring meaning through coercion.
var maxBytes = 4096;

function method(action) {
    if (action === "restart") return "Reboot";
    if (action === "shutdown") return "PowerOff";
    if (action === "suspend") return "Suspend";
    return "";
}

function capability(text) {
    if (typeof text !== "string" || text.length > maxBytes)
        return "";
    const match = /^s "(yes|no|na|challenge|inhibited|inhibitor-blocked|challenge-inhibitor-blocked)"\n?$/.exec(text);
    return match && match[0] === text ? match[1] : "";
}

function allowed(value) {
    return value === "yes";
}

function busCommand(probe) {
    return ["/usr/bin/busctl", "--system", "--no-pager", "--auto-start=no",
        "--allow-interactive-authorization=no", "--timeout=" + (probe ? "3s" : "5s")];
}

function validOwner(value) {
    return typeof value === "string" && value.length <= 255 && /^:[0-9]+\.[0-9]+$/.test(value)
        && !/[\r\n\u2028\u2029]/.test(value);
}

function owner(text) {
    if (typeof text !== "string" || text.length > maxBytes) return "";
    const match = /^s "(:[0-9]+\.[0-9]+)"\n?$/.exec(text);
    return match && match[0] === text && validOwner(match[1]) ? match[1] : "";
}

function command(action, probe, destination) {
    const name = method(action);
    if (name === "" || typeof probe !== "boolean" || !validOwner(destination)) return [];
    const argv = busCommand(probe).concat(["call", destination, "/org/freedesktop/login1",
        "org.freedesktop.login1.Manager", (probe ? "Can" : "") + name]);
    return probe ? argv : argv.concat(["b", "false"]);
}

function inspectionCommand(kind, destination) {
    if (kind === "owner")
        return busCommand(true).concat(["call", "org.freedesktop.DBus", "/org/freedesktop/DBus",
            "org.freedesktop.DBus", "GetNameOwner", "s", "org.freedesktop.login1"]);
    if ((kind !== "shutdown" && kind !== "sleep") || !validOwner(destination)) return [];
    // Use call rather than get-property: busctl's latter implementation does
    // not apply its auto-start, authorization and timeout switches to the RPC.
    return busCommand(true).concat(["call", destination, "/org/freedesktop/login1",
        "org.freedesktop.DBus.Properties", "Get", "ss", "org.freedesktop.login1.Manager",
        kind === "shutdown" ? "PreparingForShutdown" : "PreparingForSleep"]);
}

function preparing(text) {
    if (typeof text !== "string" || text.length > maxBytes) return null;
    const match = /^v b (true|false)\n?$/.exec(text);
    return match && match[0] === text ? match[1] === "true" : null;
}

function monitorCommand(destination) {
    if (!validOwner(destination)) return [];
    // GLib still requests StartServiceByName, but a unique connection name has
    // no activatable service. It falls back to GetNameOwner after that error.
    return ["/usr/bin/gdbus", "monitor", "--system", "--dest", destination,
        "--object-path", "/org/freedesktop/login1"];
}

// Lines are unmodified gdbus output without their newline. Unrelated logind
// signals are ignored; malformed lifecycle signals must not look like an end.
function monitorLine(line, destination) {
    if (!validOwner(destination) || typeof line !== "string" || line.length > maxBytes || /[\x00-\x1f\x7f\u2028\u2029]/.test(line))
        return {type: "invalid"};
    if (line === "Monitoring signals on object /org/freedesktop/login1 owned by " + destination)
        return {type: "header"};
    if (line === "The name " + destination + " is owned by " + destination)
        return {type: "owner"};
    if (line === "The name " + destination + " does not have an owner")
        return {type: "lost"};
    if (line.indexOf("The name ") === 0 || line.indexOf("Monitoring signals ") === 0)
        return {type: "invalid"};
    const prefix = "/org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareFor";
    const match = /^(Shutdown|Sleep) \((true|false),\)$/.exec(line.slice(prefix.length));
    if (line.indexOf(prefix) === 0 && match)
        return {type: "transition", kind: match[1] === "Shutdown" ? "shutdown" : "sleep", active: match[2] === "true"};
    if (line.indexOf(prefix + "Shutdown ") === 0 || line.indexOf(prefix + "Sleep ") === 0)
        return {type: "invalid"};
    return {type: "ignore"};
}

// busctl renders the server error message, not its D-Bus error name. Match
// entire known denial messages only, never substrings or generic exit codes.
function definiteDenial(text) {
    if (typeof text !== "string" || text.length > maxBytes) return false;
    const messages = ["Access denied", "Interactive authentication required.",
        "Interactive authentication required",
        "Access denied as the requested operation requires interactive authentication. However, interactive authentication has not been enabled by the calling program."];
    for (let i = 0; i < messages.length; ++i) {
        if (text === "Call failed: " + messages[i] || text === "Call failed: " + messages[i] + "\n")
            return true;
    }
    return false;
}

function lifecycle() {
    return {request: "", shutdown: false, sleep: false, shutdownSeen: false, sleepSeen: false};
}

function copyLifecycle(value) {
    return {request: value.request, shutdown: value.shutdown, sleep: value.sleep,
        shutdownSeen: value.shutdownSeen, sleepSeen: value.sleepSeen};
}

function begin(value, action) {
    const next = copyLifecycle(value);
    if (method(action) !== "") next.request = action === "suspend" ? "sleep" : "shutdown";
    return next;
}

function held(value) {
    return value.request !== "" || value.shutdown || value.sleep;
}

function denied(value) {
    const next = copyLifecycle(value);
    next.request = "";
    return next;
}

function monitorLost(value) {
    const next = copyLifecycle(value);
    // An end after an observation gap is not a positively observed true→false.
    next.shutdownSeen = false;
    next.sleepSeen = false;
    return next;
}

function observe(value, kind, active) {
    const next = copyLifecycle(value);
    if ((kind !== "shutdown" && kind !== "sleep") || typeof active !== "boolean") return next;
    const seen = kind + "Seen";
    if (active) {
        next[kind] = true;
        next[seen] = true;
    } else if (next[seen]) {
        next[kind] = false;
        next[seen] = false;
        if (next.request === kind) next.request = "";
    }
    return next;
}

function snapshot(value, kind, active) {
    // Replies arrive on a different connection from signals. A false sample
    // must never release an existing hold; a stale true may conservatively hold
    // until another observed transition, rather than accidentally resume auth.
    return active === true ? observe(value, kind, true) : copyLifecycle(value);
}
