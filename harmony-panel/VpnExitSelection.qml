import QtQuick

// Selection follows readback. None can also cancel a pending route.
QtObject {
    property var snapshot: null
    property bool available: false
    property bool blocked: false
    property bool shownRouting: routing
    readonly property bool routing: available && !!snapshot && !!snapshot.exitNode
    readonly property var selected: routing ? snapshot.exits.find(row => [row.id, row.address].includes(snapshot.exitNode)) || null : null
    readonly property bool writable: available && !!snapshot && snapshot.canToggle && snapshot.tailscale === "connected" && !blocked
    signal requested(string address, string identity)
    // Selector-with-None: choosing a node routes through it; None stops routing.
    function use(address, identity, pending) {
        if (!writable)
            return;
        const row = snapshot.exits.find(row => row.id === identity && row.address === address && row.online);
        if (!row)
            return;
        // Re-selecting the confirmed node can supersede a different queued route.
        if (pending ? pending.value === address && pending.identity === identity
                    && pending.profile === snapshot.profile && pending.tailnet === snapshot.tailnet : selected === row)
            return;
        requested(row.address, row.id);
    }
    function stop() {
        if (writable && shownRouting)
            requested("", "");
    }
}
