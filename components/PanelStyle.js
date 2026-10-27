.pragma library

// Bar optical spacing is independent of popup spacing.
var barIconGap = 22;
// Right-hand system row trial: stable icon centers, independent of current ink.
var barIconCenterPitch = 38;
// Dense Harmony outlines balance adjacent 14px silhouettes; header sizing is separate.
var barHarmonyInkHeight = 14;
// The bar's glyph box: every tray app's art draws in it.
var trayArtSize = 16;
var barBatteryLabelGap = 6;
var barCornerGap = 8;
// Shared inset for both bar groups; the native host stays edge-to-edge.
var panelEdgeInset = 12;
// Historical OSD height/content shaping; keep independent of uniform sizing.
var osdScale = 1.1;
// Manual uniform sizing, multiplied by the OSD host's bounded display-scale boost.
var osdSizeScale = 1.0;
var osdReferenceScale = 2.0;
// Set to 1.0 for fixed logical sizing at every display scale.
var osdMaxSizeBoost = 1.25;
// Reference geometry before the uniform size adjustment.
var osdWidth = 300;
var osdHeight = 40 * osdScale;
var osdMutedWidth = 70;
var osdMutedHeight = osdHeight * 1.18;
var osdMutedIconScale = 1.3;
var osdMorphDuration = 240; // m.morph, protected OSD silhouette
// Both Custom microphone states sit slightly below the 22px OSD canvas center.
var osdMicrophoneOpticalLift = 0.4;
// Transparent native-host clearance, matching dmenu's 24px outer padding.
var osdSurfacePadding = 24;
// Base radius, gated by the consumer's live PopupStyle.roundedCorners setting.
var osdCornerRadius = 8;
// OSD shares the launcher's fine edge, independently of popup edge opacity.
var osdBorderWidth = 1;
var launcherEdgeOpacity = 0.10;
// Match dmenu/PickerStyle.qml independently of the live popover opacity.
var osdSurfaceOpacity = 0.75;
// Remove the default base lift of 1.18, including live palette overrides.
var osdSurfaceDarkening = 1.18;
// Centered Session card keeps its own alpha while sharing live popup RGB.
var sessionSurfaceOpacity = 1;
// Workspace selection: "fade", "slide", or "none". Unknown values disable motion.
var workspaceAnimation = "fade";
var workspaceAnimationDuration = 80; // m.workspace, configurable
// Decorative motion only. Action deadlines and scroll momentum are independent.
var popupMotionDuration = 100; // m.enter
var notificationEnterDuration = 200; // m.newsEnter, right-edge slide only
var notificationExitDuration = 200; // m.newsExit, timeout/dismiss right-edge slide
var notificationExtraInset = 12; // Separate news from ordinary window edges.
var contentMotionDuration = 120; // m.content
var popupMotionOffset = 4; // m.travel, paint only
var disclosureMotionDuration = 180; // m.disclosure
var stateMotionDuration = 120; // m.state
var hoverMotionDuration = 80; // m.hover
var pressMotionDuration = 40; // m.press
var settleMotionDuration = 180; // m.settle
// Voxtype's standalone HarmonyStrip.qml keeps synchronized m.shift and m.loop copies.
// Timing that is not motion (presence and holds); the opt-out never shortens it.
var pendingDelay = 200; // t.pendingDelay
var waitingDotSize = 2.4;
var waitingDotGap = 2.4;
var tooltipDelay = 750; // t.tooltip
var tooltipGap = 6;
var scrollIndicatorHold = 450; // t.scrollHold
// Explicit technical/icon opt-in. UI text inherits the application font.
var monospaceFontFamily = "Dank Mono";
var headingSize = 16;
var primarySize = 15;
var secondarySize = 13;
// Text jobs; legacy headingSize retains the popup header's meaning.
var identitySize = 18;
var contentSize = 15;
var quietSize = 13;
var groupHeadingSize = 13;
var groupHeadingWeight = 600;
var contentWeight = 400;
var quietWeight = 400;
var popupWidth = 360;
var contentWidth = 328;
var outerInset = 16;
var innerInset = 12;
var spacing = 12;
var compactSpacing = 8;
var smallSpacing = 4;
// Tray density follows the app art box, independently of the protected OSDs.
var trayTileMargin = smallSpacing;
var trayTileSize = trayArtSize + 2 * trayTileMargin;
var trayCellPitch = trayTileSize + compactSpacing;
var trayFramePadding = smallSpacing;
var trayTileShade = 1.25;
var trayTileHoverTint = 0.06;
var trayDotOffset = 1;
var trayPopoverRadius = 16;
var osdCmdFill = Qt.rgba(224 / 255, 224 / 255, 224 / 255, 0.14);
var osdCmdFillHi = Qt.rgba(224 / 255, 224 / 255, 224 / 255, 0.20);
// Relationships; divided is the gap on each side of the divider.
var spaceAttached = 4;
var spaceRelated = 8;
var spaceGroup = 16;
var spaceDivided = 16;
var controlHeight = 40;
// Reviewed popup roles. Legacy rows and bar/OSD geometry stay independent.
var popupCommandHeight = 40;
var popupCommandInset = 12;
var popupCommandVerticalInset = 6;
// Approved compact details and purpose-specific study roles, not global radii.
var popupDetailTargetHeight = 32;
// Capture's concentric command circles, independent of the tray's art sizing.
var osdCommandSize = popupDetailTargetHeight * osdScale;
var osdCommandInset = (osdHeight - osdCommandSize) / 2;
var osdCommandGlyphSize = 22 * osdScale;
var popupDetailPaintHeight = 28;
var popupDetailRadius = 14;
var popupDetailInset = 10;
var popupDetailTextSize = 13;
var popupModeHeight = 44;
var popupPrimaryRadius = 6;
var popupDisclosureSpacing = 12;
var popupFooterSpacing = 16;
var popupDeviceHeight = 44;
var popupListMaximumHeight = 352;
var popupListReadingSize = 16;
// Calendar reserves its footer independently of the current observations.
var calendarContentHeight = 680;
var calendarCellHeight = 36;
var calendarWeekdayHeight = 18;
var calendarChipWidth = 36;
var calendarChipHeight = 28;
var calendarChipRadius = 4;
var calendarDotSize = 4;
var calendarDotBottom = 6;
var calendarTodayInset = 2;
var calendarHeadingHeight = 36;
var calendarEventHeight = 41;
var calendarTimeGap = 2;
var calendarAgendaMinimum = calendarHeadingHeight + calendarEventHeight;
var calendarFreezeMargin = 16;
var popupCompactHeaderIconSize = 26;
var popupCompactHeaderIconSlot = 26;
var popupCompactHeaderIconHeight = 32;
var popupCompactHeaderTextSize = 18;
var popupTrailingActionWidth = 32;
var popupEllipsisInkInset = 14;
var popupChevronInkInset = 13;
var popupMenuIdentityLaneWidth = 24;
var popupFeedbackClearance = 2;
var popupCompactHeaderBodySpacing = 6;
var popupInventoryHeaderBodySpacing = 16;
var sessionOuterInset = 20;
var sessionCommandHeight = popupCommandHeight;
var sessionPrimaryCommandHeight = popupCommandHeight;
// Quiet feedback uses frame margins without moving visible content.
var popupQuietFeedbackOutset = 12;
// Legacy inset remains available to independent consumers.
var popupQuietPaintInsetX = 6;
var popupQuietPaintInsetY = 4;
var popupQuietFocusOpacity = 0.03;
// Crisp state layers by default; background-only blur remains an experimental opt-in.
var popupQuietBlurEnabled = false;
var popupQuietBlurStrength = 1;
var popupQuietBlurMax = 2;
var popupSectionInset = 12;
var popupSectionSpacing = 12;
var popupGroupSpacing = 16;
var popupActionSpacing = 20;
var popupTaskSpacing = 24;
var popupTabMinWidth = 96;
var popupTabIndicatorHeight = 2;
var popupSectionTint = 0.06;
var popupCornerScale = 1;
var popupOuterRadius = 8;
var popupInnerRadius = 4;
var popupTitleSize = 18;
var popupTitleIconSize = 50;
var popupTitleIconWidth = 48;
var popupTitleIconHeight = 44;
var popupTitleIconGap = 12;
// Native 1× normal hold-plug/title reference. Independent of canvas spacing.
var popupHeaderOpticalGap = 13;
var popupTitleSubtitleGap = 2;
var popupSwitchTarget = 44;
var popupThumbWidth = 18;
var popupThumbHeight = 14;
var popupTrackOffTint = 0.12;
var popupTrackOnTint = 0.30;
var popupSliderTrackHeight = 4;
var appLabelHeight = 32;
var appRowHeight = 72;
var utilitySize = 14;
var borderWidth = 0;
var radius = 0;
var foreground = "#e0e0e0";
var recordingIndicator = "#a55555";
var recordingIndicatorHover = "#d87575";
var secondary = "#aaaaaa";
var disabledText = "#888888";
var surface = "#1c1917";
// Current Zenbones Walker palette, without introducing a theme reader/service.
// Keep surface opaque: inverse toggles and selected calendar labels use it as ink.
var muted = Qt.color("#888f94");
var outline = Qt.color("#b4bdc3");
var popupBase = Qt.lighter(Qt.color(surface), 1.18);
var popupSurfaceOpacity = 0.96;
var popupSurface = Qt.rgba(popupBase.r, popupBase.g, popupBase.b, popupSurfaceOpacity);
var popupEdge = Qt.rgba(outline.r, outline.g, outline.b, 0.10);
var popupShadowPadding = 8;
var popupShadow = Qt.rgba(0, 0, 0, 0.10);
var buttonFillOpacity = 1;
var buttonEdge = Qt.rgba(1, 1, 1, 0.08);
var buttonBase = Qt.color("#34312d");
var listFill = Qt.rgba(buttonBase.r, buttonBase.g, buttonBase.b, 0.60);
var buttonHoverBase = Qt.color("#403c37");
var buttonPressedBase = Qt.color("#292725");
var buttonFocusBase = Qt.color("#48423b");
var buttonDisabledBase = Qt.color("#292725");
function buttonColor(enabled, down, visualFocus, hovered, opacity) {
    var fill = !enabled ? buttonDisabledBase : down ? buttonPressedBase : visualFocus ? buttonFocusBase : hovered ? buttonHoverBase : buttonBase;
    return Qt.rgba(fill.r, fill.g, fill.b, opacity);
}
var buttonFill = buttonColor(true, false, false, false, buttonFillOpacity);
var buttonHover = buttonColor(true, false, false, true, buttonFillOpacity);
var buttonPressed = buttonColor(true, true, false, false, buttonFillOpacity);
var buttonFocus = buttonColor(true, false, true, false, buttonFillOpacity);
var focusRingColor = Qt.rgba(238 / 255, 241 / 255, 238 / 255, 0.78);
var focusRingWidth = 2;
var focusRingOffset = 2;
var focusRingInset = 1;
var disabledFill = buttonColor(false, false, false, false, buttonFillOpacity);
var scrollBarWidth = 8;
// Scroll-edge ramp. 16 keeps the centre line of the shortest scrolling row (36)
// clear of it; the launcher keeps its own 20 in dmenu/PickerStyle.qml (rule 16).
var scrollEdgeFadeSize = 16;
// Item-only choice menus share a bounded viewport: the three-row cap plus a
// half-row peek of the next row when more rows exist (a select never fades, rule 16).
var popupChoiceRowHeight = 36;
var popupChoiceVisibleRows = 3.5;
var popupChoiceHoverOpacity = 0.12;
var popupChoiceSelectedOpacity = 0.30;
var popupChoiceFocusOpacity = 0.24;
