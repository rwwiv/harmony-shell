.pragma library
.import "../components/auth/DisplayScale.js" as Scale

var maxBytes = 1048576;
var maxOutputs = 64;
var maxModes = 1024;
var maxAttempts = 64;

function connector(value) {
    return typeof value === "string" && value.length > 0 && value.length <= 128
        && /^[A-Za-z0-9_.:-]+$/.test(value) && !/[\r\n\u2028\u2029]/.test(value)
        && value !== "-" && value !== "--";
}

function validSocket(value) {
    return typeof value === "string" && value.length > 0 && value.length <= 4096
        && value.indexOf("\x00") < 0;
}

function integer(value, limit) {
    return typeof value === "number" && isFinite(value) && Math.floor(value) === value
        && value > 0 && value <= limit;
}

function mode(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value)
        && integer(value.width, 32768) && integer(value.height, 32768)
        && integer(value.refresh, 2000000);
}

function resolution(value) {
    return value.width + "x" + value.height;
}

function signature(change) {
    return (change.kind || "refresh") + ":" + change.resolution + "@"
        + (change.kind === "scale" ? Math.round(change.to * 120) : change.to);
}

function outputScale(value) {
    return typeof value === "number" && Number.isFinite(value) && value > 0 && value <= 16;
}

function sameScale(first, second) {
    return outputScale(first) && outputScale(second) && Math.round(first * 120) === Math.round(second * 120);
}

function command(socket, change) {
    if (!validSocket(socket)) return [];
    const argv = ["/usr/bin/timeout", "--signal=TERM", "--kill-after=1s", "3s",
        "/usr/bin/swaymsg", "--socket", socket, "--raw"];
    if (!change) return argv.concat(["-t", "get_outputs"]);
    if (change.kind && change.kind !== "refresh" && change.kind !== "scale") return [];
    if (change.kind === "scale") {
        if (!connector(change.output) || !mode({width: change.width, height: change.height, refresh: 1})
                || !outputScale(change.from) || !Number.isFinite(change.to) || change.to < 0.5 || change.to > 4)
            return [];
        return argv.concat(["-t", "command", "output \"" + change.output + "\" scale " + change.to.toFixed(8)]);
    }
    if (!connector(change.output) || !mode({width: change.width, height: change.height, refresh: change.to})
        || !integer(change.from, 2000000) || change.to <= change.from) return [];
    return argv.concat(["-t", "command", "output \"" + change.output + "\" mode "
        + resolution(change) + "@" + (change.to / 1000).toFixed(3) + "Hz"]);
}

function diagnostic(output, reason, kind) {
    return {output: output, resolution: "", from: 0, to: 0, reason: reason, kind: kind || "refresh"};
}

function nativeDpi(output, metrics) {
    const metric = metrics.find(entry => entry && entry.name === output.name);
    const rect = output.rect;
    if (metric && metric.cachedResolution === resolution(output.current_mode)
            && Number.isFinite(metric.cachedDpi) && metric.cachedDpi >= 50 && metric.cachedDpi <= 500)
        return metric.cachedDpi;
    // On Qt Wayland, QScreen DPR may round up (e.g. 2 for a 4/3 output).
    // Density is in output-logical units/mm: recover native DPI using Sway's
    // actual scale, only after Qt's geometry agrees with that IPC snapshot.
    if (!metric || !rect || !integer(rect.width, 65536) || !integer(rect.height, 65536)
            || !Number.isFinite(metric.width) || !Number.isFinite(metric.height)
            || Math.abs(metric.width - rect.width) > 1 || Math.abs(metric.height - rect.height) > 1
            || !Number.isFinite(metric.density) || metric.density <= 0 || !outputScale(output.scale))
        return 0;
    const dpi = metric.density * 25.4 * output.scale;
    return Number.isFinite(dpi) && dpi >= 50 && dpi <= 500 ? dpi : 0;
}

