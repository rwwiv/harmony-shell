import QtQuick

QtObject {
    id: root
    required property var initialRequest
    property var request: initialRequest
    property bool opened: false
    signal opening

    function toggle(options: string): string {
        if (opened) {
            opened = false;
            return "closed";
        }
        const parsed = JSON.parse(options);
        if (!parsed || typeof parsed.prompt !== "string" || !Number.isFinite(parsed.width) || parsed.width < 160 || parsed.width > 4096 || !Number.isFinite(parsed.minHeight) || !Number.isFinite(parsed.maxHeight) || parsed.minHeight < 0 || parsed.minHeight > parsed.maxHeight || parsed.maxHeight > 2160)
            throw new Error("Invalid launcher display options");
        request = Object.assign({}, initialRequest, {
            width: parsed.width,
            minHeight: parsed.minHeight,
            maxHeight: parsed.maxHeight,
            prompt: parsed.prompt
        });
        // Clear the previous query before mapping the window or animating it.
        opening();
        opened = true;
        return "opened";
    }

    function close() {
        opened = false;
    }
}
