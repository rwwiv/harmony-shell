// Keep IDs separate from display labels. Names are localized and not unique.
function exclusions(text) {
    return text.split(/\r?\n/).map(line => line.trim()).filter(line => line && !line.startsWith("#"));
}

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
