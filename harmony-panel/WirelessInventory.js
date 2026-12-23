.pragma library

function bluetooth(entries, retained, pairing) {
    const connected = [], saved = [], nearby = [];
    const devices = new Map(entries.map(item => [item.path, item]));
    if (retained && !devices.has(retained.path))
        devices.set(retained.path, Object.assign({}, retained, {available: false}));
    for (const item of devices.values()) {
        // A Pair can report Paired before its agent and connection settle.
        if (item.path === pairing || (!item.saved && !item.connected))
            nearby.push(Object.assign({}, item, {nearby: true}));
        else if (item.connected)
            connected.push(item);
        else
            saved.push(item);
    }
    nearby.sort((a, b) => Number(a.named === false) - Number(b.named === false) || a.name.toLocaleLowerCase().localeCompare(b.name.toLocaleLowerCase()) || (a.address || "").localeCompare(b.address || ""));
    if (saved.length)
        saved[0] = Object.assign({}, saved[0], {firstSaved: true});
    return connected.concat(saved, nearby);
}

function frozenEntry(old, desired, target) {
    const fresh = desired.find(item => item.path === old.path);
    return fresh ? Object.assign({}, fresh, {
        name: old.name,
        named: old.named,
        firstSaved: old.firstSaved,
        nearby: old.nearby
    }) : Object.assign({}, old, {
        available: false,
        departed: old.path !== target
    });
}
