import QtQuick
import Quickshell
import Quickshell.Io
import "Emoji.js" as Emoji

Scope {
    id: root
    property string path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/harmony/emoji-variants.json"
    property var choices: ({})
    property bool loaded: false
    property bool dirty: false
    property bool saving: false
    readonly property bool busy: dirty || saving
    property string errorText: ""
    property string sent: ""
    signal saveFailed

    function remember(base, value) {
        const retry = errorText.length > 0 && !saving;
        if (choices[base] === value && !retry)
            return;
        choices = Object.assign({}, choices, {
            [base]: value
        });
        dirty = true;
        if (retry) {
            // A failed FileView write caches the attempted bytes. Reload before
            // explicitly retrying, or setText may suppress an identical write.
            loaded = false;
            file.reload();
        } else {
            flush();
        }
    }

    function flush() {
        if (!loaded || saving || !dirty)
            return;
        dirty = false;
        sent = JSON.stringify({
            version: 1,
            choices: choices
        });
        saving = true;
        file.setText(sent);
    }

    FileView {
        id: file
        path: root.path
        printErrors: false
        atomicWrites: true
        onLoaded: {
            try {
                // An explicit choice made during startup wins over the seed.
                root.choices = Object.assign({}, Emoji.parseChoices(text()), root.choices);
            } catch (error) {
                root.errorText = "Saved emoji variants could not be read";
                console.warn("harmony-launcher: invalid emoji preferences path=" + root.path, error);
            }
            root.loaded = true;
            Qt.callLater(root.flush);
        }
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                root.errorText = "Saved emoji variants could not be read";
                console.warn("harmony-launcher: emoji preferences read failed path=" + root.path, FileViewError.toString(error));
            }
            root.loaded = true;
            Qt.callLater(root.flush);
        }
        onSaved: {
            root.saving = false;
            root.errorText = "";
            Qt.callLater(root.flush);
        }
        onSaveFailed: error => {
            root.saving = false;
            root.dirty = false;
            root.errorText = "Emoji variant not saved · see launcher logs";
            console.warn("harmony-launcher: emoji preferences write failed path=" + root.path, FileViewError.toString(error));
            root.saveFailed();
        }
    }
}
