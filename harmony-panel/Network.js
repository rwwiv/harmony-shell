.pragma library

function signalBand(signal, old) {
    if (signal === null || signal === undefined) return 0;
    if (signal >= 67 || old === 3 && signal >= 62) return 3;
    if (signal >= 34 || old >= 2 && signal >= 29) return 2;
    return 1;
}

function nearbyInventory(fresh, previousBands) {
    const entries = {};
    const bands = Object.assign({}, previousBands);
    for (const entry of fresh) {
        entries[entry.path] = entry;
        bands[entry.path] = signalBand(entry.signal, previousBands[entry.path]);
    }
    const rank = entry => entry.saved ? 1 : entry.security === "8021x" ? 3 : 2;
    const paths = fresh.map(entry => entry.path).sort((a, b) =>
        rank(entries[a]) - rank(entries[b]) || bands[b] - bands[a]
        || entries[a].name.localeCompare(entries[b].name, undefined, {sensitivity: "base"})
        || a.localeCompare(b));
    return {entries, bands, paths};
}

function listedPaths(inventory, previous, frozen, held, outcome) {
    const {paths, entries} = inventory;
    if (frozen) {
        // Only the user's own result may move its subject during a freeze.
        const kept = previous.filter(path => !(outcome && outcome.connected && outcome.path === path));
        if (outcome && !outcome.connected && entries[outcome.path] && !kept.includes(outcome.path))
            kept.splice(Math.min(kept.length, paths.indexOf(outcome.path)), 0, outcome.path);
        return kept;
    }
    const old = held && entries[held] ? previous.indexOf(held) : -1;
    if (old < 0) return paths;
    const next = paths.filter(path => path !== held);
    next.splice(Math.min(old, next.length), 0, held);
    return next;
}

function nameCollisions(names, width, elide) {
    const result = {};
    if (width <= 0 || names.length < 2) return result;
    const groups = new Map();
    for (const item of names) {
        const prefix = elide(item.name, width);
        let group = groups.get(prefix);
        if (!group) {
            group = [];
            groups.set(prefix, group);
        }
        group.push(item);
    }
    for (const group of groups.values()) {
        if (group.length < 2) continue;
        const counts = new Map();
        for (const item of group)
            counts.set(item.security, (counts.get(item.security) || 0) + 1);
        for (const item of group)
            result[item.path] = {sameSecurity: counts.get(item.security) > 1};
    }
    return result;
}

function rate(value) {
    if (!Number.isFinite(value) || value < 0) return "—";
    const units = ["B/s", "KiB/s", "MiB/s", "GiB/s"];
    let index = 0;
    while (value >= 1024 && index < units.length - 1) { value /= 1024; index++; }
    return value.toFixed(index === 0 ? 0 : 1) + " " + units[index];
}

function wifiBand(mhz) {
    if (!Number.isFinite(mhz) || mhz <= 0)
        return null;
    // Channel numbers overlap between bands. 2484 and 5935 are off-grid.
    let band, channel;
    if (mhz === 2484) {
        band = 2.4;
        channel = 14;
    } else if (mhz >= 2412 && mhz <= 2472 && (mhz - 2412) % 5 === 0) {
        band = 2.4;
        channel = (mhz - 2407) / 5;
    } else if (mhz >= 5035 && mhz <= 5895 && mhz % 5 === 0) {
        band = 5;
        channel = (mhz - 5000) / 5;
    } else if (mhz === 5935) {
        band = 6;
        channel = 2;
    } else if (mhz >= 5955 && mhz <= 7115 && (mhz - 5955) % 20 === 0) {
        band = 6;
        channel = (mhz - 5950) / 5;
    } else {
        return null;
    }
    return {band, channel};
}

function radioRows(mhz) {
    if (!positive(mhz))
        return [];
    const radio = wifiBand(mhz);
    if (!radio)
        return [{label: qsTr("Frequency"), value: mhz + " MHz"}];
    return [
        {label: qsTr("Band"), value: radio.band + " GHz"},
        {label: qsTr("Channel"), value: String(radio.channel)}
    ];
}

