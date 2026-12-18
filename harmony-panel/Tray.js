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

function tooltip(item) {
    return item ? item.tooltipTitle || item.title || item.id || "Unnamed application" : "Application unavailable";
}

function description(item) {
    return item ? item.tooltipDescription || "" : "";
}

function accessibleDescription(item, failure) {
    const menu = item && item.onlyMenu ? "Opens its menu" : "Press Menu or Shift+F10 for its menu";
    return status(item) + ". " + menu + (failure ? ". " + failure : "");
}

function menuAvailable(item) {
    return !!(item && item.hasMenu && item.menu);
}

function failure(item, operation, error) {
    console.warn("Tray " + operation + " failed", item?.id || "", String(error));
    return operation === "menu" ? "No application menu available" : "Activation failed";
}

function slots(previous, items, frozen) {
    const current = visibleItems(items);
    if (!current.length) return [];
    // Only compare old handles with the current inventory; never read them.
    const retained = (previous || []).map(item => current.indexOf(item) >= 0 ? item : null);
    if (frozen) return retained;
    const result = retained.filter(item => !!item);
    for (const item of current) {
        if (result.indexOf(item) < 0) result.push(item);
    }
    return result;
}

function syncRows(rows, next) {
    for (let i = rows.count - 1; i >= 0; --i) {
        if (!next.includes(rows.get(i).trayItem)) rows.remove(i);
    }
    for (let i = 0; i < next.length; ++i) {
        let j = i;
        while (j < rows.count && rows.get(j).trayItem !== next[i]) ++j;
        if (j === rows.count) rows.insert(i, { trayItem: next[i] });
        else if (j !== i) rows.move(j, i, 1);
    }
    if (rows.count > next.length) rows.remove(next.length, rows.count - next.length);
}

function attentionCount(items) {
    return visibleItems(items).filter(item => item.status === 2).length;
}

function moduleDescription(items) {
    const count = visibleItems(items).length;
    const attention = attentionCount(items);
    return count + (count === 1 ? " app" : " apps")
        + (attention ? " · " + attention + (attention === 1 ? " needs attention" : " need attention") : "");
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
