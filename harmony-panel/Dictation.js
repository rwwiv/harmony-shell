.pragma library

const keys = ["whisper.model", "whisper.language", "audio.device", "output.mode"];
function engineKeys(engine) {
    return engine === "whisper" ? keys : engine === "parakeet" ? ["parakeet.model", "audio.device", "output.mode"] : [];
}
function fields(engine) {
    return engine === "parakeet" ? ["parakeet.model", "", "audio.device", "output.mode"] : keys;
}
function languageLabel(snapshot, held) {
    const model = shownValue(snapshot, held || {}, "parakeet.model");
    if (["parakeet-unified-en-0.6b", "parakeet-tdt-0.6b-v2", "parakeet-tdt-0.6b-v2-int8"].includes(model))
        return "English";
    return ["parakeet-tdt-0.6b-v3", "parakeet-tdt-0.6b-v3-int8"].includes(model) ? "Automatic" : "Unknown";
}
const languageNames = {auto: "Automatic", en: "English", de: "German", es: "Spanish", fr: "French",
    it: "Italian", pt: "Portuguese", nl: "Dutch", ru: "Russian", ja: "Japanese", ko: "Korean", zh: "Chinese"};
function valueLabel(key, value) {
    if (!value)
        return "Unknown";
    if (key === "whisper.language")
        return value.split(",").map(code => Object.prototype.hasOwnProperty.call(languageNames, code) ? languageNames[code] : code).join(", ");
    const labels = {auto: "Automatic", default: "System default", type: "Type", paste: "Paste",
        clipboard: "Clipboard", file: "File"};
    return Object.prototype.hasOwnProperty.call(labels, value) ? labels[value] : value;
}
function shownValue(snapshot, held, key) {
    return Object.prototype.hasOwnProperty.call(held, key) ? held[key] : snapshot.configured[key] || "";
}
function pendingFor(snapshot, key) {
    return Object.prototype.hasOwnProperty.call(snapshot.pending, key) && !snapshot.settingsError;
}
function blockedReason(snapshot, key) {
    if (snapshot.settingsError === "restart_unconfirmed")
        return errorLabel(snapshot.settingsError);
    const batch = snapshot.inFlight || [];
    return batch.length && !batch.includes(key) ? "Restarting dictation…" : "";
}
function pruneHeld(snapshot, held) {
    const kept = {};
    for (const key of Object.keys(held)) {
        if (Object.prototype.hasOwnProperty.call(snapshot.pending, key) || (snapshot.inFlight || []).includes(key))
            kept[key] = held[key];
    }
    return kept;
}
function selectorValues(snapshot, key) {
    const choices = snapshot.choices[key] || [];
    const configured = snapshot.configured[key];
    // A custom setting outside the presets is a cancellation target, not a new preset.
    return configured && pendingFor(snapshot, key) && !choices.includes(configured)
        ? [configured].concat(choices) : choices;
}
function selectDecision(snapshot, held, key, value) {
    let reason = "";
    if (!engineKeys(snapshot.engine).includes(key) || !selectorValues(snapshot, key).includes(value))
        reason = "invalid";
    else if (blockedReason(snapshot, key))
        reason = "blocked";
    else if ((snapshot.inFlight || []).includes(key))
        reason = "in-flight";
    else if (value === shownValue(snapshot, held, key) && !snapshot.settingsError && !pendingFor(snapshot, key))
        reason = "unchanged";
    return {send: !reason, hold: !reason && value !== shownValue(snapshot, held, key), reason: reason};
}
function normalize(snapshot) {
    return Object.assign({}, snapshot, {waitingFor: snapshot.waitingFor === undefined ? "" : snapshot.waitingFor,
        inFlight: snapshot.inFlight === undefined ? [] : snapshot.inFlight,
        settingsError: snapshot.settingsError === undefined ? "" : snapshot.settingsError});
}
function reconcileAdmissions(snapshot, outstanding) {
    const pending = Object.assign({}, snapshot.pending);
    const remaining = {};
    let rejection = "";
    for (const key of Object.keys(outstanding)) {
        const request = outstanding[key];
        if (snapshot.id === request.id && snapshot.admissionError)
            rejection = snapshot.admissionError;
        if (snapshot.id < request.id) {
            remaining[key] = request;
            if (request.engine === snapshot.engine)
                pending[key] = request.value;
        }
    }
    return {snapshot: Object.assign({}, snapshot, {pending: pending}), outstanding: remaining, rejection: rejection};
}
function settingsFeedback(snapshot, lostRequest) {
    return errorLabel(snapshot.settingsError) || (lostRequest ? "Settings not confirmed." : "");
}
const states = ["unknown", "idle", "recording", "streaming", "transcribing", "stopped"];

