import QtQuick
import "components/PanelStyle.js" as SharedStyle

QtObject {
    required property var palette
    property bool light: false
    readonly property var colors: light ? Object.assign({}, palette, {
        "base": SharedStyle.lightSurface,
        "text": "#5C6970",
        "selected-text": "#2C363C"
    }) : palette

    // Optional experiment. Keep the original muted highlight by default.
    property bool invertSelection: false
    property real disclosureProgress: 0
    // Launcher geometry remains independent of panel appearance settings.
    readonly property real cornerScale: 1
    readonly property real outerRadius: (launcher ? 25 - 5 * disclosureProgress : 8) * cornerScale
    readonly property real innerRadius: launcher ? outerRadius * 0.65 : 0
    readonly property int selectionInset: launcher ? 8 : 0

    required property bool launcher
    required property string technicalFontFamily
    readonly property string actionFontFamily: launcher ? launcherFontFamily : technicalFontFamily
    required property string launcherFontFamily
    readonly property int querySize: launcher ? 21 : 20
    readonly property int primarySize: launcher ? 17 : 18
    readonly property int glyphSize: launcher ? 19 : 18
    readonly property int secondarySize: launcher ? 13 : 12
    readonly property int hintSize: launcher ? 12 : 11
    readonly property int emptyStatusSize: launcher ? 16 : 15
    readonly property int searchHeight: launcher ? 50 : 56
    readonly property int rowHeight: 48
    readonly property int footerHeight: launcher ? 0 : 32
    readonly property int resultInset: launcher ? 6 : 8
    readonly property int fileBoundaryPadding: 4
    readonly property int rowInset: launcher ? searchIconInset : 12
    readonly property int rowVerticalInset: launcher ? 2 : 6
    readonly property int detailSpacing: 4
    readonly property int textInset: launcher ? 21 : 20
    readonly property int iconSize: launcher ? 21 : 24
    readonly property int iconGap: launcher ? 13 : rowInset
    readonly property int searchIconInset: launcher ? 17 : textInset
    readonly property int searchIconSize: iconSize
    readonly property int searchIconGap: iconGap
    readonly property int badgeSize: launcher ? 13 : 12
    readonly property int searchIconInkSize: launcher ? 19 : 18
    readonly property int thumbnailWidth: launcher ? 101 : 96
    readonly property int thumbnailHeight: launcher ? 42 : 40
    readonly property string emojiFontFamily: "Noto Color Emoji"
    readonly property int emojiSize: launcher ? 34 : 32
    readonly property int emojiCellSize: launcher ? 63 : 60
    readonly property int emojiCellInset: 4
    readonly property int listFadeSize: launcher ? 21 : 20
    readonly property int appFileFadeSize: 32
    readonly property int mouseWheelStep: launcher ? 96 : 84
    readonly property real touchpadScrollScale: launcher ? 4 : 3.5
    readonly property int labelInset: searchIconInset + searchIconSize + searchIconGap
    readonly property color base: colors.base
    readonly property color muted: colors.text
    readonly property color foreground: colors["selected-text"]
    readonly property color primaryInk: launcher ? Qt.tint(muted, Qt.rgba(foreground.r, foreground.g, foreground.b, 0.90)) : muted
    readonly property color secondary: colors.text
    readonly property color actionInk: launcher && !invertSelection ? secondary : selectionText
    readonly property color keycapFill: Qt.rgba(1, 1, 1, light ? 0.10 : 0.07)
    readonly property color keycapEdge: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.31)
    readonly property color selectionRim: {
        const ink = launcher ? (light ? muted : outline) : foreground;
        return Qt.rgba(ink.r, ink.g, ink.b, launcher ? 0.17 : 0.20);
    }
    // Harmony's existing critical-battery/dictation red.
    readonly property color error: light ? "#A8334C" : "#de6e7c"
    readonly property color outline: colors.border
    readonly property color surface: Qt.rgba(base.r, base.g, base.b, light ? SharedStyle.lightLauncherSurfaceOpacity : 0.75)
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
