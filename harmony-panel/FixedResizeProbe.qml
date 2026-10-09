pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "." as Panel
import "components"
import "components/PanelStyle.js" as Style

// Isolated A/B experiment. Production popover and reveal behavior are unchanged.
// qmllint disable uncreatable-type
PanelWindow {
    id: root
    readonly property bool hiddenCheck: Quickshell.env("HARMONY_RESIZE_PROBE_HIDDEN") === "1"
    property int step: 0
    property real initialHeight: 0
    property real collapsedHeight: 0
    implicitWidth: Style.popupWidth
    implicitHeight: screen ? Math.max(1, screen.height - 36 - Style.spacing - 8) : 640
    visible: !hiddenCheck
    screen: Quickshell.screens[0]
    color: "transparent"
    anchors {
        top: true
        right: true
    }
    // Match ResizeProbe's fake 600px bar and center trigger (right edge = 300).
    // Exported qmltypes omit this value type; hidden runtime check covers it.
    // qmllint disable unresolved-type unqualified
    margins {
        top: 36 + Style.spacing
        right: 300
    }
    // qmllint enable unresolved-type unqualified
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.namespace: "harmony-panel-popover"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {
        item: frame
    }

    function trace(event) {
        console.info("resize-probe", JSON.stringify({
            event: event,
            time: Date.now(),
            mode: "fixed",
            requestedHeight: root.implicitHeight,
            actualHeight: root.height,
            actualWidth: root.width,
            frameHeight: frame.height,
            contentHeight: frame.loadedContent ? frame.loadedContent.implicitHeight : 0,
            dpr: root.devicePixelRatio,
            expanded: frame.menu ? frame.menu.detailsExpanded : false
        }));
    }

    function layoutHidden(item) {
        for (const child of item.children)
            layoutHidden(child);
        if (typeof item.forceLayout === "function")
            item.forceLayout();
    }

    onHeightChanged: trace("actual-height")
    onImplicitHeightChanged: trace("requested-height")

    PanelPopupFrame {
        id: frame
        width: parent.width
        height: Math.min(root.height, implicitHeight)
        onHeightChanged: root.trace("frame-height")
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
    }

    Timer {
        interval: 300
        running: root.hiddenCheck
        repeat: true
        onTriggered: {
            root.layoutHidden(frame);
            if (!frame.menu)
                throw new Error("Fixed probe menu failed to load");
            if (root.step === 0) {
                root.initialHeight = root.height;
                root.collapsedHeight = frame.height;
                frame.menu.detailsExpanded = true;
            } else {
                if (root.height !== root.initialHeight || root.implicitHeight !== root.initialHeight)
                    throw new Error("Fixed probe native height changed");
                if (root.mask.item !== frame)
                    throw new Error("Fixed probe input region detached from frame");
                if (root.step === 1) {
                    if (frame.height <= root.collapsedHeight)
                        throw new Error("Fixed probe frame did not expand");
                    frame.menu.detailsExpanded = false;
                } else {
                    if (frame.height !== root.collapsedHeight)
                        throw new Error("Fixed probe frame did not collapse");
                    console.info("resize-probe: hidden check passed");
                    Qt.quit();
                }
            }
            root.step++;
        }
    }
}
// qmllint enable uncreatable-type
