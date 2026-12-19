import QtQuick
import "components/PanelStyle.js" as SharedStyle

QtObject {
    required property var palette
    // A light desktop preference swaps in Zenbones light ink and surface;
    // the pale border stays so the edge reads as a sheen, not a dark line.
    // Set by the runtime root from the desktop color scheme.
    property bool light: false
    readonly property var colors: light ? Object.assign({}, palette, {
        "base": SharedStyle.lightSurface,
        "text": "#5C6970",
        "selected-text": "#2C363C"
    }) : palette

    // Optional experiment. Keep the original muted highlight by default.
    property bool invertSelection: false
    // Launcher geometry remains independent of panel appearance settings.
    readonly property real cornerScale: 1
    readonly property real outerRadius: 8 * cornerScale
    readonly property real innerRadius: launcher ? 6 : 0

    required property bool launcher
    readonly property string technicalFontFamily: "Hack Nerd Font Mono"
    readonly property string fontFamily: launcher ? "Adwaita Sans" : technicalFontFamily
    readonly property int querySize: launcher ? 23 : 20
    readonly property int primarySize: launcher ? 16 : 18
    readonly property int glyphSize: 18
    readonly property int descriptionSize: 13
    readonly property int secondarySize: 12
    readonly property int hintSize: 11
    readonly property bool primaryBold: !launcher
    readonly property int searchHeight: 56
    readonly property int rowHeight: launcher ? 52 : 48
    readonly property int footerHeight: launcher ? 0 : 32
    readonly property int resultInset: 8
    readonly property int fileBoundaryPadding: 4
    readonly property int rowInset: 12
    readonly property int rowVerticalInset: launcher ? 4 : 6
    readonly property int detailSpacing: launcher ? 1 : 4
    readonly property int textInset: 20
    readonly property int iconSize: launcher ? 28 : 24
    readonly property int iconGap: launcher ? 16 : rowInset
    readonly property int badgeSize: 12
    readonly property int modeGlyphSize: launcher ? 20 : 24
    readonly property int thumbnailWidth: 96
    readonly property int thumbnailHeight: 40
    readonly property string emojiFontFamily: "Noto Color Emoji"
    readonly property int emojiSize: 32
    readonly property int emojiCellSize: 60
    readonly property int emojiCellInset: 4
    readonly property int listFadeSize: 20
    readonly property int mouseWheelStep: 84
    readonly property int labelInset: textInset + iconSize + iconGap
    readonly property color base: colors.base
    readonly property color surfaceBase: base
    readonly property color muted: colors.text
    readonly property color foreground: colors["selected-text"]
    readonly property real labelBrightness: 0.90
    readonly property real detailOpacity: launcher ? 0.88 : 1
    readonly property color inkForMatch: light ? "#000000" : "#ffffff"
    readonly property color primaryInk: launcher ? Qt.tint(muted, Qt.rgba(foreground.r, foreground.g, foreground.b, labelBrightness)) : muted
    readonly property color secondary: colors.text
    // Harmony's existing critical-battery/dictation red.
    readonly property color error: light ? "#A8334C" : "#de6e7c"
    readonly property color outline: colors.border
    readonly property color surface: Qt.rgba(surfaceBase.r, surfaceBase.g, surfaceBase.b, light ? SharedStyle.lightLauncherSurfaceOpacity : 0.75)
    // Light: a faint ink hairline; the surface's FloatShadow does the separating.
    readonly property color edge: light ? Qt.rgba(foreground.r, foreground.g, foreground.b, SharedStyle.lightHairlineOpacity) : Qt.rgba(outline.r, outline.g, outline.b, SharedStyle.launcherEdgeOpacity)
    readonly property color separator: Qt.rgba(outline.r, outline.g, outline.b, 0.10)
    readonly property color selectionInk: light ? "#000000" : "#ffffff"
    readonly property color listSelection: launcher ? Qt.rgba(selectionInk.r, selectionInk.g, selectionInk.b, 0.045) : selection
    readonly property color listPressedSelection: launcher ? Qt.rgba(selectionInk.r, selectionInk.g, selectionInk.b, 0.095) : pressedSelection
    readonly property color listSelectionOutline: Qt.rgba(selectionInk.r, selectionInk.g, selectionInk.b, 0.12)
    readonly property color selection: invertSelection ? foreground : Qt.rgba(muted.r, muted.g, muted.b, launcher ? 0.16 : 0.07)
    readonly property color pressedSelection: Qt.rgba(muted.r, muted.g, muted.b, launcher ? 0.21 : 0.12)
    readonly property color selectionText: invertSelection ? base : foreground
    readonly property color selectionSecondary: invertSelection ? Qt.tint(base, Qt.rgba(foreground.r, foreground.g, foreground.b, 0.20)) : secondary
}