function view(snapshot) {
    const source = snapshot || {};
    const records = source.available === true && source.connected === true && Array.isArray(source.interfaces)
        ? source.interfaces.filter(item => item && item.available === true && item.connected === true
            && typeof item.interface === "string" && item.interface && ["wifi", "ethernet", "other"].includes(item.kind)) : [];
    const primary = records.find(item => item.interface === source.primaryInterface
        && Array.isArray(item.primaryFamilies) && item.primaryFamilies.some(family => family === 4 || family === 6));
    const primaryInterface = primary ? primary.interface : "";
    // Throughput and collection warnings live on the legacy summary, not on
    // each interface. Carry them over only when they describe this primary.
    const summary = primary && source.interface === primaryInterface ? {
        downBytesPerSecond: source.downBytesPerSecond,
        upBytesPerSecond: source.upBytesPerSecond,
        message: source.message, warning: source.warning
    } : {};
    const data = primary ? Object.assign({}, primary, summary) : source;
    const message = singleLine(data.message);
    const available = data.available === true;
    const connected = available && data.connected === true;
    const kind = ["wifi", "ethernet", "other"].includes(data.kind) ? data.kind : "none";
    const strength = connected && kind === "wifi" && Number.isFinite(data.signal) ? Math.max(0, Math.min(100, data.signal)) : null;
    const title = kind === "wifi" ? "Wi-Fi" : kind === "ethernet" ? "Ethernet" : "Network";
    const name = connected ? singleLine(data.address) || "IP unavailable" : "";
    const wifiName = connected && kind === "wifi" ? singleLine(data.name) : "";
    const status = !available ? "Network status unavailable" : connected ? wifiName || "Connected locally" : "Disconnected";
    const lines = [];
    if (available) {
        if (singleLine(data.interface)) lines.push("Interface: " + singleLine(data.interface));
        if (connected && kind === "wifi") {
            for (const row of radioRows(data.frequencyMHz))
                lines.push(row.label + ": " + row.value);
        }
        if (connected && (Number.isFinite(data.downBytesPerSecond) || Number.isFinite(data.upBytesPerSecond)))
            lines.push("Down: " + rate(data.downBytesPerSecond) + " · Up: " + rate(data.upBytesPerSecond));
        if (message.includes("unavailable")) lines.push(message);
    }
    return {available: available, connected: connected, kind: kind, signal: strength,
        connections: records.map(item => connection(item, primaryInterface)), primaryInterface: primaryInterface,
        title: title, name: name, status: status,
        signalText: strength === null ? "" : Math.round(strength) + "% signal",
        lines: lines, details: detailRows(data, available, connected, title, strength),
        detailWarning: singleLine(data.warning) || (message.includes("unavailable") ? message : ""),
        summary: name ? name + (wifiName ? " · " + wifiName : "") : status};
}

function positive(value) {
    return Number.isFinite(value) && value > 0 ? value : null;
}

function connection(item, primaryInterface) {
    const addresses = Array.isArray(item.addresses) ? item.addresses : [];
    return {interface: item.interface, kind: item.kind,
        ssid: item.kind === "wifi" && typeof item.name === "string" ? item.name : "",
        ipv4: addresses.filter(address => address && address.family === "inet" && singleLine(address.address))
            .map(address => singleLine(address.address) + (Number.isInteger(address.prefixlen)
                && address.prefixlen >= 0 && address.prefixlen <= 32 ? "/" + address.prefixlen : "")),
        linkSpeedMbps: positive(item.linkSpeedMbps),
        signal: item.kind === "wifi" && Number.isFinite(item.signal) ? Math.max(0, Math.min(100, item.signal)) : null,
        frequencyMHz: item.kind === "wifi" ? positive(item.frequencyMHz) : null,
        primaryFamilies: [4, 6].filter(family => Array.isArray(item.primaryFamilies) && item.primaryFamilies.includes(family)),
        primary: item.interface === primaryInterface};
}

function detailRows(data, available, connected, title, strength) {
    if (!available) return [];
    const rows = [{label: "Type", value: title}];
    if (singleLine(data.interface)) rows.push({label: "Interface", value: singleLine(data.interface), monospace: true});
    if (!connected) return rows;
    const addresses = Array.isArray(data.addresses) ? data.addresses : [];
    for (const item of addresses) {
        if (!item || !["inet", "inet6"].includes(item.family) || !singleLine(item.address)) continue;
        const maxPrefix = item.family === "inet" ? 32 : 128;
        const prefix = Number.isInteger(item.prefixlen) && item.prefixlen >= 0 && item.prefixlen <= maxPrefix ? "/" + item.prefixlen : "";
        rows.push({label: item.family === "inet" ? "IPv4" : "IPv6", value: singleLine(item.address) + prefix, monospace: true});
    }
    if (data.kind === "wifi") {
        // Match connection identity before display whitespace normalization.
        rows.push({label: "SSID", value: singleLine(data.name) || "—", rawValue: typeof data.name === "string" ? data.name : ""});
        rows.push({label: "Signal", value: strength === null ? "—" : Math.round(strength) + "%"});
        rows.push(...radioRows(data.frequencyMHz));
    }
    rows.push({label: "Download", value: rate(data.downBytesPerSecond)});
    rows.push({label: "Upload", value: rate(data.upBytesPerSecond)});
    if (Number.isInteger(data.mtu) && data.mtu > 0) rows.push({label: "MTU", value: String(data.mtu)});
    if (typeof data.mac === "string" && /^(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$/.test(data.mac)
            && data.mac !== "00:00:00:00:00:00" && !(parseInt(data.mac.slice(0, 2), 16) & 1))
        rows.push({label: "MAC", value: data.mac.toLowerCase(), monospace: true});
    return rows;
}

function singleLine(value) {
    return typeof value === "string" ? value.replace(/\s+/g, " ").trim() : "";
}
