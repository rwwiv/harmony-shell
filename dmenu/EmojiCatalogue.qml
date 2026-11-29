import QtQuick
import Quickshell
import Quickshell.Io
import "Emoji.js" as Emoji

QtObject {
    id: root
    property var rows: []
    readonly property var groups: Emoji.groups(rows)
    property string status: "idle"
    property FileView source: FileView {
        path: Quickshell.shellPath("assets/emoji.json")
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                if (!Array.isArray(parsed) || !parsed.length || !parsed.every(row => row.kind === "emoji" && typeof row.value === "string" && row.value.length > 0 && typeof row.text === "string" && typeof row.detail === "string" && Array.isArray(row.keywords) && row.keywords.every(word => typeof word === "string")))
                    throw new Error("Invalid emoji catalogue");
                root.rows = parsed;
                root.status = "ready";
            } catch (error) {
                root.status = "error";
                console.error("harmony-launcher: cannot parse emoji catalogue:", error);
            }
        }
        onLoadFailed: error => {
            root.status = "error";
            console.error("harmony-launcher: cannot load emoji catalogue:", error);
        }
    }
}
