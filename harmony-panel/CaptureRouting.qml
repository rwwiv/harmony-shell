import Quickshell.Io

IpcHandler {
    required property var coordinator
    required property var surface
    required property var sessionSurface
    property var screens: []
    property string focusedScreen: ""

    function ready(): bool {
        return surface !== null && screens.length > 0;
    }

    function open(): bool {
        if (!ready())
            return false;

        if (surface.shown || surface.launchPending || surface.controller.busy)
            return true;

        coordinator.dismiss();
        sessionSurface.close();
        surface.open(screens.find(candidate => {
            return candidate.name === focusedScreen;
        }) || screens[0], "", true);
        return true;
    }

    function openWith(mode: string): bool {
        if (!["screenshot", "record"].includes(mode) || !ready())
            return false;
        if (surface.shown || surface.launchPending || surface.controller.busy)
            return true;
        coordinator.dismiss();
        sessionSurface.close();
        surface.open(screens.find(candidate => {
            return candidate.name === focusedScreen;
        }) || screens[0], mode, true);
        return true;
    }

    target: "capture"
}
