.pragma library

function failure(actionId, code, detail) {
    const label = {"session.lock": "Lock", "session.suspend": "Sleep", "session.logout": "Log out", "session.restart": "Restart", "session.shutdown": "Shut down"}[actionId] || "Session action";
    if (actionId === "session.lock") {
        if (code === "command-missing") return "Lock isn't available: " + detail + " not found.";
        if (code === "exit") return "Lock didn't start.";
        if (code === "timeout") return "Lock timed out.";
    }
    if (actionId === "session.suspend") {
        if (code === "suspend-unsupported") return "Sleep isn't supported on this computer.";
        if (code === "suspend-blocked") return "Sleep is currently unavailable.";
        if (code === "suspend-check-failed") return "Couldn't check whether this computer can sleep.";
        if (code === "suspend-inhibited" && detail) return "Sleep blocked by " + detail + ".";
        if (code === "timeout") return "Sleep timed out.";
        if (code) return "Sleep didn't start.";
    }
    return label + " could not be completed.";
}

function notice(label, code, detail) {
    const actionId = {"Lock": "session.lock", "Sleep": "session.suspend"}[label];
    const body = actionId ? failure(actionId, code, detail) : detail || label + " could not be completed.";
    return ["timeout", "2s", "notify-send", "--app-name=Harmony", "--urgency=normal", "--expire-time=0", label + " failed", body];
}

function learnUnsupported(learned, actionId, code) {
    return learned || actionId === "session.suspend" && code === "suspend-unsupported";
}
