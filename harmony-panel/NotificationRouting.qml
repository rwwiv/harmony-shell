import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    required property var controller
    required property var dndState
    // C5.4 supplies the summoned list. No invisible list is opened here.
    property var historySurface: null
    property var shellContext: null
    readonly property string epoch: String(Quickshell.processId) + ":" + Date.now()
    property int revision: 0
    property int advertisedUnseen: -1
    readonly property string statusPayload: JSON.stringify({
        ready: controller.ready,
        unseen: controller.unseen,
        historyShown: historySurface?.shown === true,
        dnd: {
            enabled: dndState.enabled, shown: dndState.shown,
            loaded: dndState.loaded === true, busy: dndState.busy === true,
            actionError: dndState.actionError || "", errorText: dndState.errorText || "",
            soundSyncFailed: dndState.soundSyncFailed === true
        }
    })
    onStatusPayloadChanged: {
        revision++;
        Qt.callLater(publishStatus);
    }

    function status(): string {
        return JSON.stringify(Object.assign(JSON.parse(statusPayload), {epoch: epoch, revision: revision}));
    }
    function publishStatus() {
        if (advertisedUnseen !== controller.unseen) {
            advertisedUnseen = controller.unseen;
            ipc.unreadCountChanged(advertisedUnseen);
        }
        ipc.statusChanged(status());
    }

    function dismiss(): bool {
        const entry = controller.drawnLive()[0];
        if (!entry)
            return false;
        const fromList = controller.listOpen;
        Qt.callLater(() => controller.dismissEntry(entry, fromList));
        return true;
    }
    function dismissAll(): bool {
        const entries = controller.drawnLive();
        if (!entries.length)
            return false;
        const fromList = controller.listOpen;
        Qt.callLater(() => entries.forEach(entry => controller.dismissEntry(entry, fromList)));
        return true;
    }
    function invoke(): bool {
        const entry = controller.drawnLive()[0];
        if (!entry || !entry.actions.some(action => action.identifier === "default"))
            return false;
        Qt.callLater(() => controller.invokeEntry(entry));
        return true;
    }
    function restore(): bool {
        if (controller.listOpen || !controller.entries.some(entry => (!entry.members.length && !entry.recoveryPending) || (controller.retainActions && entry.popupHidden && entry.members.length)))
            return false;
        Qt.callLater(() => controller.restore());
        return true;
    }
    function history(screenName = "", keyboard = true): bool {
        if (!controller.ready || !historySurface)
            return false;
        if ((shellContext?.exclusiveActive || shellContext?.captureActive) && !historySurface.shown)
            return false;
        const screen = screenName ? Quickshell.screens.find(candidate => candidate.name === screenName) : null;
        if (screenName && !screen)
            return false;
        Qt.callLater(() => historySurface.toggle(screen, keyboard));
        return true;
    }
    function toggleDnd(): bool {
        const value = !dndState.shown;
        Qt.callLater(() => dndState.setEnabled(value));
        return true;
    }
    IpcHandler {
        id: ipc
        target: "notifications"
        signal statusChanged(string value)
        signal unreadCountChanged(int value)
        function status(): string {
            // Signal establishes the subscription after the initial query; its
            // epoch/revision prevents an older query response winning a race.
            Qt.callLater(root.publishStatus);
            return root.status();
        }
        function context(value: string): bool {
            return root.shellContext !== null && root.shellContext.update(value, root.epoch);
        }
        function ready(): bool {
            return root.controller.ready;
        }
        function unseen(): int {
            return root.controller.unseen;
        }
        function unreadCount(): int {
            return root.controller.unseen;
        }
        function dismiss(): bool {
            return root.dismiss();
        }
        function dismissAll(): bool {
            return root.dismissAll();
        }
        function invoke(): bool {
            return root.invoke();
        }
        function restore(): bool {
            return root.restore();
        }
        function history(): bool {
            return root.history();
        }
        function historyOnScreen(screen: string, keyboard: bool): bool {
            return root.history(screen, keyboard);
        }
    }
    IpcHandler {
        target: "dnd"
        function set(value: bool): bool {
            return root.dndState.setEnabled(value);
        }
        function toggle(): bool {
            return root.toggleDnd();
        }
    }
}
