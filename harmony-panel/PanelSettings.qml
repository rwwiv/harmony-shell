import QtQuick
import Quickshell
import "Settings.js" as Settings
import "components" as Shared

Scope {
    id: root
    readonly property var snapshot: state.snapshot
    readonly property string errorText: state.errorText
    readonly property bool loaded: state.loaded

    Binding {
        target: Shared.PopupStyle
        property: "fontFamily"
        value: root.snapshot.appearance.fontFamily || Shared.PopupStyle.systemFont.font.family
    }
    Binding {
        target: Shared.PopupStyle
        property: "monospaceFontFamily"
        value: root.snapshot.appearance.monospaceFontFamily
    }

    function reject(path, reason) {
        const message = "Harmony settings path=" + path + " " + reason;
        if (state.errorText !== message)
            console.warn(message);
        state.errorText = message;
    }

    QtObject {
        id: state
        property var snapshot: Settings.defaults()
        property string errorText: ""
        property bool loaded: false
    }

    Shared.SettingsFile {
        onLoaded: (settings, path) => {
            const result = Settings.validate(settings);
            if (result.error) {
                root.reject(path, result.error);
                return;
            }
            state.snapshot = result.snapshot;
            state.loaded = true;
            if (state.errorText)
                console.info("Harmony settings recovered path=" + path);
            state.errorText = "";
        }
        onFailed: (path, reason) => root.reject(path, reason)
        onMissing: path => root.reject(path, "$: neither settings.jsonc nor settings.json exists")
    }
}
