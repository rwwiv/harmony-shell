import QtQuick

QtObject {
    id: root
    property var owner: null
    property var current: null
    property string activeKind: ""
    property var hosts: []
    readonly property var bars: hosts.map(host => host.bar)
    readonly property bool visible: owner !== null && owner.popup.opened

    function registerHost(host) {
        if (host && hosts.indexOf(host) < 0)
            hosts = hosts.concat([host]);
    }

    function unregisterHost(host) {
        dismiss(host);
        host.popup.cancelMapping();
        hosts = hosts.filter(candidate => candidate !== host);
    }

    function toggle(host, control, kind, closeOnly = false) {
        if (!host || !control)
            return;
        // A focus dismissal between press and release must not turn Close into Open.
        if (closeOnly) {
            if (owner === host && current === control)
                dismiss(host);
            return;
        }
        if (owner === host && visible && current === control) {
            dismiss(host);
            return;
        }
        if (owner !== host) {
            const previous = owner;
            dismiss();
            if (previous)
                previous.popup.cancelMapping();
            // A previously dismissed host may still be fading with no owner.
            for (const candidate of hosts) {
                if (candidate !== host && candidate !== previous)
                    candidate.popup.cancelMapping();
            }
        }
        // Rebind the existing surface rather than closing it between modules.
        const previous = host.popup.switchOrigin();
        host.popup.openingProbe.begin(kind, host.selectedControl === control, host.popup.retained);
        owner = host;
        current = control;
        activeKind = kind;
        host.selectedControl = control;
        host.popup.openingProbe.mark("selectedControlBound");
        host.popup.open(previous);
    }

    function dismiss(host) {
        // Native cleared signals from a retired screen must not dismiss its successor.
        if (host && owner !== host)
            return;
        const previous = owner;
        owner = null;
        current = null;
        activeKind = "";
        if (previous)
            previous.popup.close();
    }
}
