import QtQuick
import "components/PanelStyle.js" as Style

// Paint only. Hyprland fades the complete, stationary Overlay.
Item {
    id: root

    property var snapshot: ({
            kind: "output",
            level: -1,
            muted: false,
            text: ""
        })

    property real sizeScale: Style.osdSizeScale
    property bool animationsEnabled: true
    property bool presented: true

    // Match the padded native viewport; keep the fractional frame clear of its clip.
    width: Math.ceil(Math.max(Style.osdWidth, Style.osdMutedWidth) * sizeScale) + 2 * Style.osdSurfacePadding
    height: Math.ceil(Math.max(Style.osdHeight, Style.osdMutedHeight) * sizeScale) + 2 * Style.osdSurfacePadding
    clip: true

    OsdView {
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2
        sizeScale: root.sizeScale
        snapshot: root.snapshot
        animationsEnabled: root.animationsEnabled
        presented: root.presented
    }
}
