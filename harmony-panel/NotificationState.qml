pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "Notifications.js" as Rules

Scope {
    id: root
    required property var dndState
    required property var memory
    property bool retainActions: false
    property bool catchUpEnabled: true
    property bool ready: false
    property bool ownerObserved: false
    property var entries: []
    readonly property var electronApps: electronRegistry.apps
    ElectronApps {
        id: electronRegistry
    }
    readonly property var listEntries: entries
    readonly property int unseen: listEntries.filter(entry => !entry.transient && entry.missed).length
    // The next stages supply drawn identities. No backend admission claims pixels.
    property var drawnIds: []
    property bool listOpen: false
    property bool historyMapped: false
    property bool frozen: false
    property bool yielded: false
    property var fullscreen: null
    property var restored: null
    property double restoredRemaining: 0
    property double restoredClock: 0
    property var observers: ({})
    property bool memoryRestored: false
    property var reloadLive: ({})
    property bool shuttingDown: false
    // Paint consumers capture the exit cause before the live entry disappears.
    signal entryEnded(var key, bool expired)
    Connections {
        target: root.dndState
        function onEnabledChanged() {
            if (root.dndState.enabled) {
                if (root.restored?.catchUp)
                    root.restored = null;
            } else {
                root.finishQuietPeriod();
            }
        }
    }

    // A missed mark lasts until history maps. The catch-up belongs only to
    // this quiet period, including entries that already expired into history.
    function finishQuietPeriod() {
        const pending = entries.filter(entry => entry.quietArrival);
        if (!pending.length)
            return;
        const count = pending.filter(entry => entry.missed && !entry.transient).length;
        for (const entry of pending) {
            entry.quietArrival = false;
            if (!catchUpEnabled || !entry.members.length || entry.popupHidden)
                continue;
            hidePopup(entry);
            // hidePopup already closes transient members on the next turn.
            if (!retainActions && !entry.transient)
                deferDismiss(entry);
        }
        publish();
        if (!catchUpEnabled || listOpen || !count)
            return;
        // Reuse the timed, read-only presentation slot. This is not a sender,
        // a history entry, or an acknowledgement of the underlying messages.
        restored = {
            key: "dnd-summary", catchUp: true, received: Date.now(),
            appName: "Harmony", appIcon: "preferences-system-notifications",
            summary: count === 1 ? qsTr("1 missed notification") : qsTr("%1 missed notifications").arg(count),
            body: "", actions: [], members: [], count: 1, urgency: 1
        };
        restoredClock = holdClock.elapsedMs();
        restoredRemaining = 5000;
    }
    onListOpenChanged: {
        historyMapped = false;
        if (listOpen)
            dismissPopups();
    }
    onRetainActionsChanged: if (!retainActions && memoryRestored) {
        // Rollback closes retained objects, never replays their old popups.
        for (const entry of entries.slice()) {
            if (entry.popupHidden)
                for (const member of entry.members.slice())
                    member.expire();
        }
    }

    function restoreMemory() {
        if (memoryRestored)
            return;
        memoryRestored = true;
        entries = JSON.parse(memory.snapshotsJson);
        reloadLive = JSON.parse(memory.liveJson);
        for (const entry of entries) {
            entry.clock = holdClock.elapsedMs();
            entry.counting = false;
        }
    }

    function snapshot(notification) {
        return {
            appName: notification.appName,
            appIcon: notification.appIcon,
            desktopEntry: notification.desktopEntry,
            summary: notification.summary,
            body: notification.body,
            safeBody: Rules.safeBody(notification.body),
            plainBody: Rules.plainBody(notification.body),
            image: notification.image,
            urgency: notification.urgency,
            expireTimeout: notification.expireTimeout,
            transient: notification.transient,
            resident: notification.resident,
            hints: notification.hints,
            actions: notification.actions.map(action => ({
                        identifier: action.identifier,
                        text: action.text
                    }))
        };
    }
    function publish() {
        if (shuttingDown)
            return;
        let history = 0;
        const evicted = [];
        entries = entries.filter(entry => {
            if ((entry.members.length && !entry.popupHidden) || history++ < 50)
                return true;
            evicted.push(entry);
            return false;
        });
        for (const entry of evicted)
            for (const member of entry.members.slice())
                // Admission may still be registering this native ID.
                Qt.callLater(() => { if (member && member.tracked) member.expire(); });
        // Reload memory contains no service objects or stale action authority.
        memory.snapshotsJson = JSON.stringify(entries.filter(entry => !entry.members.length));
        saveLive();
    }
    function saveLive() {
        const live = {};
        for (const entry of entries.filter(value => value.members.length)) {
            for (const member of entry.members)
                live[member.id] = {
                    key: entry.key,
                    received: entry.received,
                    count: entry.count,
                    missed: entry.missed,
                    quietArrival: entry.quietArrival === true,
                    wasDrawn: entry.wasDrawn,
                    popupHidden: entry.popupHidden === true,
                    remaining: entry.remaining
                };
        }
        memory.liveJson = JSON.stringify(live);
    }
    function refreshTraits(entry) {
        entry.transient = entry.members.every(member => member.transient);
        entry.urgency = Math.max(...entry.members.map(member => member.urgency));
        // Coalescing must not turn a sticky sender into a timed notification.
        if (entry.members.some(member => member.expireTimeout === 0))
            entry.expireTimeout = 0;
    }
    function arrive(notification) {
        restoreMemory();
        notification.tracked = true;
        if (observers[notification.id])
            return;
        observers[notification.id] = observer.createObject(root, {
            notification: notification
        });
        const value = snapshot(notification);
        const previous = reloadLive[notification.id];
        const tag = Rules.replacementKey(value);
        let entry = entries.find(candidate => candidate.members.length && tag && Rules.replacementKey(candidate) === tag);
        if (entry) {
            const old = entry.members.slice();
            // Synchronous old-close callbacks must always see this slot as live.
            Object.assign(entry, value, {
                members: [notification]
            });
            for (const member of old)
                member.expire();
        } else {
            entry = entries.find(candidate => candidate.members.length && Rules.coalescingKey(candidate) === Rules.coalescingKey(value));
            if (entry) {
                entry.members.push(notification);
                Object.assign(entry, value);
                entry.count = previous ? Math.max(entry.count, previous.count) : entry.count + 1;
            } else {
                entry = Object.assign(value, {
                    key: previous ? previous.key : notification.id,
                    received: previous ? previous.received : Date.now(),
                    count: previous ? previous.count : 1,
                    members: [notification],
                    wasDrawn: previous ? previous.wasDrawn : false,
                    missed: previous ? previous.missed : false,
                    lastGeneration: notification.lastGeneration,
                    keepSnapshot: false,
                    popupHidden: previous?.popupHidden === true,
                    counting: false
                });
                entries.push(entry);
                entries.sort((a, b) => b.received - a.received || Number(b.key) - Number(a.key));
            }
        }
        refreshTraits(entry);
        entry.remaining = previous ? previous.remaining : Rules.lifetime(entry.urgency, entry.expireTimeout);
        if (!previous)
            entry.popupHidden = false;
        entry.clock = holdClock.elapsedMs();
        const held = Rules.held(entry, dndState.enabled);
        entry.missed = !historyMapped && (entry.missed || Rules.missed(entry, entry.wasDrawn, held));
        entry.quietArrival = !historyMapped && held && (!previous || previous.quietArrival === true);
        publish();
        // Arrivals while the list is visible belong there, never in a deferred
        // popup queue that resurfaces when the list closes.
        if (listOpen && retainActions && !entry.transient) {
            hidePopup(entry);
            publish();
        } else if (listOpen || (!retainActions && entry.popupHidden))
            // The server finishes registering the native object after its
            // notification signal returns, so close it on the next turn.
            deferDismiss(entry);
    }
    function update(notification) {
        const entry = entries.find(candidate => candidate.members.includes(notification));
        if (!entry)
            return;
        // The last member owns both the paint snapshot and action dispatch.
        // Keep the remaining members in presentation order for owner departure.
        entry.members = entry.members.filter(member => member !== notification).concat([notification]);
        Object.assign(entry, snapshot(notification));
        refreshTraits(entry);
        entry.remaining = Rules.lifetime(entry.urgency, entry.expireTimeout);
        entry.clock = holdClock.elapsedMs();
        entry.popupHidden = false;
        entry.quietArrival = !historyMapped && Rules.held(entry, dndState.enabled);
        if (entry.quietArrival && !entry.transient)
            entry.missed = true;
        if (retainActions && listOpen && !entry.transient)
            hidePopup(entry);
        else if (retainActions && listOpen && entry.transient)
            deferDismiss(entry);
        publish();
    }
    function closed(notification, reason) {
        // Child service objects emit closed while the old engine is torn down.
        // Those are not user dismissals and must not overwrite reload memory.
        if (shuttingDown)
            return;
        const entry = entries.find(candidate => candidate.members.includes(notification));
        const watcher = observers[notification.id];
        if (entry) {
            entry.members = entry.members.filter(member => member !== notification);
            if (!entry.members.length)
                entryEnded(entry.key, reason === NotificationCloseReason.Expired);
            if (!notification.transient && reason !== NotificationCloseReason.CloseRequested && !entry.removeOnClose && !watcher.generation.cleared) {
                entry.keepSnapshot = true;
                entry.historyGeneration = watcher.generation;
                entry.closedSnapshot = snapshot(notification);
            }
            if (entry.members.length) {
                // One sender ending must not orphan the other coalesced objects.
                const wasSticky = Rules.lifetime(entry.urgency, entry.expireTimeout) === 0;
                Object.assign(entry, snapshot(entry.members[entry.members.length - 1]));
                refreshTraits(entry);
                if (wasSticky) {
                    entry.remaining = Rules.lifetime(entry.urgency, entry.expireTimeout);
                    entry.clock = holdClock.elapsedMs();
                }
            } else if (retainActions || !entry.keepSnapshot || entry.removeOnClose) {
                entries = entries.filter(candidate => candidate !== entry);
            } else {
                Object.assign(entry, entry.closedSnapshot);
                entry.closedSnapshot = null;
                entry.actions = [];
                entry.hints = {};
                entry.image = entry.image.startsWith("file:") ? entry.image : "";
            }
        }
        delete observers[notification.id];
        if (watcher)
            watcher.destroy();
        // Closing a replaced tag's old objects must not publish an empty slot.
        publish();
    }
    function tick() {
        restoreMemory();
        const now = holdClock.elapsedMs();
        let presentationChanged = false;
        let remainingChanged = false;
        for (const entry of entries.slice()) {
            if (entry.popupHidden || !entry.members.length)
                continue;
            const elapsed = Math.max(0, now - entry.clock);
            entry.clock = now;
            const drawn = drawnIds.includes(entry.key);
            const hidden = Rules.held(entry, dndState.enabled);
            if ((drawn || historyMapped) && (!entry.wasDrawn || entry.missed)) {
                entry.wasDrawn = true;
                entry.missed = false;
                presentationChanged = true;
            } else if (!entry.missed && Rules.missed(entry, entry.wasDrawn, hidden)) {
                entry.missed = true;
                presentationChanged = true;
            }
            const counting = Rules.countsHold(entry, listOpen, drawn, frozen, yielded, hidden);
            if (entry.remaining > 0) {
                if (counting && !entry.counting && entry.paused)
                    entry.remaining = Rules.resume(entry.remaining);
                if (counting) {
                    entry.remaining = Math.max(0, entry.remaining - elapsed);
                    remainingChanged = true;
                } else if (entry.counting)
                    entry.paused = true;
                if (counting && entry.remaining === 0) {
                    if (retainActions && !entry.transient) {
                        hidePopup(entry, true);
                        presentationChanged = true;
                    } else
                        for (const member of entry.members.slice())
                            member.expire();
                }
            }
            entry.counting = counting;
        }
        if (restored && restoredRemaining > 0 && !listOpen && !frozen && !yielded) {
            restoredRemaining -= Math.max(0, now - restoredClock);
            if (restoredRemaining <= 0) {
                entryEnded(restored.key, true);
                restored = null;
            }
        }
        restoredClock = now;
        if (presentationChanged)
            publish();
        else if (remainingChanged && !shuttingDown)
            saveLive();
    }
    function drawnLive() {
        return entries.filter(entry => !entry.popupHidden && entry.members.length && drawnIds.includes(entry.key));
    }
    function hidePopup(entry, expired = false) {
        if (entry.popupHidden)
            return;
        entryEnded(entry.key, expired);
        entry.popupHidden = true;
        entry.counting = false;
        entry.paused = false;
        // Coalescing does not give transient peers permission to stay in history.
        for (const member of entry.members.filter(member => member.transient)) {
            Qt.callLater(() => {
                if (member && member.tracked) {
                    if (expired)
                        member.expire();
                    else
                        member.dismiss();
                }
            });
        }
    }
    function dismissPopups() {
        restoreMemory();
        restored = null;
        restoredRemaining = 0;
        for (const entry of entries.slice()) {
            if (retainActions && entry.members.length && !entry.transient)
                hidePopup(entry);
            else if (entry.members.length)
                dismissEntry(entry);
        }
        publish();
    }
    function captureClear(entry) {
        return {
            entry: entry,
            history: entry.historyGeneration,
            members: entry.members.map(member => ({
                notification: member,
                generation: observers[member.id].generation
            }))
        };
    }
    function currentMember(entry, target) {
        return target.notification && entry.members.includes(target.notification) && observers[target.notification.id]?.generation === target.generation;
    }
    function capturedHistory(target) {
        // A live member may have become history during the slide.
        const generation = target.entry.historyGeneration;
        return generation === target.history || target.members.some(member => member.generation === generation);
    }
    function clearPending(target) {
        const entry = target.entry;
        return entries.includes(entry) && (entry.members.length ? target.members.some(member => currentMember(entry, member)) : capturedHistory(target));
    }
    function deferDismiss(entry, fromList = false) {
        const target = captureClear(entry);
        const removeHistory = fromList || retainActions;
        Qt.callLater(() => root.dismissCaptured(target, removeHistory));
    }
    function dismissCaptured(target, removeHistory = true) {
        const entry = target.entry;
        if (!entries.includes(entry))
            return;
        if (removeHistory && capturedHistory(target)) {
            if (!entry.members.length) {
                dismissEntry(entry, true);
                return;
            }
            entry.keepSnapshot = false;
            entry.closedSnapshot = null;
        }
        for (const member of target.members) {
            if (currentMember(entry, member)) {
                if (removeHistory)
                    member.generation.cleared = true;
                member.notification.dismiss();
            }
        }
    }
    function dismissEntry(entry, fromList = false) {
        if (!entry || !entries.includes(entry))
            return false;
        entry.removeOnClose = fromList || retainActions;
        if (!entry.members.length) {
            entries = entries.filter(candidate => candidate !== entry);
            publish();
        } else {
            for (const member of entry.members.slice())
                member.dismiss();
        }
        return true;
    }
    function invokeEntry(entry, identifier = "default", presented = entry?.actions) {
        if (!entry || !entries.includes(entry) || !entry.members.length || presented !== entry.actions || !presented.some(action => action.identifier === identifier))
            return false;
        const notification = entry.members[entry.members.length - 1];
        if (!notification.tracked || observers[notification.id]?.pending)
            return false;
        const action = notification.actions.find(candidate => candidate.identifier === identifier);
        if (!action)
            return false;
        entry.removeOnClose = !notification.resident;
        const peers = notification.resident ? [] : entry.members.filter(member => member !== notification && !member.resident);
        action.invoke();
        for (const peer of peers)
            peer.dismiss();
        if (entry.members.length)
            entry.removeOnClose = false;
        return true;
    }
    function restore() {
        if (listOpen)
            return false;
        const live = retainActions ? entries.find(entry => entry.popupHidden && entry.members.length) : null;
        if (live) {
            live.popupHidden = false;
            live.remaining = Rules.lifetime(live.urgency, live.expireTimeout);
            live.clock = holdClock.elapsedMs();
            live.counting = false;
            live.paused = false;
            publish();
            return true;
        }
        const entry = entries.find(candidate => !candidate.members.length);
        if (!entry)
            return false;
        restored = entry;
        restoredClock = holdClock.elapsedMs();
        restoredRemaining = Rules.lifetime(entry.urgency, entry.expireTimeout) === 0 ? 0 : 5000;
        return true;
    }
    function listMapped() {
        historyMapped = true;
        for (const entry of entries) {
            entry.missed = false;
            entry.quietArrival = false;
            entry.wasDrawn = true;
        }
        publish();
    }
    ElapsedTimer {
        id: holdClock
    }
    Component.onCompleted: {
        // PersistentProperties restores after component construction, before
        // native lastGeneration notifications and this deferred initialization.
        Qt.callLater(() => {
            if (!shuttingDown) {
                restoreMemory();
                publish();
            }
        });
    }
    Component.onDestruction: shuttingDown = true
    NotificationServer {
        keepOnReload: true
        persistenceSupported: root.retainActions
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: true
        inlineReplySupported: false
        extraHints: ["x-canonical-private-synchronous", "x-dunst-stack-tag", "value"]
        onNotification: notification => root.arrive(notification)
    }
    Component {
        id: observer
        Scope {
            id: watch
            required property Notification notification
            property bool pending: false
            property var generation: ({})
            function changed() {
                generation = {};
                pending = true;
                Qt.callLater(refresh);
            }
            function refresh() {
                pending = false;
                if (notification && notification.tracked)
                    root.update(notification);
            }
            Instantiator {
                model: watch.notification ? watch.notification.actions : []
                delegate: Connections {
                    required property var modelData
                    target: modelData
                    function onTextChanged() {
                        watch.changed();
                    }
                }
            }
            Connections {
                target: watch.notification
                function onSummaryChanged() {
                    watch.changed();
                }
                function onBodyChanged() {
                    watch.changed();
                }
                function onAppNameChanged() {
                    watch.changed();
                }
                function onAppIconChanged() {
                    watch.changed();
                }
                function onDesktopEntryChanged() {
                    watch.changed();
                }
                function onImageChanged() {
                    watch.changed();
                }
                function onUrgencyChanged() {
                    watch.changed();
                }
                function onExpireTimeoutChanged() {
                    watch.changed();
                }
                function onActionsChanged() {
                    watch.changed();
                }
                function onHintsChanged() {
                    watch.changed();
                }
                function onTransientChanged() {
                    watch.changed();
                }
                function onResidentChanged() {
                    watch.changed();
                }
                function onClosed(reason) {
                    root.closed(watch.notification, reason);
                }
            }
        }
    }
    Timer {
        interval: 50
        running: true
        repeat: true
        onTriggered: root.tick()
    }
    // GetConnectionUnixProcessID accepts a well-known name without activation.
    Process {
        id: owner
        command: ["timeout", "--kill-after=1s", "3s", "gdbus", "call", "--session", "--dest", "org.freedesktop.DBus", "--object-path", "/org/freedesktop/DBus", "--method", "org.freedesktop.DBus.GetConnectionUnixProcessID", "org.freedesktop.Notifications"]
        property bool matched: false
        onStarted: matched = false
        stdout: SplitParser {
            onRead: line => {
                const match = /^\(uint32 (\d+),\)$/.exec(line.trim());
                owner.matched = match !== null && Number(match[1]) === Quickshell.processId;
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel notifications: owner probe", line.slice(0, 1024))
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            root.ready = code === 0 && status === 0 && matched;
            root.ownerObserved = true;
        }
        // qmllint enable signal-handler-parameters
        onRunningChanged: if (!running && !matched) {
            root.ready = false;
            root.ownerObserved = true;
            console.warn("harmony-panel notifications: owner probe did not confirm this process");
        }
    }
    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!owner.running)
            owner.running = true
    }
}
