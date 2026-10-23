.pragma library

function compact(value) {
    return typeof value === "string" ? value.replace(/\s+/g, " ").trim() : "";
}

function batteryPercent(device) {
    return device.batteryAvailable === true && typeof device.battery === "number"
        && Number.isFinite(device.battery) && device.battery >= 0 && device.battery <= 1
        ? Math.round(device.battery * 100) : null;
}

function view(snapshot) {
    // QML QVariantList values are iterable but do not satisfy Array.isArray.
    const adapters = snapshot && snapshot.adapters ? snapshot.adapters : [];
    const labels = {on: "On", off: "Off", enabling: "Turning on…", disabling: "Turning off…", blocked: "Blocked", unknown: "Status unavailable"};
    const devices = [];
    const adapterLines = [];
    const adapterRows = [];
    const states = [];
    for (const adapter of adapters) {
        const state = Object.prototype.hasOwnProperty.call(labels, adapter.state) ? adapter.state : "unknown";
        states.push(state);
        const name = compact(adapter.name) || compact(adapter.id) || "Adapter";
        adapterRows.push({label: name, value: labels[state]});
        adapterLines.push(name + " · " + labels[state]);
        if (state !== "on" && state !== "disabling")
            continue;
        for (const device of adapter.devices || []) {
            if (!["connected", "connecting", "disconnecting"].includes(device.state))
                continue;
            const name = compact(device.name) || compact(device.address) || "Unnamed device";
            const battery = batteryPercent(device);
            const status = device.state === "connected" ? "Connected" : device.state === "connecting" ? "Connecting…" : "Disconnecting…";
            devices.push({name: name, state: device.state, status: status + (battery === null ? "" : " · " + battery + "%"), battery: battery});
        }
    }
    const connected = devices.filter(device => device.state === "connected");
    const power = states.includes("enabling") ? "enabling" : states.includes("disabling") ? "disabling"
        : states.includes("on") ? "on" : states.includes("unknown") ? "unknown"
        : states.includes("blocked") ? "blocked" : states.length ? "off" : "unavailable";
    const status = power === "unavailable" || power === "unknown" ? "Bluetooth unavailable"
        : power === "on" ? connected.length ? connected.length + (connected.length === 1 ? " device connected" : " devices connected")
        : devices.length ? "Connection changing…" : "No devices connected"
        : "Bluetooth " + labels[power].toLowerCase();
    const names = devices.map(device => device.name + (device.battery === null ? "" : " " + device.battery + "%")
        + (device.state === "connected" ? "" : " (" + device.status.split(" · ")[0].toLowerCase() + ")"));
    return {
        available: adapters.length > 0 && power !== "unknown",
        power: power,
        connected: connected.length > 0,
        status: status,
        devices: devices,
        adapterLines: adapterLines,
        adapterRows: adapterRows,
        summary: names.length ? (power === "on" ? "Bluetooth: " : status + " · ") + names.join(", ") : status
    };
}

function controllerView(snapshot, path) {
    const adapters = snapshot ? snapshot.adapters || [] : [];
    if (!adapters.length)
        return {available: true, power: "off", connected: false, devices: []};
    const adapter = adapters.find(item => item.path === path);
    if (!adapter)
        return view(null);
    const blocked = adapter.powerState === "off-blocked" || adapter.blocked === "hard";
    const known = blocked || typeof adapter.powerState === "string" && typeof adapter.powered === "boolean";
    return view({adapters: [{
        name: adapter.name,
        state: blocked ? "blocked" : !known ? "unknown" : adapter.powered ? "on" : "off",
        devices: (snapshot.entries || []).filter(item => item.adapter === path && item.connected).map(item => ({
            name: item.name,
            address: item.address,
            state: "connected",
            batteryAvailable: item.battery !== undefined && item.battery !== null,
            battery: item.battery / 100
        }))
    }]});
}

function glyph(state) {
    // ~/.config/waybar/config.jsonc: format, format-off, format-connected.
    // Waybar hides no-controller; retain an unavailable affordance here because
    // the native API cannot prove controller absence.
    if (!state.available)
        return "?";
    if (state.power === "off" || state.power === "blocked")
        return "󰂲";
    return state.connected ? "󰂱" : "󰂯";
}
