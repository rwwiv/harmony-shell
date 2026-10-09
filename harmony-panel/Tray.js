.pragma library

function visibleItems(items) {
    return (items || []).filter(item => !!item);
}

function title(item) {
    return item ? item.title || item.tooltipTitle || item.id || "Unnamed application" : "Application unavailable";
}

function status(item) {
    // Quickshell 0.3.1 Status enum: Passive, Active, NeedsAttention.
    const value = item ? item.status : undefined;
    return value === 0 ? "Passive" : value === 1 ? "Active" : value === 2 ? "Needs attention" : "Status unavailable";
}

function label(text) {
    // D-Bus menu labels carry Qt-style mnemonic ampersands.
    return String(text || "").replace(/&&/g, "\u0000").replace(/&/g, "").replace(/\u0000/g, "&");
}

function nextEnabled(entries, index, direction) {
    for (let n = 0; n < entries.length; ++n) {
        index = (index + direction + entries.length) % entries.length;
        if (entries[index] && entries[index].enabled && !entries[index].isSeparator) return index;
    }
    return -1;
}
