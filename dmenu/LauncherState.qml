import QtQuick

QtObject {
    id: root
    required property var initialRequest
    property var request: initialRequest
    property bool opened: false
    property string mode: "auto"
    signal opening

    function toggle(options: string): string {
        const parsed = JSON.parse(options);
        const nextMode = parsed && parsed.mode || "auto";
        if (!["auto", "clipboard", "emoji"].includes(nextMode))
            throw new Error("Invalid launcher mode");
        if (opened && mode === nextMode) {
            opened = false;
            return "closed";
        }
        if (!parsed || typeof parsed.prompt !== "string" || !Number.isFinite(parsed.width) || parsed.width < 160 || parsed.width > 4096 || !Number.isFinite(parsed.minHeight) || !Number.isFinite(parsed.maxHeight) || parsed.minHeight < 0 || parsed.minHeight > parsed.maxHeight || parsed.maxHeight > 2160)
            throw new Error("Invalid launcher display options");
        request = Object.assign({}, initialRequest, {
            width: parsed.width,
            minHeight: parsed.minHeight,
            maxHeight: parsed.maxHeight,
            prompt: parsed.prompt
        });
        mode = nextMode;
        // Clear the previous query before mapping the window or animating it.
        opening();
        opened = true;
        return "opened";
    }

    function close() {
        opened = false;
    }
}
