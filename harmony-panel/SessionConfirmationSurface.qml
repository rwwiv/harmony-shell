pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

Scope {
    id: root
    property var adwaita: null
    property bool animationsEnabled: true
    property bool nativeGrab: true
    property bool enabled: true
    property bool shown: false
    // Keep the old source's grab suspended until this one has been released.
    property bool blocking: false
    property SessionMenu origin: null
    property var targetScreen: null
    property var action: null
    property int openingReason: Qt.OtherFocusReason
    property bool submitted: false

    function openFor(menu, screen, row, reason) {
        if (!enabled || blocking || !screen)
            return false;
        origin = menu;
        targetScreen = screen;
        action = row;
        openingReason = reason;
        blocking = true;
        submitted = false;
        shown = true;
        return true;
    }

    function cancelFor(menu, restoreFocus = true, reason = Qt.OtherFocusReason) {
        if (origin === menu)
            finish(false, restoreFocus, reason);
    }

    function finish(confirmed, restoreFocus, reason) {
        if (!shown)
            return;
        const menu = origin;
        const id = action.id;
        shown = false;
        submitted = false;
        guard.stop();
        action = null;
        targetScreen = null;
        // Keep the source hidden while it handles admission or restores focus.
        Qt.callLater(() => {
            root.origin = null;
            root.blocking = false;
        });
        menu?.finishConfirmation(id, confirmed, restoreFocus, reason);
    }

    onEnabledChanged: if (!enabled)
        finish(false, false, Qt.OtherFocusReason)
    onOriginChanged: if (!origin && shown)
        finish(false, false, Qt.OtherFocusReason)

    Timer {
        id: guard
        readonly property var platformHints: Qt.styleHints
        interval: platformHints.mouseDoubleClickInterval
    }
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.targetScreen && !Quickshell.screens.includes(root.targetScreen))
                root.finish(false, false, Qt.OtherFocusReason);
        }
    }

    // The entire monitor is the modal input area; only the dialog is painted.
    // qmllint disable uncreatable-type
    PanelWindow {
        id: host
        screen: root.targetScreen
        visible: root.shown && screen !== null
        anchors {
            top: true
            right: true
            bottom: true
            left: true
        }
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        color: "transparent"
        WlrLayershell.namespace: "harmony-session-confirmation"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible && root.submitted ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        HyprlandFocusGrab {
            windows: [host]
            active: root.nativeGrab && host.visible && root.submitted
            onCleared: if (root.nativeGrab && host.visible && root.submitted)
                root.finish(false, true, Qt.OtherFocusReason)
        }
        Connections {
            target: dialog.Window.window
            function onFrameSwapped() {
                if (!host.visible || root.submitted)
                    return;
                // The opening click cannot also commit a destructive action.
                guard.restart();
                dialog.focusCancel(root.openingReason);
                root.submitted = true;
            }
        }
        SessionConfirmationDialog {
            id: dialog
            anchors.fill: parent
            adwaita: root.adwaita
            animationsEnabled: root.animationsEnabled
            question: root.action?.confirmation ?? ""
            confirmText: root.action?.text ?? ""
            confirmEnabled: root.origin?.canConfirm(root.action?.id ?? "") ?? false
            guarded: !root.submitted || guard.running
            onCanceled: reason => root.finish(false, true, reason)
            onConfirmed: reason => {
                if (root.enabled && root.submitted && !guard.running && dialog.confirmEnabled)
                    root.finish(true, true, reason);
            }
        }
    }
}
