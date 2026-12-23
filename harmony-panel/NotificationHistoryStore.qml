import QtQuick

// Service-side only. The panel receives paint data and opaque row versions,
// never a Notification, an Action, a sender hint map or a command to run.
QtObject {
    id: root
    required property var controller
    required property string epoch
    property int revision: 0
    property int nextToken: 0
    property var records: new Map()

    property Connections changes: Connections {
        target: root.controller
        function onEntriesChanged() {
            root.revision++;
            root.prune();
        }
    }

    function prune() {
        for (const [token, record] of records) {
            if (!controller.clearPending(record.target))
                records.delete(token);
        }
    }

    function snapshot(paintOnly = false) {
        if (!controller.ready || (!paintOnly && !controller.listOpen))
            return "";
        const previous = new Map();
        if (!paintOnly) {
            for (const record of records.values())
                previous.set(record.target.entry, record);
        }
        const rows = [];
        const next = new Map();
        for (const entry of controller.entries) {
            if (entry.transient)
                continue;
            // Negative paint IDs never resolve to native targets, even if a
            // background read races an opening or a committed dismissal.
            let token = -1 - rows.length;
            if (!paintOnly) {
                const target = controller.captureClear(entry);
                let record = previous.get(entry);
                if (!record || record.actions !== entry.actions || record.target.history !== target.history
                        || record.target.members.length !== target.members.length
                        || !target.members.every((member, i) => member.generation === record.target.members[i].generation))
                    record = {token: ++nextToken, target: target, actions: entry.actions};
                next.set(record.token, record);
                token = record.token;
            }
            const live = entry.members.length > 0;
            rows.push({
                token: token, key: entry.key, received: entry.received,
                appName: entry.appName, desktopEntry: entry.desktopEntry,
                appIcon: entry.appIcon, summary: entry.summary, body: entry.body,
                safeBody: entry.safeBody, plainBody: entry.plainBody,
                image: entry.image?.startsWith("file:") ? entry.image : "",
                missed: entry.missed, count: entry.count, urgency: entry.urgency,
                expireTimeout: entry.expireTimeout, wasDrawn: entry.wasDrawn,
                members: live ? [true] : [], actions: live ? entry.actions : [],
                hints: live && Number.isFinite(entry.hints?.value) ? {value: entry.hints.value} : {}
            });
        }
        if (!paintOnly)
            records = next;
        return JSON.stringify({epoch: epoch, revision: revision, entries: rows});
    }

    function dismiss(expectedEpoch, text) {
        if (!controller.ready || expectedEpoch !== epoch || text.length > 65536)
            return false;
        const ids = text.split(",");
        if (!ids.every(id => /^\d+$/.test(id) && Number.isSafeInteger(Number(id))))
            return false;
        // A new arrival can replace just one member of a batch. Never resolve
        // a stale row by key or clear unrelated arrivals at submit time.
        const targets = Array.from(new Set(ids.map(Number)), id => records.get(id)?.target).filter(target => target && controller.clearPending(target));
        for (const target of targets)
            controller.dismissCaptured(target);
        return targets.length > 0;
    }

    function invoke(expectedEpoch, token, index) {
        const record = records.get(token);
        if (expectedEpoch !== epoch || !controller.ready || !record || !Number.isInteger(index))
            return false;
        const entry = record.target.entry;
        const action = record.actions[index];
        if (!action || !controller.clearPending(record.target))
            return false;
        return controller.invokeEntry(entry, action.identifier, record.actions);
    }
}
