pragma ComponentBehavior: Bound
import QtQuick

ModuleButton {
    id: root
    property var dndEnabled: null
    property bool busy: false
    signal toggleRequested
    inverted: dndEnabled === true
    hint: dndEnabled === null ? "Do Not Disturb unavailable" : "Do Not Disturb " + (dndEnabled ? "on" : "off")
    onSecondaryRequested: {
        if (!busy && dndEnabled !== null)
            toggleRequested();
    }
    contentComponent: DndIcon {
        dndEnabled: root.dndEnabled
        animationsEnabled: root.animationsEnabled
        color: root.foregroundColor
    }
    menuComponent: DndMenu {
        animationsEnabled: root.animationsEnabled
        dndEnabled: root.dndEnabled
        busy: root.busy
        errorText: root.errorText
        onToggleRequested: root.toggleRequested()
    }
}
