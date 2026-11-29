.pragma library

function fraction(value) {
    return Number.isFinite(value) ? Math.max(0, Math.min(1, value)) : null;
}

function positive(value) {
    return Number.isFinite(value) && value > 0 ? value : null;
}

function duration(seconds) {
    if (!positive(seconds))
        return "";
    const minutes = Math.floor(seconds / 60);
    if (minutes < 1)
        return "<1m";
    const hours = Math.floor(minutes / 60);
    return hours ? hours + "h" + (minutes % 60 ? " " + minutes % 60 + "m" : "") : minutes + "m";
}

function glyph(available, percentage, charging, holding) {
    if (!available)
        return "?";
    if (holding && !charging)
        return "󱐥";
    const icons = charging ? ["󰢟", "󱊤", "󱊥", "󱊦"] : ["󰂎", "󱊡", "󱊢", "󱊣"];
    const level = Number.isFinite(percentage) ? Math.max(0, Math.min(100, percentage)) : 0;
    return icons[Math.min(3, Math.floor(level / 25))];
}

// Full-charge capacity as a fraction of design capacity, from the first laptop
// battery reporting it. UPower reports healthPercentage on a 0..100 scale.
function health(devices) {
    for (const device of devices || []) {
        if (!device || !device.ready || !device.isLaptopBattery || !device.healthSupported)
            continue;
        const value = device.healthPercentage;
        if (Number.isFinite(value) && value > 0)
            return Math.min(1, value / 100);
    }
    return null;
}

function view(snapshot) {
    const source = snapshot || {};
    const ready = source.ready === true;
    const present = ready && source.present === true;
    const level = present ? fraction(source.percentage) : null;
    const labels = {
        Unknown: "Unknown", Charging: "Charging", Discharging: "Discharging",
        Empty: "Empty", FullyCharged: "Fully charged",
        PendingCharge: "Pending charge", PendingDischarge: "Pending discharge"
    };
    const state = present && Object.prototype.hasOwnProperty.call(labels, source.state) ? source.state : "Unknown";
    const charging = state === "Charging";
    const discharging = state === "Discharging";
    const percentage = level === null ? null : level * 100;
    const percentageText = percentage === null ? "?" : Math.round(percentage) + "%";
    // Native full alone is ambiguous: require a separate, fresh kernel snapshot.
    const holding = present && percentage !== null && source.onBattery === false
        && (state === "PendingCharge" || state === "FullyCharged")
        && source.holdSnapshot && source.holdSnapshot.known === true && source.holdSnapshot.holding === true;
    const critical = discharging && percentage !== null && percentage <= 15;
    const warning = discharging && percentage !== null && percentage <= 25;
    const lines = [];
    if (!ready)
        lines.push("Battery unavailable");
    else if (!present)
        lines.push("No battery");
    else {
        lines.push(percentageText + " · " + (holding ? "Plugged (Hold)" : labels[state]));
        if ((charging || discharging) && Number.isFinite(source.rateWatts))
            lines.push(Math.abs(source.rateWatts).toFixed(1) + " W · " + (charging ? "Charging" : "Discharging"));
        const eta = duration(charging ? source.secondsToFull : discharging ? source.secondsToEmpty : null);
        if (eta)
            lines.push(eta + (charging ? " until full" : " remaining"));
        if (positive(source.capacityWh))
            lines.push(source.capacityWh.toFixed(1) + " Wh capacity");
    }
    return {
        visible: !ready || present,
        available: present && percentage !== null,
        percentage: percentage,
        percentageText: percentageText,
        state: state,
        charging: charging,
        plugged: present && source.onBattery === false,
        holding: !!holding,
        health: present ? fraction(source.health) : null,
        critical: critical,
        warning: warning,
        color: critical ? "#DE6E7C" : warning ? "#D68C67" : "#e0e0e0",
        // Zenbones dark green; semantic color is confined to the charge fill.
        fillColor: charging ? "#819B69" : critical ? "#DE6E7C" : warning ? "#D68C67" : "#e0e0e0",
        lines: lines,
        summary: lines.join("\n")
    };
}
