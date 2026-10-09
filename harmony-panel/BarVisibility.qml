import Quickshell.Io

IpcHandler {
    id: root
    required property var coordinator
    property bool shown: true
    target: "bar"

    function toggle(): void {
        if (shown)
            hide();
        else
            show();
    }

    function show(): void {
        shown = true;
    }

    function hide(): void {
        // Clear ownership (and its focus grab) before unmapping any bar.
        coordinator.dismiss();
        shown = false;
    }

    function visible(): bool {
        return shown;
    }
}
