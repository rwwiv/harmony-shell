import Quickshell.Io

IpcHandler {
    id: root
    required property var coordinator
    required property var surface
    property var screens: []
    property string focusedScreen: ""
    target: "session"

    function ready(): bool {
        return surface !== null && screens.length > 0;
    }

    function toggle(): bool {
        if (!ready() || surface.screenshotBusy)
            return false;
        if (surface.shown) {
            surface.close();
            return true;
        }
        const screen = screens.find(candidate => candidate.name === focusedScreen) || screens[0];
        coordinator.dismiss();
        surface.open(screen, true);
        return true;
    }
}
