import QtQuick

QtObject {
    id: root
    property bool opened: false
    property string mode: "auto"
    signal opening

    function toggle(options: string): string {
        const parsed = JSON.parse(options);
        if (!parsed || typeof parsed !== "object" || Array.isArray(parsed))
            throw new Error("Invalid launcher options");
        const nextMode = parsed.mode ?? "auto";
        if (!["auto", "clipboard", "emoji"].includes(nextMode))
            throw new Error("Invalid launcher mode");
        if (opened && mode === nextMode) {
            opened = false;
            return "closed";
        }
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
