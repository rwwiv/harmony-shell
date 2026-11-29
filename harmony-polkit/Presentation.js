.pragma library

// Quickshell 0.3.2 omits Polkit's details map. Only recognize the exact English
// pkexec-128 templates; never guess from arbitrary/localized authorization text.
// cmdline_short may already contain " ... " from pkexec. Keep it unchanged.
function request(actionId, message) {
    if (actionId !== "org.freedesktop.policykit.exec")
        return null;
    const match = /^Authentication is needed to run `([^\r\n]+)' as (?:the super user|user ([^\r\n]+))$/.exec(message || "");
    if (!match)
        return null;
    return {command: match[1], target: match[2] || "root"};
}

function isFingerprintInstruction(message) {
    return /^Place your ((?:left|right) (?:thumb|(?:index|middle|ring|little) finger)) on the fingerprint reader$/.test(message || "");
}
