.pragma library

// Kernel observations own addresses/routes; NetworkManager owns association.
function merge(kernel, wireless) {
    const source = kernel || {};
    const unavailable = {available: false, connected: false, kind: "none", interfaces: [], primaryInterface: ""};
    const adapters = wireless && wireless.ready && Array.isArray(wireless.snapshot?.adapters) ? wireless.snapshot.adapters : [];
    const entries = wireless && wireless.ready && Array.isArray(wireless.snapshot?.entries) ? wireless.snapshot.entries : [];
    if (source.available !== true || !Array.isArray(source.interfaces))
        return unavailable;
    const interfaces = source.interfaces.filter(item => item && typeof item.interface === "string").map(item => {
        if (item.kind !== "wifi")
            return item;
        const adapter = adapters.find(candidate => candidate.name === item.interface);
        const entry = adapter ? entries.find(candidate => candidate.path === adapter.network) : null;
        const connected = !!(item.connected && adapter && adapter.connected && adapter.powered && entry && entry.connected);
        // The monitor and Quickshell can observe a network change on different ticks.
        const sameNetwork = connected && !!item.name && item.name === entry.name;
        return Object.assign({}, item, {
            connected: connected,
            name: connected ? entry.name : "",
            signal: connected ? entry.signal : null,
            address: connected ? item.address : "",
            addresses: connected ? item.addresses : [],
            primaryFamilies: connected ? item.primaryFamilies : [],
            blocked: adapter ? adapter.blocked : item.blocked,
            frequencyMHz: sameNetwork ? item.frequencyMHz : null,
            linkSpeedMbps: sameNetwork ? item.linkSpeedMbps : null,
            message: connected ? "Connected locally" : wireless && wireless.ready ? "Disconnected" : "NetworkManager status unavailable"
        });
    });
    const connected = interfaces.filter(item => item.connected);
    const primary = [4, 6].map(family => connected.filter(item => (item.primaryFamilies || []).includes(family))
        .sort((a, b) => a.interface.localeCompare(b.interface))[0]).find(item => !!item);
    const selected = primary || interfaces.find(item => item.connected) || interfaces[0];
    if (!selected)
        return unavailable;
    const sameSummary = selected.interface === source.interface && selected.connected;
    return Object.assign({}, source, selected, {
        interfaces: interfaces,
        primaryInterface: primary ? primary.interface : "",
        message: sameSummary && selected.kind !== "wifi" ? source.message : selected.message,
        downBytesPerSecond: sameSummary ? source.downBytesPerSecond : null,
        upBytesPerSecond: sameSummary ? source.upBytesPerSecond : null
    });
}
