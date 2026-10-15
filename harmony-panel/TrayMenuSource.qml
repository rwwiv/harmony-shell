pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

// Keep each parent opener alive while a descendant borrows its menu handle.
// No platform menu/window is created. This adapter is loaded only on user input.
Item {
    id: root
    property var menu: null
    property var selectedEntry: null
    readonly property var nested: child.item
    readonly property var baseEntries: opener.children ? opener.children.values : []
    readonly property var entries: nested ? nested.entries : baseEntries
    readonly property int depth: nested ? nested.depth + 1 : 0
    readonly property string heading: nested ? nested.depth ? nested.heading : selectedEntry ? selectedEntry.text : "" : ""
    visible: false
    onMenuChanged: selectedEntry = null
    onBaseEntriesChanged: {
        if (selectedEntry && baseEntries.indexOf(selectedEntry) < 0)
            selectedEntry = null;
    }
    function enter(entry) {
        if (nested)
            nested.enter(entry);
        else if (entry && baseEntries.indexOf(entry) >= 0 && entry.enabled && entry.hasChildren)
            selectedEntry = entry;
    }
    function back() {
        if (nested && nested.depth > 0)
            nested.back();
        else
            selectedEntry = null;
    }
    QsMenuOpener {
        id: opener
        menu: root.menu
    }
    Loader {
        id: child
        active: root.selectedEntry !== null
        // Resolve lazily: a declarative self-instantiation is rejected by QML.
        source: Qt.resolvedUrl("TrayMenuSource.qml")
        onLoaded: root.nested.menu = Qt.binding(() => root.selectedEntry)
    }
}
