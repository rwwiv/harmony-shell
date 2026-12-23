import QtQuick
import "components/PanelStyle.js" as SharedStyle
import "components/PopupPalette.js" as PopupPalette

QtObject {
    required property var palette
    // Keep the launcher's theme base and edge, with Harmony's neutral text roles.
    property bool light: false
    readonly property var neutral: launcher ? PopupPalette.resolve(PopupPalette.defaults(), light, null) : null
    readonly property var colors: light ? Object.assign({}, palette, {
        "base": SharedStyle.lightSurface,
        "text": "#5C6970",
        "selected-text": "#2C363C"
    }) : palette

    // Optional experiment. Keep the original muted highlight by default.
    property bool invertSelection: false
    // Launcher geometry remains independent of panel appearance settings.
    readonly property real cornerScale: 1
    property bool joined: false
    readonly property bool seaGlass: launcher && !joined
    readonly property real outerRadius: (joined ? 13 : seaGlass ? 23 : 8) * cornerScale
    readonly property real innerRadius: joined ? 7 : seaGlass ? 13 : 0
    readonly property int paneInset: seaGlass ? 10 : 0
    readonly property int selectionInset: joined ? 6 : 0

    required property bool launcher
    readonly property string technicalFontFamily: "Hack Nerd Font Mono"
    readonly property string actionFontFamily: launcher ? launcherFontFamily : technicalFontFamily
    readonly property string launcherFontFamily: Qt.fontFamilies().some(family => family === "Nimbus Sans"
        || family.startsWith("Nimbus Sans [")) ? "Nimbus Sans" : "Adwaita Sans"
    readonly property int querySize: joined ? 20 : seaGlass ? 25 : 20
    readonly property int primarySize: 18
    readonly property int glyphSize: 18
    readonly property int secondarySize: 12
    readonly property int hintSize: 11
    readonly property int emptyStatusSize: 15
    readonly property int searchHeight: joined ? 48 : seaGlass ? 58 : 56
    readonly property int rowHeight: 48
    readonly property int footerHeight: launcher ? 0 : 32
    readonly property int resultInset: launcher ? 6 : 8
    readonly property int fileBoundaryPadding: 4
    readonly property int rowInset: launcher ? searchIconInset - paneInset : 12
    readonly property int rowVerticalInset: launcher ? 2 : 6
    readonly property int detailSpacing: 4
    readonly property int textInset: 20
    readonly property int iconSize: 24
    readonly property int iconGap: joined ? 12 : seaGlass ? 16 : rowInset
    readonly property int searchIconInset: joined ? 16 : seaGlass ? 24 : textInset
    readonly property int searchIconSize: iconSize
    readonly property int searchIconGap: iconGap
    readonly property int badgeSize: 12
    readonly property int searchIconInkSize: 18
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
    readonly property color foreground: seaGlass ? neutral.text.foreground : colors["selected-text"]
    readonly property color primaryInk: joined ? Qt.tint(muted, Qt.rgba(foreground.r, foreground.g, foreground.b, 0.90)) : seaGlass ? foreground : muted
    readonly property color secondary: seaGlass ? neutral.text.secondary : colors.text
    readonly property color actionInk: joined && !invertSelection ? secondary : selectionText
    readonly property color keycapFill: Qt.rgba(1, 1, 1, light ? 0.10 : 0.07)
    readonly property color keycapEdge: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.31)
    readonly property color selectionRim: {
        const ink = joined ? (light ? muted : outline) : foreground;
        return Qt.rgba(ink.r, ink.g, ink.b, joined ? 0.17 : 0.20);
    }
    // Harmony's existing critical-battery/dictation red.
    readonly property color error: light ? "#A8334C" : "#de6e7c"
    readonly property color outline: colors.border
    readonly property color surface: Qt.rgba(surfaceBase.r, surfaceBase.g, surfaceBase.b, light ? SharedStyle.lightLauncherSurfaceOpacity : 0.75)
    // Light: a faint ink hairline; the surface's FloatShadow does the separating.
    readonly property color edge: light ? Qt.rgba(foreground.r, foreground.g, foreground.b, SharedStyle.lightHairlineOpacity) : Qt.rgba(outline.r, outline.g, outline.b, SharedStyle.launcherEdgeOpacity)
    readonly property color separator: seaGlass && light ? Qt.rgba(foreground.r, foreground.g, foreground.b, 0.15) : Qt.rgba(outline.r, outline.g, outline.b, 0.10)
    property bool selectionGlass: true
    readonly property color glassSelectionTint: Qt.rgba(1, 1, 1, joined ? 0.085 : 0.12)
    readonly property color glassPressedTint: Qt.rgba(1, 1, 1, joined ? 0.135 : 0.17)
    readonly property color listSelectionInk: light ? "#000000" : "#ffffff"
    readonly property real listSelectionOpacity: joined ? 0.045 : 0.08
    readonly property color listSelection: launcher ? Qt.rgba(listSelectionInk.r, listSelectionInk.g, listSelectionInk.b, listSelectionOpacity) : selection
    readonly property color listPressedSelection: launcher ? Qt.rgba(listSelectionInk.r, listSelectionInk.g, listSelectionInk.b, listSelectionOpacity + 0.05) : pressedSelection
    readonly property color selection: invertSelection ? foreground : Qt.rgba(muted.r, muted.g, muted.b, launcher ? 0.16 : 0.07)
    readonly property color pressedSelection: Qt.rgba(muted.r, muted.g, muted.b, launcher ? 0.21 : 0.12)
    readonly property color selectionText: invertSelection ? base : foreground
    readonly property color selectionSecondary: invertSelection ? Qt.tint(base, Qt.rgba(foreground.r, foreground.g, foreground.b, 0.20)) : secondary
}
