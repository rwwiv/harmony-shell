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
    return {connected: state === "connected", partial: state === "unavailable", title: labels[state], tailscale: labels[state], summary: "Tailscale: " + labels[state]};
}
function glyph(state) { return state.connected ? "󰒙" : state.partial ? "?" : "󰦜"; }
