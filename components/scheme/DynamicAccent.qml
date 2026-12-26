pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../PopupPalette.js" as Palette

// matugen's accent colors for the current wallpaper, shared through a cache
// file: every process watches it, and the one with `helper` set (the panel)
// regenerates it. `tones` is null until the first result, so consumers fall
// back (PopupPalette.resolve). Runtime-only module: Quickshell.Io.
QtObject {
    id: root
    // Named dark/light sets and an optional primary map keyed by tone.
    property var tones: null
    property string image: ""
    // dynamic_accent.py; set only in the process that should run matugen,
    // which then regenerates from the current wallpaper.
    property string helper: ""
    property string startupImage: ""
    onHelperChanged: Qt.callLater(refreshStartup)
    onStartupImageChanged: Qt.callLater(refreshStartup)
    readonly property string cachePath: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/harmony/dynamic-accent.json"

    function parse(text) {
        try {
            const data = JSON.parse(text);
            if (!Palette.validTones(data.material) || !Palette.validTones(data.zenbones))
                throw new Error("invalid tone sets");
            root.tones = {material: data.material, zenbones: data.zenbones, primary: data.primary};
            root.image = data.image || "";
        } catch (error) {
            console.warn("harmony dynamic accent: unreadable " + root.cachePath + ": " + error);
        }
    }
    // Regenerate from imagePath, or from awww's current wallpaper when empty.
    property bool refreshPending: false
    property string pendingImage: ""
    function refreshStartup() {
        refresh(startupImage);
    }

    function refresh(imagePath) {
        if (!helper)
            return;
        if (generator.running) {
            refreshPending = true;
            pendingImage = imagePath || "";
            return;
        }
        generator.command = ["python3", "-B", helper].concat(imagePath ? [imagePath] : []).concat(["--out", cachePath]);
        generator.running = true;
    }

    property FileView file: FileView {
        path: root.cachePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parse(text())
    }
    property Process generator: Process {
        stderr: StdioCollector {
            id: generatorErrors
        }
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0)
                console.warn("harmony dynamic accent: helper exit=" + exitCode + " " + generatorErrors.text.trim());
            // The file watch delivers the result; a missed event costs nothing.
            root.file.reload();
            if (root.refreshPending) {
                root.refreshPending = false;
                root.refresh(root.pendingImage);
            }
        }
        // qmllint enable signal-handler-parameters
    }
}
