.pragma library

function bounded(value, minimum, maximum) {
    return Math.max(minimum, Math.min(maximum, value));
}

function positive(value) {
    return Number.isFinite(value) && value > 0;
}

function outputScale(policy, output, dpi) {
    if (!policy || policy.owner !== "compositor")
        return null;
    const override = policy.outputScales.find(entry => entry.name === output);
    if (override)
        return {scale: Math.round(override.scale * 120) / 120, reason: "override"};
    if (!positive(dpi) || dpi < 50 || dpi > 500)
        return {scale: 0, reason: "density-unavailable"};
    const automatic = bounded(dpi / policy.referenceDpi, 0.75, 4);
    return {scale: Math.round(bounded(automatic * policy.factor, 0.5, 4) * 120) / 120,
        reason: "physical"};
}

function forGreeter(policy, output, density, screenDpr, windowDpr) {
    if (policy?.owner === "compositor")
        return {factor: 1, reason: "compositor", dpi: 0};
    return resolve(policy, output, density, screenDpr, windowDpr);
}

function resolve(policy, output, density, screenDpr, windowDpr) {
    if (!policy)
        return {factor: 1, reason: "native", dpi: 0};
    const override = policy.outputs.find(entry => entry.name === output);
    if (override)
        return {factor: override.factor, reason: "override", dpi: 0};
    if (policy.mode !== "physical")
        return {factor: policy.factor, reason: "native", dpi: 0};

    // Legacy content-owner behavior, retained for existing consumers. Do not
    // reuse rounded QScreen DPR for compositor policy on fractional outputs;
    // OutputRefreshPolicy instead uses actual Sway scale and coherent geometry.
    const dpi = density * 25.4 * screenDpr;
    if (!positive(density) || !positive(screenDpr) || !positive(windowDpr)
            || !Number.isFinite(dpi) || dpi < 50 || dpi > 500)
        return {factor: policy.factor, reason: "density-unavailable", dpi: 0};

    // Convert a physical-size target back to window logical coordinates.
    // Bound only the automatic correction; explicit sizing remains available.
    const automatic = bounded(dpi / (policy.referenceDpi * windowDpr), 0.75, 2);
    return {factor: bounded(automatic * policy.factor, 0.5, 3), reason: "physical", dpi: dpi};
}
