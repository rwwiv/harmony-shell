.pragma library

var labels = {
    "connected": "Connected", "disconnected": "Disconnected", "connecting": "Connecting…",
    "needs-login": "Sign in using Tailscale before connecting", "needs-approval": "Device approval required",
    "not-ready": "Tailscale is not ready", "other-user": "Tailscale is in use by another user",
    "not-installed": "Tailscale is not installed", "permission-denied": "Tailscale permission denied. Ask your administrator for operator access.",
    "service-unavailable": "Tailscale daemon unavailable", "timeout": "Tailscale request timed out; check state before retrying",
    "command-failed": "Tailscale command failed", "invalid-response": "Invalid Tailscale response",
    "unavailable": "Tailscale status unavailable", "profile-changed": "Account changed; review current settings and retry",
    "invalid-request": "Selection is no longer available", "setup-required": "Complete Tailscale setup outside Harmony",
    "unconfirmed": "Change not yet confirmed; check current state before retrying"
};
function valid(s) {
    return s !== null && typeof s === "object" && ["connected", "disconnected", "connecting", "needs-login", "needs-approval", "not-ready", "other-user"].includes(s.tailscale)
        && typeof s.profile === "string" && typeof s.tailnet === "string" && typeof s.exitNode === "string"
        && [s.acceptDns, s.acceptRoutes, s.allowLan, s.health, s.canToggle].every(x => typeof x === "boolean")
        && Array.isArray(s.ips) && s.ips.every(x => typeof x === "string")
        && Array.isArray(s.accounts) && s.accounts.every(x => x && typeof x.id === "string" && typeof x.label === "string" && typeof x.tailnet === "string" && typeof x.selected === "boolean")
        && Array.isArray(s.exits) && s.exits.every(x => x && typeof x.id === "string" && !!x.id && typeof x.address === "string" && !!x.address && typeof x.label === "string" && typeof x.online === "boolean")
        && new Set(s.exits.map(x => x.id)).size === s.exits.length && new Set(s.exits.map(x => x.address)).size === s.exits.length;
}
function view(snapshot) {
    var state = valid(snapshot) ? snapshot.tailscale : "unavailable";
    const exitNode = state === "connected" && !!snapshot.exitNode;
    return {connected: state === "connected", partial: state === "unavailable", connecting: state === "connecting", exitNode: exitNode, exitOffline: exitNode && snapshot.exitNodeOnline === false, title: labels[state], tailscale: labels[state], summary: "Tailscale: " + labels[state]};
}
function statusWord(snapshot, code) {
    if (code === "service-unavailable") return "Not running";
    if (code || !snapshot) return "Unknown";
    return {connected: "Connected", disconnected: "Disconnected", connecting: "Connecting…",
        "needs-login": "Signed out", "needs-approval": "Needs approval",
        "other-user": "In use by another user", "not-ready": "Unknown"}[snapshot.tailscale] || "Unknown";
}
function confirmedValue(snapshot, action) {
    if (!snapshot) return null;
    if (action === "enabled") return snapshot.tailscale === "connected";
    return snapshot[{"accept-dns": "acceptDns", "accept-routes": "acceptRoutes",
        "exit-node-allow-lan-access": "allowLan", "exit-node": "exitNode", "switch": "profile"}[action]];
}
function requestError(snapshot, available, intent) {
    if (!available || !snapshot) return "unavailable";
    if (intent.profile !== snapshot.profile || intent.tailnet !== snapshot.tailnet) return "profile-changed";
    const action = intent.action, value = intent.value;
    if (action === "switch") return snapshot.accounts.some(row => row.id === value) ? "" : "invalid-request";
    if (!snapshot.profile || !snapshot.canToggle) return "setup-required";
    if (action === "enabled") return typeof value === "boolean" && ["connected", "disconnected"].includes(snapshot.tailscale) ? "" : "invalid-request";
    if (action === "exit-node") return snapshot.tailscale === "connected" && typeof value === "string" && (!value || snapshot.exits.some(row => row.online && row.address === value && row.id === intent.identity)) ? "" : "invalid-request";
    if (["accept-dns", "accept-routes", "exit-node-allow-lan-access"].includes(action) && typeof value === "boolean")
        return action !== "exit-node-allow-lan-access" || snapshot.tailscale === "connected" && !!snapshot.exitNode ? "" : "invalid-request";
    return "invalid-request";
}
// Regional-indicator flag for a two-letter country code, as Tailscale's systray draws.
function flag(code) {
    if (typeof code !== "string" || !/^[A-Za-z]{2}$/.test(code)) return "";
    return String.fromCodePoint(...code.toUpperCase().split("").map(c => 0x1F1E6 + c.charCodeAt(0) - 65));
}
function fold(a, b) { return a.localeCompare(b, undefined, {sensitivity: "base"}); }
// Keep a disabled representative for locations with no online peers.
function betterExit(row, best) {
    if (!best) return true;
    return row.online !== best.online ? row.online : row.location.priority > best.location.priority;
}
// Location-based (Mullvad) exits grouped by country and city, sorted by name.
function countries(exits) {
    const byCode = {};
    for (const row of exits || []) {
        const loc = row.location;
        if (!loc) continue;
        const country = byCode[loc.countryCode] || (byCode[loc.countryCode] = {code: loc.countryCode, name: loc.country, best: null, cities: {}});
        const city = country.cities[loc.cityCode] || (country.cities[loc.cityCode] = {code: loc.cityCode, name: loc.city, best: null, peers: []});
        city.peers.push(row);
        if (betterExit(row, city.best)) city.best = row;
        if (betterExit(row, country.best)) country.best = row;
    }
    return Object.values(byCode).map(c => Object.assign(c, {flag: flag(c.code), cities: Object.values(c.cities).sort((a, b) => fold(a.name, b.name))})).sort((a, b) => fold(a.name, b.name));
}
