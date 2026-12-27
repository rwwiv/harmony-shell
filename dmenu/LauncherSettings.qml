import QtQuick
import Quickshell
import "settings" as Config

Scope {
    id: root
    readonly property string fontFamily: state.fontFamily
    readonly property string monospaceFontFamily: state.monospaceFontFamily
    readonly property string compositor: state.compositor

    QtObject {
        id: state
        property string fontFamily: ""
        property string monospaceFontFamily: ""
        property string compositor: "default"
    }

    function reject(path, reason) {
        console.warn("Harmony launcher settings path=" + path + " " + reason + "; keeping previous appearance");
    }

    function load(settings, path) {
        const compositor = settings.compositor === undefined ? "default" : settings.compositor;
        if (["default", "hyprland"].includes(compositor))
            state.compositor = compositor;
        else
            reject(path, "$.compositor: expected default or hyprland");
        const appearance = settings.appearance === undefined ? {} : settings.appearance;
        if (!appearance || typeof appearance !== "object" || Array.isArray(appearance)) {
            reject(path, "$.appearance: expected object");
            return;
        }
        for (const key of ["fontFamily", "monospaceFontFamily"]) {
            if (appearance[key] !== undefined && (typeof appearance[key] !== "string" || !appearance[key].trim())) {
                reject(path, "$.appearance." + key + ": expected a non-empty font family name");
                return;
            }
        }
        state.fontFamily = appearance.fontFamily?.trim() ?? "";
        state.monospaceFontFamily = appearance.monospaceFontFamily?.trim() ?? "";
    }

    Config.SettingsFile {
        onLoaded: (settings, path) => root.load(settings, path)
        onFailed: (path, reason) => root.reject(path, reason)
        onMissing: path => root.load({}, path)
    }
}