function empty() {
    return {version: 1, engine: "", available: false, settingsAvailable: false, state: "unknown", elapsed: null,
        configured: {}, applied: {}, pending: {}, choices: {}, phase: "idle", error: "", id: 0,
        waitingFor: "", inFlight: [], settingsError: ""};
}

function validText(value) {
    return typeof value === "string" && value.length > 0 && value.length <= 256 && !/[\x00-\x1f\x7f]/.test(value);
}

function validMap(value, lists, allowed) {
    if (!value || typeof value !== "object" || Array.isArray(value))
        return false;
    return Object.keys(value).every(key => allowed.includes(key) && (lists
        ? Array.isArray(value[key]) && value[key].length <= 256 && value[key].every(validText)
        : validText(value[key])));
}

function valid(value) {
    const allowed = value ? engineKeys(value.engine) : [];
    return value && value.version === 1 && typeof value.available === "boolean"
        && ["", "whisper", "parakeet"].includes(value.engine)
        && typeof value.settingsAvailable === "boolean" && states.includes(value.state)
        && (value.elapsed === null || Number.isInteger(value.elapsed) && value.elapsed >= 0)
        && ["idle", "queued", "applying", "confirming", "failed"].includes(value.phase)
        && typeof value.error === "string" && /^[a-z_]{0,64}$/.test(value.error)
        && (value.waitingFor === undefined || ["", "dictation", "meeting", "service"].includes(value.waitingFor))
        && (value.settingsError === undefined || typeof value.settingsError === "string" && /^[a-z_]{0,64}$/.test(value.settingsError))
        && (value.admissionError === undefined || ["", "choice_unavailable", "write_in_flight"].includes(value.admissionError))
        && (value.inFlight === undefined || Array.isArray(value.inFlight) && value.inFlight.length <= allowed.length
            && value.inFlight.every(key => allowed.includes(key)) && new Set(value.inFlight).size === value.inFlight.length)
        && Number.isInteger(value.id) && value.id >= 0 && value.id <= 2147483647
        && validMap(value.configured, false, allowed) && validMap(value.applied, false, allowed)
        && validMap(value.pending, false, allowed) && validMap(value.choices, true, allowed)
        && (!value.settingsAvailable || allowed.length > 0 && allowed.every(key => validText(value.configured[key]) && Array.isArray(value.choices[key])));
}

function elapsed(seconds) {
    return Math.floor(seconds / 60) + ":" + (seconds % 60 < 10 ? "0" : "") + seconds % 60;
}

function diagnostic(line) {
    const operations = ["status", "record", "settings", "config_readback", "restart", "capabilities", "request", "worker"];
    const errors = ["internal_failure", "status_shape", "status_conflict", "request_version", "request_id",
        "request_shape", "request_order", "request_limit", "schema_shape", "schema_unsupported", "schema_keys",
        "engine_unsupported", "schema_key_unsupported", "schema_source", "inventory_shape", "inventory_values",
        "output_modes", "config_path", "command_unavailable", "command_timeout", "command_output_limit",
        "command_failed", "command_encoding", "command_json", "meeting_status_unsupported", "meeting_read",
        "config_limit", "config_read", "config_readback", "config_key", "record_operation", "service_identity",
        "service_context", "service_arguments", "service_config", "service_environment", "choice_unavailable", "write_in_flight",
        "record_queue_limit", "record_unconfirmed", "record_expired", "record_unavailable", "config_conflict",
        "activity_changed", "restart_unconfirmed", "snapshot_limit"];
    try {
        if (line.length <= 256) {
            const value = JSON.parse(line);
            if (operations.includes(value.operation) && errors.includes(value.error))
                return value.operation + ": " + value.error;
        }
    } catch (_) {}
    return "operation failure";
}

function feedback(snapshot, interrupted) {
    if (snapshot.state === "recording" || snapshot.state === "streaming")
        return snapshot.elapsed === null ? "Recording" : elapsed(snapshot.elapsed);
    if (snapshot.state === "transcribing")
        return "Transcribing";
    return snapshot.state === "unknown" && interrupted ? "Dictation unknown" : "";
}

function errorLabel(code) {
    if (!code)
        return "";
    if (code === "config_conflict")
        return "Settings changed elsewhere. Choose again.";
    if (code === "activity_changed")
        return "Settings not confirmed. Choose again to retry.";
    if (code === "restart_unconfirmed")
        return "Dictation restart not confirmed yet.";
    if (code === "choice_unavailable")
        return "Choice unavailable. Choose again.";
    if (code === "write_in_flight")
        return "Settings are being applied. Choose again when finished.";
    return "Settings not confirmed. Choose again to retry.";
}
