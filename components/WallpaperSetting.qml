pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Qt.labs.folderlistmodel
import "WallpaperConfig.js" as Config

Scope {
    id: root
    readonly property string path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/harmony/settings.json"
    readonly property string statePath: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/harmony/wallpaper.json"
    property bool rotate: false
    // The panel can supply its already validated settings snapshot. The
    // independent locker reads only the wallpaper section of the same file.
    property var config: null
    property var localConfig: Config.parse(undefined)
    readonly property string folder: (config ?? localConfig).folder
    readonly property int intervalMinutes: (config ?? localConfig).intervalMinutes
    readonly property string image: folder ? (selection?.folder === folder ? selection.image : "") : (config ?? localConfig).image
    property var selection: null
    property var pending: null
    property bool selectionLoaded: false

    function fileUrl(path: string): string {
        return "file://" + encodeURIComponent(path).replace(/%2F/g, "/");
    }

    function next(): string {
        if (!rotate || !folder)
            return "disabled";
        const model = files.item as FolderListModel;
        if (pending || !selectionLoaded || !model || model.status !== FolderListModel.Ready)
            return "busy";
        const images = [];
        for (let i = 0; i < model.count; ++i) {
            const path = model.get(i, "filePath");
            if (Config.absolutePath(path))
                images.push(path);
        }
        if (images.length === 0)
            return "empty";

        const available = new Set(images);
        let seen = selection?.folder === folder ? selection.seen.filter(path => available.has(path)) : [];
        const used = new Set(seen);
        let choices = images.filter(path => !used.has(path));
        if (choices.length === 0) {
            seen = [];
            choices = images.length > 1 ? images.filter(path => path !== image) : images;
        }
        const nextImage = choices[Math.floor(Math.random() * choices.length)];
        if (nextImage !== image) {
            pending = {folder: folder, image: nextImage, seen: seen.concat(nextImage)};
            saved.setText(JSON.stringify(pending) + "\n");
        }
        return "accepted";
    }

    function seed() {
        if (!image)
            next();
    }

    FileView {
        id: file
        path: root.config === null ? root.path : ""
        watchChanges: true
        preload: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const wallpaper = Config.parse(JSON.parse(text()).wallpaper);
                if (!wallpaper)
                    throw new Error();
                root.localConfig = wallpaper;
            } catch (_) {
                console.warn("harmony wallpaper: invalid wallpaper setting in settings.json");
            }
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) {
                root.localConfig = Config.parse(undefined);
            } else {
                console.warn("harmony wallpaper: settings read failed", FileViewError.toString(error));
            }
        }
    }

    FileView {
        id: saved
        // The primary panel is the only writer and publishes the saved value
        // itself. The locker watches the file so it also works without the panel.
        path: root.statePath
        watchChanges: !root.rotate
        preload: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const value = JSON.parse(text());
                if (!Config.absolutePath(value.folder) || !Config.absolutePath(value.image))
                    throw new Error();
                const seen = value.seen ?? [value.image];
                if (!Array.isArray(seen) || !seen.every(path => Config.absolutePath(path)))
                    throw new Error();
                root.selection = {folder: value.folder, image: value.image, seen: Array.from(new Set(seen.concat(value.image)))};
            } catch (_) {
                console.warn("harmony wallpaper: invalid saved folder selection");
                root.selection = null;
            }
            root.selectionLoaded = true;
            if (root.rotate)
                console.info("harmony wallpaper: saved selection " + (root.selection ? "loaded" : "unavailable"));
            Qt.callLater(root.seed);
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) {
                root.selection = null;
                root.selectionLoaded = true;
                if (root.rotate)
                    console.info("harmony wallpaper: no saved selection");
                Qt.callLater(root.seed);
            } else {
                console.warn("harmony wallpaper: selection read failed", FileViewError.toString(error));
            }
        }
        onSaved: {
            root.selection = root.pending;
            root.pending = null;
            Qt.callLater(root.seed);
        }
        onSaveFailed: error => {
            root.pending = null;
            root.selectionLoaded = false;
            console.warn("harmony wallpaper: selection write failed", FileViewError.toString(error));
        }
    }

    Loader {
        id: files
        active: root.rotate && root.folder !== ""
        sourceComponent: FolderListModel {
            folder: root.fileUrl(root.folder)
            sortField: FolderListModel.Name
            nameFilters: ["*.avif", "*.bmp", "*.gif", "*.jpeg", "*.jpg", "*.png", "*.svg", "*.tif", "*.tiff", "*.webp"]
            showDirs: false
            showOnlyReadable: true
            onStatusChanged: Qt.callLater(root.seed)
            onCountChanged: Qt.callLater(root.seed)
        }
    }
}
