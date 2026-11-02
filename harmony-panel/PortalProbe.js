.pragma library

function associationRecords(snapshot) {
    if (!snapshot || snapshot.available !== true || !Array.isArray(snapshot.interfaces))
        return [];
    return snapshot.interfaces.filter(item => item && item.available === true && item.kind === "wifi"
        && item.connected === true && typeof item.name === "string" && item.name.length > 0
        && typeof item.interface === "string" && /^[A-Za-z0-9_.:-]{1,15}$/.test(item.interface)
        && !/[\r\n]/.test(item.interface));
}

function candidate(snapshot, enabled) {
    return enabled === true ? associationRecords(snapshot).find(record => Array.isArray(record.addresses)
        && record.addresses.length > 0 && Array.isArray(record.primaryFamilies)
        && record.primaryFamilies.some(family => family === 4 || family === 6)) || null : null;
}

function classify(line) {
    const malformed = {result: "unknown", code: "malformed", elapsedMs: 0};
    let value;
    try { value = typeof line === "string" && line.length <= 512 ? JSON.parse(line) : null; } catch (_) { return malformed; }
    const codes = {
        online: ["ok"], portal: ["status-portal", "body-portal"],
        unknown: ["status-other", "resolve-failed", "resolve-timeout", "resolver-absent", "bind-refused",
            "connect-failed", "connect-timeout", "read-timeout", "reset", "malformed", "deadline",
            "interface-missing", "bad-input", "killed", "helper-missing"]
    };
    if (!value || !Object.prototype.hasOwnProperty.call(codes, value.result)
        || !codes[value.result].includes(value.code) || !Number.isInteger(value.elapsedMs) || value.elapsedMs < 0)
        return malformed;
    return {result: value.result, code: value.code, elapsedMs: value.elapsedMs};
}

function reopenDue(lastMs, nowMs, reopenMs) {
    return Number.isFinite(nowMs) && nowMs - lastMs >= reopenMs;
}
