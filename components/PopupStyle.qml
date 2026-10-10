pragma Singleton
import QtQuick
import "PopupPalette.js" as PopupPalette
import "PanelStyle.js" as Style

QtObject {
    property var palette: PopupPalette.defaults()
    property bool roundedCorners: true
    readonly property real cornerScale: roundedCorners ? Style.popupCornerScale : 0
    // Container rounding must not change the approved slider/switch silhouettes.
    readonly property real continuousCornerScale: 0

    readonly property color foreground: palette.text.foreground
    readonly property color secondary: palette.text.secondary
    readonly property color disabledText: palette.text.disabled
    readonly property color error: palette.text.error
    readonly property color attention: palette.attention.color
    readonly property color priorityFill: palette.button.priority
    readonly property color priorityHover: palette.button.priorityHover
    readonly property color priorityPressed: palette.button.priorityPressed
    readonly property bool accentEnabled: palette.accent.enabled
    readonly property color activeBackground: accentEnabled ? palette.accent.color : foreground
    readonly property color activeForeground: accentEnabled ? palette.accent.foreground : Qt.darker(palette.surface.color, Style.osdSurfaceDarkening)
    // Interaction tints follow the validated live palette, not a second theme input.
    readonly property color hoverFill: accentEnabled ? Qt.tint(palette.button.normal, translucent(palette.accent.color, 0.10)) : palette.button.hover
    readonly property color selectedFill: accentEnabled ? Qt.tint(palette.button.normal, translucent(palette.accent.color, 0.15)) : palette.button.focus

    function modeBackground(active) {
        return active ? activeBackground : buttonFill;
    }

    function modeForeground(active) {
        return active ? activeForeground : foreground;
    }

    function translucent(color, opacity) {
        const base = Qt.color(color);
        return Qt.rgba(base.r, base.g, base.b, opacity);
    }

    function buttonColor(enabled, down, visualFocus, hovered, opacity, nestedCommand = false) {
        const button = palette.button;
        const base = Qt.color(!enabled ? button.disabled : down ? button.pressed : visualFocus ? button.focus : hovered ? hoverFill : button.normal);
        // Nested commands need separation from a card using the normal button tint.
        // Lift the whole enabled state sequence before applying the caller's alpha.
        return translucent(nestedCommand && enabled ? Qt.tint(base, Qt.rgba(1, 1, 1, 0.08)) : base, opacity);
    }

    function controlTrackColor(active, down, hovered) {
        // Continuous controls retain their neutral track palette.
        const button = palette.button;
        return Qt.tint(down ? button.pressed : hovered ? button.hover : button.normal, Qt.rgba(1, 1, 1, active ? Style.popupTrackOnTint : Style.popupTrackOffTint));
    }

    readonly property color popupSurface: translucent(palette.surface.color, palette.surface.opacity)
    readonly property color osdSurface: translucent(Qt.darker(palette.surface.color, Style.osdSurfaceDarkening), Style.osdSurfaceOpacity)
    readonly property color sessionSurface: translucent(palette.surface.color, Style.sessionSurfaceOpacity)
    readonly property color listFill: translucent(palette.list.color, palette.list.opacity)
    readonly property color popupEdge: translucent(palette.edge.color, palette.edge.opacity)
    readonly property color osdEdge: translucent(palette.edge.color, Style.launcherEdgeOpacity)
    readonly property color popupShadow: translucent(palette.shadow.color, palette.shadow.opacity)
    readonly property real buttonFillOpacity: palette.button.opacity
    readonly property color quietFocus: translucent(foreground, Style.popupQuietFocusOpacity)
    readonly property color quietHoverText: Qt.lighter(foreground, 255 / 224)
    readonly property color quietPressedText: Qt.lighter(foreground, 242 / 224)
    readonly property color buttonFill: buttonColor(true, false, false, false, buttonFillOpacity)
    readonly property color buttonHover: buttonColor(true, false, false, true, buttonFillOpacity)
    readonly property color buttonFocus: buttonColor(true, false, true, false, buttonFillOpacity)
    readonly property color buttonPressed: buttonColor(true, true, false, false, buttonFillOpacity)
    readonly property color disabledFill: buttonColor(false, false, false, false, buttonFillOpacity)
}
