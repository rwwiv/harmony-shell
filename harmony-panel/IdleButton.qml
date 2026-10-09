pragma ComponentBehavior: Bound
import QtQuick

ModuleButton {
    id: root
    property var inhibited: null
    property bool busy: false
    signal toggleRequested
    inverted: inhibited === true
    hint: inhibited === null ? "Idle inhibition unavailable" : inhibited ? "Idle lock and sleep disabled" : "Idle lock and sleep enabled"
    onSecondaryRequested: {
        if (!busy && inhibited !== null)
            toggleRequested();
    }
    contentComponent: IdleIcon {
        inhibited: root.inhibited
        animationsEnabled: root.animationsEnabled
        color: root.foregroundColor
    }
    menuComponent: IdleMenu {
        animationsEnabled: root.animationsEnabled
        inhibited: root.inhibited
        busy: root.busy
        errorText: root.errorText
        onToggleRequested: root.toggleRequested()
    }
}
