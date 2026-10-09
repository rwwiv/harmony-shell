.pragma library

function unknown() {
    return {known: false, holding: false};
}

// uevent carries the same kernel attributes as status/online, in one file read.
function supply(text) {
    if (!text || text.length > 65536)
        throw new Error("empty or oversized uevent");
    const fields = {};
    for (const line of text.trim().split("\n")) {
        const entry = /^([A-Z0-9_]+)=(.*)$/.exec(line);
        if (!entry)
            throw new Error("malformed uevent");
        const match = /^POWER_SUPPLY_([A-Z0-9_]+)=(.*)$/.exec(line);
        if (!match)
            continue;
        // Linux emits TYPE in both the header and property list on this host.
        if (Object.prototype.hasOwnProperty.call(fields, match[1]) && fields[match[1]] !== match[2])
            throw new Error("conflicting uevent fields");
        fields[match[1]] = match[2];
    }
    if (!fields.TYPE || fields.TYPE === "Unknown")
        throw new Error("missing or unknown supply type");
    if (fields.SCOPE === "Device")
        return {kind: "ignored"};
    if (fields.SCOPE !== undefined && !["System", "Unknown"].includes(fields.SCOPE))
        throw new Error("invalid supply scope");
    if (fields.PRESENT !== undefined && !["0", "1"].includes(fields.PRESENT))
        throw new Error("invalid supply presence");
    if (fields.PRESENT === "0")
        return {kind: "ignored"};
    const states = ["Unknown", "Charging", "Discharging", "Not charging", "Full"];
    if (fields.TYPE === "Battery") {
        if (!states.includes(fields.STATUS) || fields.STATUS === "Unknown")
            throw new Error("missing or unknown battery status");
        return {kind: "battery", status: fields.STATUS};
    }
    const externalTypes = ["Mains", "UPS", "USB", "USB_DCP", "USB_CDP", "USB_ACA",
        "USB_C", "USB_PD", "USB_PD_DRP", "Apple_Brick_ID", "Wireless"];
    if (!externalTypes.includes(fields.TYPE))
        throw new Error("unrecognized external supply type");
    if (!["0", "1"].includes(fields.ONLINE))
        throw new Error("missing or invalid external online state");
    // AC normally has no status attribute. If provided, require meaningful data.
    if (fields.STATUS !== undefined && (!states.includes(fields.STATUS) || fields.STATUS === "Unknown"))
        throw new Error("unknown external supply status");
    return {kind: "external", online: fields.ONLINE === "1" && fields.STATUS !== "Discharging"};
}

function snapshot(supplies) {
    const batteries = supplies.filter(supply => supply.kind === "battery");
    const adapters = supplies.filter(supply => supply.kind === "external");
    if (!batteries.length || !adapters.length)
        throw new Error("no present system battery or external supply");
    return {
        known: true,
        holding: adapters.some(supply => supply.online) && batteries.every(supply => supply.status === "Not charging")
    };
}
