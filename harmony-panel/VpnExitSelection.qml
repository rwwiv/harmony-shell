import QtQuick

// Account-owned session memory, learned from routing or explicit inactive choices.
QtObject {
    id: root
    property var snapshot: null
    property bool available: false
    property bool busy: false
    property bool blocked: false
    property var shownRouting: routing
    property bool routePending: false
    property string heldOwner: ""
    property var remembered: ({})
    readonly property string owner: snapshot && snapshot.profile ? JSON.stringify([snapshot.profile, snapshot.tailnet]) : ""
    readonly property var activeSelection: available && snapshot && snapshot.exitNode ? snapshot.exits.find(row => [row.id, row.address].includes(snapshot.exitNode)) || null : null
    readonly property var selected: activeSelection || (owner ? remembered[owner] || null : null)
    readonly property var target: available && snapshot && selected ? snapshot.exits.find(row => row.id === selected.id && row.address === selected.address) || null : null
    readonly property var restoreTarget: available && snapshot && remembered[owner] ? snapshot.exits.find(row => row.id === remembered[owner].id && row.address === remembered[owner].address) || null : null
    readonly property var routing: available && snapshot ? !!snapshot.exitNode : null
    readonly property bool writable: available && !!snapshot && snapshot.canToggle && snapshot.tailscale === "connected" && !blocked
    readonly property bool canEnable: writable && !!restoreTarget && restoreTarget.online
    signal requested(string address, string identity)
    onSnapshotChanged: observe()
    onAvailableChanged: observe()
    onRoutePendingChanged: if (!routePending)
        heldOwner = ""
    Component.onCompleted: observe()
    function observe() {
        // Change handlers can precede reevaluation of derived bindings.
        // Read source properties directly when accepting an observation.
        const currentOwner = snapshot && snapshot.profile ? JSON.stringify([snapshot.profile, snapshot.tailnet]) : "";
        if (heldOwner && heldOwner !== currentOwner)
            heldOwner = "";
        if (!available || !snapshot || !snapshot.profile || !snapshot.exitNode || heldOwner === currentOwner)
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
        if (routing || shownRouting)
            requested(row.address, row.id);
        else {
            remember(row);
            // Older enable/disable readback must not erase a newer inactive choice.
            if (routePending)
                heldOwner = JSON.stringify([snapshot.profile, snapshot.tailnet]);
        }
    }
    function toggle() {
        if (!writable)
            return;
        if (shownRouting)
            requested("", "");
        else if (canEnable)
            requested(restoreTarget.address, restoreTarget.id);
    }
    // Selector-with-None: choosing a node routes through it; None stops routing.
    function use(address, identity) {
        if (!writable)
            return;
        const row = snapshot.exits.find(row => row.id === identity && row.address === address && row.online);
        if (!row)
            return;
        remember(row);
        requested(row.address, row.id);
    }
    function stop() {
        if (writable && shownRouting)
            requested("", "");
    }
}
