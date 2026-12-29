pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Qt.labs.folderlistmodel
import "WallpaperConfig.js" as Config

Scope {
    id: root
    readonly property string statePath: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/harmony/wallpaper.json"
    property bool rotate: false
    // The panel can supply its already validated settings snapshot. The
    // independent locker reads only the wallpaper section of the same file.
    property var config: null
    property var localConfig: Config.parse(undefined)
    readonly property string folder: (config ?? localConfig).folder
    readonly property int intervalMinutes: (config ?? localConfig).intervalMinutes
    readonly property string image: folder ? (selection?.folder === folder ? selection.image : "") : (config ?? localConfig).image
    readonly property bool usePreparedCache: (config ?? localConfig).preparedCache === true
    readonly property bool settingsLookupFinished: config !== null || settings.lookupFinished
    readonly property bool initialLookupPending: !settingsLookupFinished || (folder !== "" && !saved.lookupFinished)
    property var selection: null
    property var pending: null
    property bool selectionLoaded: false
    property var proposal: null
    property var rejectedImages: []
    property var preparedFormats: []
    property int retryBudget: 3

    onFolderChanged: {
        proposal = null;
        rejectedImages = [];
    }

    onUsePreparedCacheChanged: if (!usePreparedCache)
        proposal = null

    function fileUrl(path: string): string {
        return Config.fileUrl(path);
    }

    function next(retry = false): string {
        if (!rotate || !folder)
            return "disabled";
        const model = files.item as FolderListModel;
        if (pending || proposal || !selectionLoaded || !model || model.status !== FolderListModel.Ready)
            return "busy";
        if (!retry)
            retryBudget = 3;
        const images = [];
        for (let i = 0; i < model.count; ++i) {
            const path = model.get(i, "filePath");
            if (Config.imagePath(path) && !rejectedImages.includes(path))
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
            const candidate = {folder: folder, image: nextImage, seen: seen.concat(nextImage)};
            if (usePreparedCache)
                proposal = candidate;
            else
                save(candidate);
        }
        return "accepted";
    }

    function save(candidate) {
        pending = candidate;
        saved.setText(JSON.stringify(candidate) + "\n");
    }

    function prepared(path: string, success: bool) {
        const candidate = proposal?.image === path && proposal.folder === folder ? proposal : null;
        if (candidate)
            proposal = null;
        if (success) {
            if (candidate)
                save(candidate);
        } else if (candidate || (folder && image === path)) {
            rejectedImages = rejectedImages.concat(path);
            if (retryBudget > 0) {
                retryBudget--;
                Qt.callLater(root.retrySelection);
            }
        }
    }

    function retrySelection() {
        const result = next(true);
        if (result === "empty")
            console.warn("harmony wallpaper: no decodable candidates remain");
    }

    function seed() {
        if (!image)
            next();
    }

    SettingsFile {
        id: settings
        property bool lookupFinished: false

        enabled: root.config === null
        onLoaded: (data, path) => {
            const wallpaper = Config.parse(data.wallpaper);
            if (wallpaper)
                root.localConfig = wallpaper;
            else
                console.warn("harmony wallpaper: invalid wallpaper setting in", path);
            lookupFinished = true;
        }
        onFailed: (path, reason) => {
            console.warn("harmony wallpaper: settings path=" + path, reason);
            lookupFinished = true;
        }
        onMissing: {
            root.localConfig = Config.parse(undefined);
            lookupFinished = true;
        }
    }

    FileView {
        id: saved
        property bool lookupFinished: false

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
                if (!Config.absolutePath(value.folder) || !Config.imagePath(value.image))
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
            lookupFinished = true;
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
            lookupFinished = true;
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
        active: root.rotate && root.folder !== "" && (!root.usePreparedCache || root.preparedFormats.length > 0)
        sourceComponent: FolderListModel {
            folder: root.fileUrl(root.folder)
            sortField: FolderListModel.Name
            nameFilters: root.usePreparedCache ? root.preparedFormats.map(format => "*." + format)
                : ["*.avif", "*.bmp", "*.gif", "*.jpeg", "*.jpg", "*.png", "*.tif", "*.tiff", "*.webp"]
            showDirs: false
            showOnlyReadable: true
            onStatusChanged: Qt.callLater(root.seed)
            onCountChanged: Qt.callLater(root.seed)
        }
    }
}
