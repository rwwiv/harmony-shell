import "../components/PanelStyle.js" as Tokens
import "../components/PopupPalette.js" as AuthPalette
import QtQuick

QtObject {
    // Content geometry, independent of Qt's render DPR. Supplied per output.
    property real sizeScale: 1
    readonly property real footerSizeBoost: 1.2
    function px(value) {
        return value * sizeScale;
    }

    property bool light: false
    property bool overWallpaper: false
    // Preview-only switch, independent of desktop runtime settings.
    property bool motionEnabled: true
    property int markSize: 64
    property int fieldWidth: 264
    // Keep the writable study knobs in authored units.
    readonly property real scaledMarkSize: px(markSize)
    readonly property real scaledFieldWidth: px(fieldWidth)
    readonly property real scaledCompositionOffset: px(compositionOffset)
    readonly property real scaledCredentialGap: px(credentialGap)
    readonly property var palette: light ? AuthPalette.light(AuthPalette.defaults()) : AuthPalette.defaults()
    readonly property color background: light ? Tokens.lightSurface : "#100e0d"
    readonly property color surface: light ? "#E9E4E1" : "#24211e"
    readonly property color field: palette.button.normal
    readonly property color credentialField: overWallpaper ? "#80282624" : light ? field : "#282624"
    readonly property color hover: overWallpaper ? "#993e3b37" : palette.button.hover
    readonly property color pressed: overWallpaper ? "#bf48443f" : palette.button.pressed
    readonly property color foreground: overWallpaper ? "#eef0ed" : palette.text.foreground
    readonly property color secondary: overWallpaper ? "#d2d6cf" : palette.text.secondary
    readonly property color disabled: palette.text.disabled
    readonly property color error: palette.text.error
    readonly property color edge: light ? Qt.rgba(44 / 255, 54 / 255, 60 / 255, 0.14) : Qt.rgba(180 / 255, 189 / 255, 195 / 255, 0.14)
    readonly property color focus: light ? Qt.rgba(44 / 255, 54 / 255, 60 / 255, 0.78) : Qt.rgba(238 / 255, 241 / 255, 238 / 255, 0.78)
    readonly property real contentSize: px(Tokens.contentSize)
    readonly property real quietSize: px(Tokens.quietSize)
    readonly property real subjectSize: px(Tokens.identitySize)
    readonly property real statusSize: px(17)
    // Halfway between centering the complete phrase and excluding the ellipsis.
    readonly property real statusEllipsisOffsetRatio: 0.25
    readonly property real startupDotSize: px(8)
    readonly property real startupDotGap: px(8)
    readonly property real activityDotSize: px(6)
    readonly property real activityDotGap: px(6)
    readonly property real inlineDotSize: px(3)
    readonly property real inlineDotGap: px(4)
    readonly property real activityTopInset: px(4)
    // Harmony's existing transcription opacity loop, scoped to this study.
    readonly property int activityFadeDuration: 300
    readonly property int activityStagger: 120
    readonly property real activityLineWidth: px(96)
    readonly property real activityLineHeight: px(3)
    readonly property real activitySegmentWidth: px(32)
    readonly property int activityLineDuration: 1400
    readonly property real fieldHeight: px(Tokens.controlHeight)
    property int compositionOffset: 0
    // Artwork bottom to the nominal input-slot top.
    property int credentialGap: Tokens.spaceGroup
    readonly property real spaceAttached: px(Tokens.spaceAttached)
    readonly property real spaceRelated: px(Tokens.spaceRelated)
    readonly property real spaceGroup: px(Tokens.spaceGroup)
    readonly property real corner: px(Tokens.popupPrimaryRadius)
    readonly property real frameCorner: px(Tokens.trayPopoverRadius)
    readonly property real focusWidth: px(2)
    readonly property int stateDuration: Tokens.stateMotionDuration
    readonly property int shiftDuration: Tokens.shiftMotionDuration
    readonly property int positionMotionWindow: Tokens.shiftMotionDuration * 2
    readonly property int hoverDuration: Tokens.hoverMotionDuration
    readonly property int pendingDelay: Tokens.pendingDelay
    readonly property int tooltipDelay: Tokens.tooltipDelay
}
