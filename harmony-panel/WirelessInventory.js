.pragma library

function displayed(entries, available, nearby, grouped, retained, partial) {
    let rows = entries.filter(item => available ? !item.saved && !item.connected : item.connected || item.saved);
    if (nearby)
        rows.sort((a, b) => Number(a.named === false) - Number(b.named === false) || a.name.toLocaleLowerCase().localeCompare(b.name.toLocaleLowerCase()) || (a.address || "").localeCompare(b.address || ""));
    if (grouped)
        rows = rows.filter(item => item.connected).concat(rows.filter(item => !item.connected));
    for (const held of retained ? [retained].concat(partial) : partial)
        if (!rows.some(item => item.path === held.path))
            rows.push(entries.find(item => item.path === held.path) || held);
    return rows;
}

function frozenEntry(old, desired, target) {
    const fresh = desired.find(item => item.path === old.path);
    return fresh ? Object.assign({}, fresh, {
        name: old.name,
        named: old.named
    }) : Object.assign({}, old, {
        available: false,
        departed: old.path !== target
    });
}

function pinRows(displayed, previousPaths, target, partial) {
    const desired = displayed.slice();
    const paths = partial.map(item => item.path);
    if (target)
        paths.unshift(target);
    for (const path of paths) {
        const oldIndex = previousPaths.indexOf(path);
        const index = desired.findIndex(item => item.path === path);
        if (oldIndex >= 0 && index >= 0) {
            const [item] = desired.splice(index, 1);
            desired.splice(oldIndex, 0, item);
        }
    }
    return desired;
}
