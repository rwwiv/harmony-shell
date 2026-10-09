pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "." as Panel

// Manual, service-free reproduction of the production popover resize path.
Scope {
    id: root
    readonly property bool hiddenCheck: Quickshell.env("HARMONY_RESIZE_PROBE_HIDDEN") === "1"
    property int step: 0
    property real collapsedHeight: 0
    property real nativeHeight: 0

    function layoutHidden(item) {
        for (const child of item.children)
            layoutHidden(child);
        if (typeof item.forceLayout === "function")
            item.forceLayout();
    }

    function trace(event) {
        console.info("resize-probe", JSON.stringify({
            event: event,
            time: Date.now(),
            requestedHeight: popup.implicitHeight,
            actualHeight: popup.height,
            actualWidth: popup.width,
            frameHeight: popup.mask.item.height,
            contentHeight: popup.loadedContent ? popup.loadedContent.implicitHeight : 0,
            dpr: popup.devicePixelRatio,
            expanded: popup.menu ? popup.menu.detailsExpanded : false
        }));
    }

    // Supplies the production anchor geometry without mapping a second window.
    // Quickshell substitutes the platform-specific panel at runtime.
    // qmllint disable uncreatable-type
    PanelWindow {
        id: bar
        visible: false
        implicitWidth: 600
        implicitHeight: 36
        exclusiveZone: 0
        anchors {
            top: true
            right: true
        }
    }
    // qmllint enable uncreatable-type

    Panel.PanelPopover {
        id: popup
        panelWindow: bar
        placement: "top"
        // Retain the production namespace so its no-animation rule also applies.
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        contentComponent: Component {
            Panel.NetworkMenu {
                networkState: ({
                        name: "192.0.2.1",
                        status: "Resize probe (synthetic data)",
                        details: Array.from({
                            length: 11
                        }, (_, i) => ({
                                    label: "Field " + (i + 1),
                                    value: "Synthetic value",
                                    monospace: false
                                }))
                    })
                onDetailsExpandedChanged: root.trace("disclosure")
                onActionRequested: console.info("resize-probe: Wi-Fi action disabled; close with Ctrl+C")
            }
        }
        onHeightChanged: root.trace("actual-height")
        onWidthChanged: root.trace("actual-width")
        Component.onCompleted: {
            if (!root.hiddenCheck)
                Qt.callLater(open);
        }
    }

    Connections {
        target: popup
        function onImplicitHeightChanged() {
            root.trace("requested-height");
        }
    }

    // A bounded import/layout smoke check, never maps a surface or takes focus.
    Timer {
        interval: 300
        running: root.hiddenCheck
        repeat: true
        onTriggered: {
            root.layoutHidden(popup.contentItem);
            if (!popup.menu)
                throw new Error("Resize probe menu failed to load");
            if (root.step === 0) {
                root.collapsedHeight = popup.mask.item.height;
                root.nativeHeight = popup.height;
                popup.menu.detailsExpanded = true;
            } else if (root.step === 1) {
                if (popup.height !== root.nativeHeight || popup.implicitHeight !== root.nativeHeight)
                    throw new Error("Resize probe native height changed");
                if (popup.mask.item.height <= root.collapsedHeight)
                    throw new Error("Resize probe did not expand");
                popup.menu.detailsExpanded = false;
            } else {
                if (popup.height !== root.nativeHeight || popup.implicitHeight !== root.nativeHeight)
                    throw new Error("Resize probe native height changed");
                if (popup.mask.item.height !== root.collapsedHeight)
                    throw new Error("Resize probe did not collapse");
                console.info("resize-probe: hidden check passed");
                Qt.quit();
            }
            root.step++;
        }
    }
}
