import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    required property var controller
    required property var dndState
    // C5.4 supplies the summoned list. No invisible list is opened here.
    property var historySurface: null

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
        if (controller.listOpen || !controller.entries.some(entry => !entry.members.length && !entry.recoveryPending))
            return false;
        Qt.callLater(() => controller.restore());
        return true;
    }
    function history(): bool {
        if (!controller.ready || historySurface === null)
            return false;
        Qt.callLater(() => historySurface.toggle());
        return true;
    }
    function toggleDnd(): bool {
        const value = !dndState.shown;
        Qt.callLater(() => dndState.setEnabled(value));
        return true;
    }
    IpcHandler {
        target: "notifications"
        function ready(): bool {
            return root.controller.ready;
        }
        function unseen(): int {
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
    }
    IpcHandler {
        target: "dnd"
        function toggle(): bool {
            return root.toggleDnd();
        }
    }
}
