//@ pragma IgnoreSystemSettings
import QtQuick
import Quickshell
import "lock" as Lock

// Real session lock. Use lock-preview.qml for fake-backed interface work.
ShellRoot {
    Component.onCompleted: Quickshell.watchFiles = false

    Lock.Shell {
    }
}