// Refresh values are Sway's integer millihertz, never logical screen geometry.
// Invalid snapshots never authorize requests or clear the disconnect cache.
function plan(text, metrics, scaling, maximumRefresh) {
    const result = {ok: false, outputs: [], changes: [], diagnostics: []};
    let values;
    if (typeof text !== "string" || text.length > maxBytes) {
        result.diagnostics.push(diagnostic("", "reply-limit"));
        return result;
    }
    try { values = JSON.parse(text); }
    catch (error) {
        result.diagnostics.push(diagnostic("", "invalid-json"));
        return result;
    }
    if (!Array.isArray(values) || values.length > maxOutputs) {
        result.diagnostics.push(diagnostic("", "invalid-outputs"));
        return result;
    }
    const names = Object.create(null);
    for (let i = 0; i < values.length; i++) {
        const output = values[i];
        if (!output || !connector(output.name) || names[output.name]) {
            result.diagnostics.push(diagnostic("", "invalid-or-duplicate-connector"));
            return result;
        }
        names[output.name] = true;
    }
    result.ok = true;
    for (let i = 0; i < values.length; i++) {
        const output = values[i];
        const current = output.current_mode;
        const active = output.active === true && output.enabled !== false
            && output.power !== false && output.dpms !== false
            && output.non_desktop !== true && output["non-desktop"] !== true;
        const observed = {name: output.name, active: active, mode: mode(current) ? current : null,
            scale: outputScale(output.scale) ? output.scale : null, dpi: 0};
        result.outputs.push(observed);
        if (!active) continue;
        if (!mode(current)) {
            result.diagnostics.push(diagnostic(output.name, "invalid-current-mode", scaling ? "scale" : "refresh"));
            continue;
        }
        if (mode(current) && scaling && scaling.owner === "compositor") {
            const dpi = nativeDpi(output, Array.isArray(metrics) ? metrics : []);
            observed.dpi = dpi;
            const target = Scale.outputScale(scaling, output.name, dpi);
            if (target.scale === 0 || !outputScale(output.scale))
                result.diagnostics.push(diagnostic(output.name, target.scale === 0 ? target.reason : "invalid-current-scale", "scale"));
            // Automatic DPI estimates can shift slightly when Qt rounds new
            // logical dimensions. Keep a one-step deadband across UI reloads;
            // explicit output overrides still match the exact requested step.
            else if (!sameScale(output.scale, target.scale)
                    && (target.reason !== "physical"
                        || Math.abs(Math.round(output.scale * 120) - Math.round(target.scale * 120)) > 1))
                result.changes.push({kind: "scale", output: output.name, width: current.width, height: current.height,
                    resolution: resolution(current), from: output.scale, to: target.scale, dpi: dpi, source: target.reason});
        }
        if (maximumRefresh === false) continue;
        if (!mode(current) || !Array.isArray(output.modes) || output.modes.length > maxModes) {
            result.diagnostics.push(diagnostic(output.name, "invalid-modes"));
            continue;
        }
        let best = current.refresh;
        let invalid = false;
        for (let j = 0; j < output.modes.length; j++) {
            const candidate = output.modes[j];
            if (!mode(candidate)) { invalid = true; continue; }
            if (candidate.width === current.width && candidate.height === current.height)
                best = Math.max(best, candidate.refresh);
        }
        if (invalid) {
            result.diagnostics.push(diagnostic(output.name, "invalid-advertised-mode"));
            continue;
        }
        if (best > current.refresh)
            result.changes.push({kind: "refresh", output: output.name, width: current.width, height: current.height,
                resolution: resolution(current), from: current.refresh, to: best});
    }
    return result;
}

function acknowledged(text) {
    if (typeof text !== "string" || text.length > 16384) return false;
    try {
        const replies = JSON.parse(text);
        return Array.isArray(replies) && replies.length === 1 && replies[0] !== null
            && replies[0].success === true;
    } catch (error) { return false; }
}

function readback(snapshot, change) {
    for (let i = 0; i < snapshot.outputs.length; i++) {
        const output = snapshot.outputs[i];
        if (output.name !== change.output) continue;
        if (change.kind === "scale")
            return output.active && output.mode && output.mode.width === change.width
                && output.mode.height === change.height && sameScale(output.scale, change.to)
                ? "confirmed" : "scale-not-observed";
        return output.active && output.mode && output.mode.width === change.width
            && output.mode.height === change.height && output.mode.refresh === change.to
            ? "confirmed" : "mode-not-observed";
    }
    return "disconnected";
}

function prune(attempts, outputs) {
    const retained = Object.create(null);
    for (let i = 0; i < outputs.length; i++) {
        const output = outputs[i];
        const name = output.name;
        if (!Object.prototype.hasOwnProperty.call(attempts, name)) continue;
        // Suppress failed/unconfirmed attempts, not upgrades already observed.
        // The same connected screen may fall back to a lower rate on resume.
        const observed = output.active && mode(output.mode)
            ? signature({kind: "refresh", resolution: resolution(output.mode), to: output.mode.refresh}) : "";
        const scaled = output.active && mode(output.mode) && outputScale(output.scale)
            ? signature({kind: "scale", resolution: resolution(output.mode), to: output.scale}) : "";
        const pending = attempts[name].filter(entry => entry !== observed && entry !== scaled);
        if (pending.length > 0) retained[name] = pending;
    }
    return retained;
}

function attempted(attempts, change) {
    const entries = attempts[change.output] || [];
    return entries.length >= maxAttempts || entries.indexOf(signature(change)) >= 0;
}
