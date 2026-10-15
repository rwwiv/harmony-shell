import Quickshell.Io

IpcHandler {
    required property var coordinator
    required property var surface
    required property var sessionSurface
    required property var captureSurface
    property var screens: []
    property string focusedScreen: ""

    function ready(): bool {
        return surface !== null && screens.length > 0;
    }

    function open(): bool {
        return openOnScreen(screens.find(candidate => candidate.name === focusedScreen) || screens[0]);
    }

    function openOnScreen(screen): bool {
        if (!ready())
            return false;

        if (!screens.includes(screen)) {
            console.warn("harmony-panel: Reminder handoff skipped, screen unavailable", screen ? screen.name : "");
            return false;
        }

        if (surface.shown)
            return true;

        // Do not cancel a capture already committed to its release handoff.
        if (captureSurface.launchPending || captureSurface.controller.busy)
            return false;

        coordinator.dismiss();
        sessionSurface.close();
        captureSurface.close();
        surface.open(screen);
        return true;
    }

    target: "reminder"
}
