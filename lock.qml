//@ pragma IgnoreSystemSettings
import QtQuick
import Quickshell
import "lock" as Lock
import "harmony-panel" as Panel

// Real session lock. Use lock-preview.qml for fake-backed interface work.
ShellRoot {
    Component.onCompleted: Quickshell.watchFiles = false
    Panel.PanelSettings { id: panelSettings }
    Panel.CompositorIntegration {
        id: desktop
        compositor: panelSettings.snapshot.compositor
    }

    Lock.Shell {
        focusedMonitorName: desktop.focusedOutput
    }
}
