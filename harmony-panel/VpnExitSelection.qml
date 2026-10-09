import QtQuick

// Account-owned session memory, learned only from available observed routing.
QtObject {
    id: root
    property var snapshot: null
    property bool available: false
    property bool busy: false
    property var remembered: ({})
    readonly property string owner: snapshot && snapshot.profile ? JSON.stringify([snapshot.profile, snapshot.tailnet]) : ""
    readonly property var selected: owner ? remembered[owner] || null : null
    readonly property var target: available && snapshot && selected ? snapshot.exits.find(row => row.id === selected.id && row.address === selected.address) || null : null
    readonly property var routing: available && snapshot ? !!snapshot.exitNode : null
    readonly property bool writable: available && !!snapshot && snapshot.canToggle && snapshot.tailscale === "connected" && !busy
    readonly property bool canEnable: writable && !!target && target.online
    signal requested(string address, string identity)
    onSnapshotChanged: observe()
    onAvailableChanged: observe()
    Component.onCompleted: observe()
    function observe() {
        // Change handlers can precede reevaluation of derived bindings.
        // Read source properties directly when accepting an observation.
        if (!available || !snapshot || !snapshot.profile || !snapshot.exitNode)
            return;
        const row = snapshot.exits.find(row => [row.id, row.address].includes(snapshot.exitNode));
        if (row)
            remember(row);
    }
    function remember(row) {
        const next = Object.assign({}, remembered);
        next[JSON.stringify([snapshot.profile, snapshot.tailnet])] = {
            id: row.id,
            address: row.address,
            label: row.label
        };
        remembered = next;
    }
    function choose(address, identity) {
        if (!writable)
            return;
        const row = snapshot.exits.find(row => row.id === identity && row.address === address && row.online);
        if (!row)
            return;
        if (routing)
            requested(row.address, row.id);
        else
            remember(row);
    }
    function toggle() {
        if (!writable)
            return;
        if (routing)
            requested("", "");
        else if (canEnable)
            requested(target.address, target.id);
    }
}
