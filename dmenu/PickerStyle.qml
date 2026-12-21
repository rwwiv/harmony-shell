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
    readonly property real innerRadius: launcher ? 7 : 0
    readonly property int searchRadius: 17
    readonly property int resultsRadius: 13
    readonly property int resultsGap: launcher ? 7 : 0
    readonly property int paneInset: launcher ? 10 : 0
    readonly property int selectionInset: launcher ? 6 : 0

    required property bool launcher
    readonly property string technicalFontFamily: "Hack Nerd Font Mono"
    readonly property string queryFontFamily: launcher ? launcherFontFamily : technicalFontFamily
    readonly property string launcherFontFamily: Qt.fontFamilies().some(family => family === "Nimbus Sans"
        || family.startsWith("Nimbus Sans [")) ? "Nimbus Sans" : "Adwaita Sans"
    readonly property int querySize: launcher ? 25 : 20
    readonly property int primarySize: 18
    readonly property int glyphSize: 18
    readonly property int secondarySize: 12
    readonly property int hintSize: 11
    readonly property int searchHeight: launcher ? 58 : 56
    readonly property int rowHeight: 48
    readonly property int footerHeight: launcher ? 0 : 32
    readonly property int resultInset: launcher ? 6 : 8
    readonly property int fileBoundaryPadding: 4
    readonly property int rowInset: launcher ? 16 : 12
    readonly property int rowVerticalInset: launcher ? 2 : 6
    readonly property int detailSpacing: 4
    readonly property int textInset: 20
    readonly property int iconSize: 24
    readonly property int iconGap: launcher ? 12 : rowInset
    readonly property int searchIconInset: launcher ? 14 : textInset
    readonly property int searchIconSize: launcher ? 22 : iconSize
    readonly property int searchIconGap: launcher ? 9 : iconGap
    readonly property int badgeSize: 12
    readonly property int modeGlyphSize: launcher ? 20 : 24
    readonly property int thumbnailWidth: 96
    readonly property int thumbnailHeight: 40
    readonly property string emojiFontFamily: "Noto Color Emoji"
    readonly property int emojiSize: 32
    readonly property int emojiCellSize: 60
    readonly property int emojiCellInset: 4
    readonly property int listFadeSize: 20
    readonly property int mouseWheelStep: launcher ? 96 : 84
    readonly property real touchpadScrollScale: launcher ? 4 : 3.5
    readonly property int labelInset: searchIconInset + searchIconSize + searchIconGap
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
    property bool selectionGlass: true
    readonly property color glassSelectionTint: Qt.rgba(1, 1, 1, 0.085)
    readonly property color glassPressedTint: Qt.rgba(1, 1, 1, 0.135)
    readonly property color listSelectionInk: light ? "#000000" : "#ffffff"
    readonly property real listSelectionOpacity: 0.045
    readonly property color listSelection: launcher ? Qt.rgba(listSelectionInk.r, listSelectionInk.g, listSelectionInk.b, listSelectionOpacity) : selection
    readonly property color listPressedSelection: launcher ? Qt.rgba(listSelectionInk.r, listSelectionInk.g, listSelectionInk.b, listSelectionOpacity + 0.05) : pressedSelection
    readonly property color selection: invertSelection ? foreground : Qt.rgba(muted.r, muted.g, muted.b, launcher ? 0.16 : 0.07)
    readonly property color pressedSelection: Qt.rgba(muted.r, muted.g, muted.b, launcher ? 0.21 : 0.12)
    readonly property color selectionText: invertSelection ? base : foreground
    readonly property color selectionSecondary: invertSelection ? Qt.tint(base, Qt.rgba(foreground.r, foreground.g, foreground.b, 0.20)) : secondary
}
