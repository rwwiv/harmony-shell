import QtQuick
import Quickshell
import Quickshell.Wayland
import "components/PanelStyle.js" as Style
import "OsdPlacement.js" as Placement

// Platform PanelWindow metadata is not exported by Quickshell 0.3.1.
// qmllint disable uncreatable-type unqualified unresolved-type
PanelWindow {
    id: root

    required property var presentation
    property string surfaceNamespace: "harmony-osd"
    // QsWindow forwards native fractional DPR and notifies when it changes.
    readonly property real sizeScale: Style.osdSizeScale * Placement.sizeBoost(root.devicePixelRatio, Style.osdReferenceScale, Style.osdMaxSizeBoost)

    // Mapping can notify QsWindow.screen. Read the stable output from the
    // presentation instead of re-entering the visibility binding.
    visible: presentation.selected && presentation.mapped && presentation.screen !== null && presentation.screen.width > 0 && presentation.screen.height > 0
    // Native geometry is integral; keep fractional paint centered without clipping.
    implicitWidth: Math.ceil(Math.max(Style.osdWidth, Style.osdMutedWidth) * sizeScale) + 2 * Style.osdSurfacePadding
    implicitHeight: Math.ceil(Math.max(Style.osdHeight, Style.osdMutedHeight) * sizeScale) + 2 * Style.osdSurfacePadding
    color: "transparent"
    anchors.top: true
    margins.top: Placement.top(screen ? screen.height : 0, implicitHeight - 2 * Style.osdSurfacePadding) - Style.osdSurfacePadding
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    focusable: false
    // The host is recreated on opt-out changes; namespace is immutable once connected.
    WlrLayershell.namespace: surfaceNamespace
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // qmllint enable uncreatable-type unqualified unresolved-type
    OsdPresentation {
        sizeScale: root.sizeScale
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2
        snapshot: root.presentation.snapshot
        animationsEnabled: root.presentation.animationsEnabled
        presented: root.visible
    }

    mask: Region {}
}
