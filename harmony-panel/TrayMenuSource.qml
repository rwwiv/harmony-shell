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
    readonly property bool awaitingModel: !!menu && !opener.children
    readonly property var baseEntries: opener.children ? opener.children.values : []
    readonly property bool selectionValid: selectedEntry !== null && baseEntries.indexOf(selectedEntry) >= 0 && selectedEntry.enabled && selectedEntry.hasChildren
    readonly property var rows: {
        const identityLane = baseEntries.some(entry => entry && !entry.isSeparator && (entry.buttonType !== 0 || !!entry.icon));
        const result = [];
        for (const entry of baseEntries) {
            result.push({entry: entry, level: 0, parentEntry: null, expanded: entry === selectedEntry && selectionValid, identityLane: identityLane});
            if (entry === selectedEntry && nested) {
                for (const row of nested.rows)
                    result.push({entry: row.entry, level: row.level + 1, parentEntry: row.parentEntry || entry, expanded: row.expanded, identityLane: row.identityLane});
            }
        }
        return result;
    }
    readonly property var entries: rows.map(row => row.entry)
    readonly property int depth: nested ? nested.depth + 1 : 0
    readonly property string heading: nested ? nested.depth ? nested.heading : selectedEntry ? selectedEntry.text : "" : ""
    visible: false
    onMenuChanged: selectedEntry = null
    onSelectionValidChanged: if (!selectionValid)
        selectedEntry = null
    onBaseEntriesChanged: {
        if (selectedEntry && baseEntries.indexOf(selectedEntry) < 0)
            selectedEntry = null;
    }
    function enter(entry) {
        if (entry && baseEntries.indexOf(entry) >= 0 && entry.enabled && entry.hasChildren)
            selectedEntry = selectedEntry === entry ? null : entry;
        else if (nested)
            nested.enter(entry);
    }
    function collapse(entry) {
        if (selectedEntry === entry)
            selectedEntry = null;
        else if (nested)
            nested.collapse(entry);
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
        active: root.selectionValid
        // Resolve lazily: a declarative self-instantiation is rejected by QML.
        source: Qt.resolvedUrl("TrayMenuSource.qml")
        onLoaded: root.nested.menu = Qt.binding(() => root.selectedEntry)
    }
}
