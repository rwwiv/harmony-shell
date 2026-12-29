pragma Singleton
import QtQuick
import "PopupPalette.js" as PopupPalette
import "PanelStyle.js" as Style

QtObject {
    property var palette: PopupPalette.defaults()
    property bool roundedCorners: true
    readonly property FontMetrics systemFont: FontMetrics {}
    property string fontFamily: systemFont.font.family
    property string monospaceFontFamily: Style.monospaceFontFamily
    readonly property real cornerScale: roundedCorners ? Style.popupCornerScale : 0
    // Container rounding must not change the approved slider/switch silhouettes.
    readonly property real continuousCornerScale: 0

    // Light palettes put dark text on light surfaces; tints and emphasis
    // then move toward black instead of white.
    readonly property bool light: palette.mode === "light"
    readonly property color ink: light ? "#000000" : "#ffffff"
    function inkTint(amount) {
        return Qt.rgba(ink.r, ink.g, ink.b, amount);
    }
    function tinted(color, amount) {
        return Qt.tint(color, inkTint(amount));
    }
    // A step further from the surface: lighter on dark, darker on light.
    function emphasize(color, factor) {
        return light ? Qt.darker(color, factor) : Qt.lighter(color, factor);
    }
    readonly property color buttonEdge: inkTint(light ? 0.12 : 0.16)
    // Bar: light text over a dark scrim, or dark text over a light one.
    readonly property color barForeground: light ? "#2C363C" : "#e0e0e0"
    readonly property color barHoverForeground: light ? "#000000" : "#ffffff"
    readonly property color barDisabledForeground: light ? "#8E979C" : "#888888"
    // Open or active modules invert: a foreground-colored disc with surface ink.
    readonly property color barActiveFill: barForeground
    readonly property color barActiveFillHover: light ? "#1F272B" : "#f2f2f2"
    readonly property color barActiveForeground: light ? "#F0EDEC" : "#4a4a4a"
    readonly property color barSurface: light ? translucent(Style.lightSurface, Style.barLightSurfaceOpacity) : Qt.rgba(28 / 255, 25 / 255, 23 / 255, 0.5)
    readonly property bool barShadowEnabled: !light
    function barTint(amount) {
        return Qt.rgba(barForeground.r, barForeground.g, barForeground.b, amount);
    }
    readonly property color focusRingColor: light ? Qt.rgba(44 / 255, 54 / 255, 60 / 255, 0.78) : Style.focusRingColor
    readonly property color osdCmdFill: light ? inkTint(0.07) : Style.osdCmdFill
    readonly property color osdCmdFillHi: light ? inkTint(0.11) : Style.osdCmdFillHi
    readonly property color foreground: palette.text.foreground
    readonly property color secondary: palette.text.secondary
    readonly property color disabledText: palette.text.disabled
    readonly property color error: palette.text.error
    readonly property color attention: palette.attention.color
    readonly property color priorityFill: palette.button.priority
    readonly property color priorityHover: palette.button.priorityHover
    readonly property color priorityPressed: palette.button.priorityPressed
    readonly property color activeBackground: palette.accent.color
    readonly property color activeForeground: palette.accent.foreground
    readonly property color accentInk: palette.accent.ink ?? activeBackground
    readonly property color accentInkForeground: palette.accent.inkForeground ?? activeForeground
    // Interaction stays neutral; accent marks On, never hover or selection.
    readonly property color hoverFill: palette.button.hover
    readonly property color selectedFill: palette.button.focus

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
        return translucent(nestedCommand && enabled ? tinted(base, 0.08) : base, opacity);
    }

    function controlTrackColor(active, down, hovered) {
        // Continuous controls retain their neutral track palette.
        const button = palette.button;
        return tinted(down ? button.pressed : hovered ? button.hover : button.normal, active ? Style.popupTrackOnTint : Style.popupTrackOffTint);
    }

    readonly property color popupSurface: translucent(palette.surface.color, palette.surface.opacity)
    readonly property color smallPopupSurface: translucent(palette.surface.color, 0.99)
    readonly property color nestedMenuSurface: translucent(tinted(palette.surface.color, light ? 0.05 : 0.025), 0.99)
    readonly property color nestedMenuEdge: inkTint(light ? 0.20 : 0.24)
    // OSDs sit a step darker than popups; on light, only a touch.
    readonly property real osdDarkening: light ? 1.03 : Style.osdSurfaceDarkening
    readonly property color osdSurface: translucent(Qt.darker(palette.surface.color, osdDarkening), Style.osdSurfaceOpacity)
    readonly property color osdFeedbackSurface: translucent(light ? Style.osdLightTint : osdSurface, Style.osdFeedbackOpacity)
    readonly property color notificationSurface: light ? translucent(osdSurface, 0.90) : osdSurface
    readonly property color osdSolid: translucent(Qt.darker(palette.surface.color, osdDarkening), 1)
    readonly property color sessionSurface: translucent(palette.surface.color, Style.sessionSurfaceOpacity)
    readonly property color listFill: translucent(palette.list.color, palette.list.opacity)
    readonly property color popupEdge: translucent(palette.edge.color, palette.edge.opacity)
    // Floating surface outlines: pale on dark; on light, a faint ink hairline
    // beside floatShadow, which does most of the separating.
    readonly property color osdEdge: light ? translucent(palette.text.foreground, Style.lightHairlineOpacity) : translucent(Style.outline, Style.launcherEdgeOpacity)
    readonly property color floatShadow: light ? translucent(palette.text.foreground, Style.lightShadowOpacity) : "transparent"
    readonly property color surfaceEdge: light ? translucent(Style.outline, Style.lightSurfaceEdgeOpacity) : popupEdge
    readonly property color popupShadow: translucent(palette.shadow.color, palette.shadow.opacity)
    readonly property real buttonFillOpacity: palette.button.opacity
    readonly property color quietFocus: translucent(foreground, Style.popupQuietFocusOpacity)
    readonly property color quietHoverText: emphasize(foreground, 255 / 224)
    readonly property color quietPressedText: emphasize(foreground, 242 / 224)
    readonly property color buttonFill: buttonColor(true, false, false, false, buttonFillOpacity)
    readonly property color buttonHover: buttonColor(true, false, false, true, buttonFillOpacity)
    readonly property color buttonFocus: buttonColor(true, false, true, false, buttonFillOpacity)
    readonly property color buttonPressed: buttonColor(true, true, false, false, buttonFillOpacity)
    readonly property color disabledFill: buttonColor(false, false, false, false, buttonFillOpacity)
}
