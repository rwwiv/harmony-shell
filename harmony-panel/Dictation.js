.pragma library

const keys = ["whisper.model", "whisper.language", "audio.device", "output.mode"];
function engineKeys(engine) {
    return engine === "whisper" ? keys : engine === "parakeet" ? ["parakeet.model", "audio.device", "output.mode"] : [];
}
function fields(engine) {
    return engine === "parakeet" ? ["parakeet.model", "", "audio.device", "output.mode"] : keys;
}
function languageLabel(snapshot) {
    const model = snapshot.pending["parakeet.model"] || snapshot.configured["parakeet.model"] || "";
    if (["parakeet-unified-en-0.6b", "parakeet-tdt-0.6b-v2", "parakeet-tdt-0.6b-v2-int8"].includes(model))
        return "English";
    return "Automatic";
}
const states = ["unknown", "idle", "recording", "streaming", "transcribing", "stopped"];

function empty() {
    return {version: 1, engine: "", available: false, settingsAvailable: false, state: "unknown", elapsed: null,
        configured: {}, applied: {}, pending: {}, choices: {}, phase: "idle", error: "", id: 0};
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
        "service_context", "service_arguments", "service_config", "service_environment", "choice_unavailable",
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
        return "Configuration changed elsewhere. Select again to retry.";
    if (code === "activity_changed")
        return "Dictation became active. Select again when idle.";
    if (code === "restart_unconfirmed")
        return "Restart not confirmed. Waiting for service recovery.";
    if (code.startsWith("record_"))
        return "Recording request not confirmed.";
    return "Settings not confirmed. Select again to retry.";
}
