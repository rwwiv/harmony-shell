// Keep IDs separate from display labels. Names are localized and not unique.
function rows(entries, resolveIcon) {
    const visible = entries.filter(entry => entry.id && !entry.noDisplay);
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
