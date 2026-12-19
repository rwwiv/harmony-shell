function parseUsage(text) {
    const value = JSON.parse(text);
    if (value?.version !== 1 || !Array.isArray(value.counts) || value.counts.length > 128)
        throw new Error("Invalid application usage data");
    const counts = new Map();
    let total = 0;
    for (const pair of value.counts) {
        if (!Array.isArray(pair) || pair.length !== 2 || typeof pair[0] !== "string" || !pair[0] || counts.has(pair[0]) || !Number.isInteger(pair[1]) || pair[1] < 1)
            throw new Error("Invalid application usage count");
        total += pair[1];
        counts.set(pair[0], pair[1]);
    }
    if (total > 128)
        throw new Error("Application usage exceeds limit");
    return counts;
}

// Bound storage and let old favorites fade without retaining a launch log.
function recordLaunch(counts, id) {
    const next = new Map(counts);
    let total = 0;
    next.forEach(count => total += count);
    if (total >= 128) {
        next.forEach((count, key) => {
            if (count < 2)
                next.delete(key);
            else
                next.set(key, Math.floor(count / 2));
        });
    }
    next.set(id, (next.get(id) || 0) + 1);
    return next;
}

function exclusions(text) {
    return text.split(/\r?\n/).map(line => line.trim()).filter(line => line && !line.startsWith("#"));
}

// Keep IDs separate from display labels. Names are localized and not unique.
function rows(entries, resolveIcon, excluded = []) {
    const excludedIds = new Set(excluded.map(id => id.replace(/\.desktop$/, "")));
    const visible = entries.filter(entry => entry.id && !entry.noDisplay && !excludedIds.has(entry.id.replace(/\.desktop$/, "")));
    const counts = new Map();
    for (const entry of visible)
        counts.set(entry.name, (counts.get(entry.name) || 0) + 1);
    return visible.map(entry => ({
        text: counts.get(entry.name) > 1 ? entry.name + "  (" + entry.id + ")" : entry.name,
        desktopId: entry.id,
        searchFields: [entry.name, entry.genericName || "", ...(entry.keywords || []), entry.id],
        iconSource: resolveIcon(entry.icon || "application-x-executable")
    })).sort((a, b) => a.text.localeCompare(b.text) || a.desktopId.localeCompare(b.desktopId));
}
