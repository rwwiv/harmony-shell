import Quickshell.Io

IpcHandler {
    required property var controller
    property var audioObserver: null
    property var mediaObserver: null
    property var brightnessObserver: null
    // Comparison bars are displaced by another shell's reservation. Keep their
    // legacy route until screen-global geometry is available for that layout.
    property bool layoutSupported: true

    function ready(): bool {
        return layoutSupported && controller !== null && controller.screens.length > 0;
    }

    // Read-only rollout check for direct hardware bindings on this revision.
    function hardwareReadyV1(): bool {
        return ready() && audioObserver !== null && mediaObserver !== null && brightnessObserver !== null;
    }

    // Versioned admission response, never a claim of confirmed hardware success.
    function admitV1(action: string, value: real, text: string, monitor: string): string {
        if (!ready())
            return "unavailable";
        if (action === "audio-output" || action === "audio-input") {
            if (!Number.isInteger(value) || Math.abs(value) > 100 || text !== "")
                return "invalid";
            if (!audioObserver)
                return "unavailable";
            return audioObserver.admit(action.slice(6), value, monitor);
        }
        if (action === "mute-output" || action === "mute-input") {
            if (value !== 0 || text !== "")
                return "invalid";
            return audioObserver ? audioObserver.admit(action.slice(5), 0, monitor, true) : "unavailable";
        }
        if (action === "brightness" || action === "brightness-set" || action === "keyboard" || action === "keyboard-read") {
            if (text !== "" || !Number.isInteger(value)
                    || (action === "brightness" && Math.abs(value) > 100)
                    || (action === "brightness-set" && (value < 1 || value > 100))
                    || (action === "keyboard-read" && value !== 0)
                    || (action === "keyboard" && ![-1, 0, 1].includes(value)))
                return "invalid";
            return brightnessObserver ? brightnessObserver.admit(action, value, monitor) : "unavailable";
        }
        if (action.startsWith("media-")) {
            if (value !== 0 || text !== "")
                return "invalid";
            return mediaObserver ? mediaObserver.admit(action.slice(6), monitor) : "unavailable";
        }
        // Legacy callers supply percentages, not the device's raw range.
        // Reread it rather than inventing stages from rounded progress text.
        if (action === "present-keyboard" && value >= 0 && value <= 1 && text === "")
            return brightnessObserver ? brightnessObserver.admit("keyboard-read", 0, monitor) : "unavailable";
        if (action.startsWith("present-"))
            return controller.present(action.slice(8), value, text, monitor) ? "accepted" : "invalid";
        return "invalid";
    }

    function audio(direction: string, delta: int, monitor: string): string {
        if (!ready())
            return "";
        const service = direction === "input" ? controller.audioInput : controller.audioOutput;
        const node = service && service.node ? service.node.id : -1;
        const ticket = controller.audio(direction, delta, monitor);
        return ticket ? JSON.stringify({
            ticket: ticket,
            node: node
        }) : "";
    }

    function confirm(ticket: int, level: real, muted: bool): string {
        return controller.confirm(ticket, level, muted);
    }

    function present(kind: string, level: real, text: string, monitor: string): bool {
        if (ready() && kind === "keyboard" && level >= 0 && level <= 1 && text === "")
            return brightnessObserver !== null && brightnessObserver.admit("keyboard-read", 0, monitor) === "accepted";
        return ready() && controller.present(kind, level, text, monitor);
    }

    target: "osd"
}
