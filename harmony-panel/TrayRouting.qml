import QtQuick
import Quickshell.Io
import "Tray.js" as Tray

QtObject {
    id: root
    required property var coordinator
    required property var sessionSurface
    required property var captureSurface
    required property var reminderHost
    property var screens: []
    property string focusedScreen: ""
    property var trayItems: []
    property bool barShown: true
    property IpcHandler ipc: IpcHandler {
        target: "tray"
        function toggle(): bool {
            return root.toggle();
        }
    }

    function toggle(): bool {
        if (coordinator.visible && coordinator.activeKind === "tray") {
            coordinator.dismiss();
            return true;
        }
        if (!barShown || !Tray.visibleItems(trayItems).length || !screens.length)
            return false;
        // Never interrupt a capture committed to its release handoff.
        if (captureSurface.launchPending || captureSurface.controller.busy)
            return false;
        const screen = screens.find(candidate => candidate.name === focusedScreen) || screens[0];
        const host = coordinator.hosts.find(candidate => candidate.screen === screen);
        if (!host || !host.trayControl || !host.trayControl.visible)
            return false;
        sessionSurface.close();
        captureSurface.close();
        reminderHost.close();
        return host.openTray(true);
    }
}
