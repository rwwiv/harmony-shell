import Quickshell.Io

IpcHandler {
    required property var controller
    property var audioObserver: null
    // Comparison bars are displaced by another shell's reservation. Keep their
    // legacy route until screen-global geometry is available for that layout.
    property bool layoutSupported: true

    function ready(): bool {
        return layoutSupported && controller !== null && controller.screens.length > 0;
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
        return ready() && controller.present(kind, level, text, monitor);
    }

    target: "osd"
}
