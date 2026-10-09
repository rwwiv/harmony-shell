import QtQuick
import "components/PanelStyle.js" as SharedStyle

QtObject {
    required property var palette

    // Optional experiment. Keep the original muted highlight by default.
    property bool invertSelection: false
    // Launcher surfaces stay rounded independently of panel appearance settings.
    readonly property real cornerScale: 1
    readonly property real outerRadius: SharedStyle.popupOuterRadius * cornerScale
    readonly property real innerRadius: SharedStyle.popupInnerRadius * cornerScale

    readonly property string fontFamily: "Hack Nerd Font Mono"
    readonly property string technicalFontFamily: fontFamily
    readonly property int querySize: 20
    readonly property int primarySize: 18
    readonly property int secondarySize: 12
    readonly property int hintSize: 11
    readonly property bool primaryBold: true
    readonly property int searchHeight: 56
    readonly property int rowHeight: 48
    readonly property int footerHeight: 32
    readonly property int resultInset: 8
    readonly property int rowInset: 12
    readonly property int rowVerticalInset: 6
    readonly property int detailSpacing: 4
    readonly property int textInset: 20
    readonly property int iconSize: 24
    readonly property int listFadeSize: 20
    readonly property int mouseWheelStep: 84
    readonly property int mouseWheelAnimationDuration: 220
    readonly property int labelInset: textInset + iconSize + rowInset
    readonly property color base: palette.base
    readonly property color surfaceBase: base
    readonly property color muted: palette.text
    readonly property color foreground: palette["selected-text"]
    readonly property color secondary: palette.text
    // Harmony's existing critical-battery/dictation red.
    readonly property color error: "#de6e7c"
    readonly property color outline: palette.border
    readonly property color surface: Qt.rgba(surfaceBase.r, surfaceBase.g, surfaceBase.b, 0.75)
    readonly property color edge: Qt.rgba(outline.r, outline.g, outline.b, SharedStyle.launcherEdgeOpacity)
    readonly property color separator: Qt.rgba(outline.r, outline.g, outline.b, 0.10)
    readonly property color selection: invertSelection ? foreground : Qt.rgba(muted.r, muted.g, muted.b, 0.07)
    readonly property color pressedSelection: Qt.rgba(muted.r, muted.g, muted.b, 0.12)
    readonly property color selectionText: invertSelection ? base : foreground
    readonly property color selectionSecondary: invertSelection ? Qt.tint(base, Qt.rgba(foreground.r, foreground.g, foreground.b, 0.20)) : secondary
}
