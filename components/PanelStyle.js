.pragma library

// Bar optical spacing is independent of popup spacing.
var barIconGap = 22;
// Paint only: original 28px highlights scaled with the bar from 38px to 34px.
var barHighlightSize = 25;
// Workspace fill preserves the original 31:28 proportions at the same scale.
var barWorkspaceHighlightWidth = 28;
// Set false to restore square crops in both the bar and popup.
var nowPlayingPreserveArtwork = true;
// Now playing bar item: art height, gap to text, and the text's maximum width.
var barNowPlayingArt = 18;
var barNowPlayingExtendedMinWidth = 1920;
var barNowPlayingArtGap = 8;
var barNowPlayingTextWidth = 240;
// The title keeps at least this much before the artist is dropped.
var barNowPlayingMinTitle = 96;
// Now playing popup: content width, compact art size, switcher list width.
var nowPlayingWidth = 368;
var nowPlayingArtSize = 72;
var nowPlayingArtDecodeLimit = 1024;
var nowPlayingSwitcherWidth = 220;
var nowPlayingTransportHeight = 44;
// Ink gap between the now playing text and the clock.
var barNowPlayingClockGap = 16;
// Attached battery text needs less trailing padding than a glyph.
var barAfterBatteryTrim = 10;
// A trailing 和 sits this much closer to the corner dot than its slot implies.
var barControlsCornerTrim = 2;
// Right-hand system row trial: stable icon centers, independent of current ink.
var barIconCenterPitch = 38;
// Dense Harmony outlines balance adjacent 14px silhouettes; header sizing is separate.
var barHarmonyInkHeight = 14;
// The bar's glyph box: every tray app's art draws in it.
var trayArtSize = 16;
var barBatteryLabelGap = 6;
var barCornerGap = 8;
// Optional inset for both bar groups; the native host stays edge-to-edge.
var panelEdgeInset = 0;
// Fixed clearance for notification surfaces and history scroll affordances.
var notificationEdgeInset = 12;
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
// OSD shares the launcher's fine edge, independently of popup edge opacity.
var osdBorderWidth = 1;
var launcherEdgeOpacity = 0.10;
// Match dmenu/PickerStyle.qml independently of the live popover opacity.
var osdSurfaceOpacity = 0.75;
// Remove the default base lift of 1.18, including live palette overrides.
var osdSurfaceDarkening = 1.18;
// Light desktop preference: the bar's scrim turns light behind dark ink.
var barLightSurfaceOpacity = 0.6;
// Zenbones light background.
var lightSurface = "#F0EDEC";
// Light surfaces read heavier than dark ones at equal alpha; let more through.
var lightPopupSurfaceOpacity = 0.5;
var lightOsdSurfaceOpacity = 0.4;
// Hyprland skips blur at or below a layer's ignore_alpha (0.3 for harmony-launcher and
// harmony-panel-popover), so launcher and popup cards must stay above it.
var lightLauncherSurfaceOpacity = 0.45;
// Light floating surfaces (OSD, notifications, launcher): a faint ink hairline
// plus a crisp 1px ink lip beneath. No blur: Hyprland blurs the backdrop under
// any nonzero alpha on those layers (ignore_alpha = 0), so a soft shadow halos.
var lightHairlineOpacity = 0.08;
var lightShadowOpacity = 0.24;
var lightShadowBlur = 0;
var lightShadowOffset = 1;
var lightShadowSpread = 0;
var lightSurfaceEdgeOpacity = 0.10;
// Centered Session card keeps its own alpha while sharing live popup RGB.
var sessionSurfaceOpacity = 1;
// Workspace selection: "fade", "slide", or "none". Unknown values disable motion.
var workspaceAnimation = "fade";
var workspaceAnimationDuration = 80; // m.workspace, configurable
// Decorative motion only. Action deadlines and scroll momentum are independent.
var popupMotionDuration = 100; // m.enter
var notificationEnterDuration = 250; // m.newsEnter, right-edge slide only
var notificationOverflowRevealDuration = 180;
var notificationArrivalInterval = 200; // Minimum spacing; visible slides never overlap.
var notificationBrowseReturnDelay = 400;
var notificationExitDuration = 200; // m.newsExit, history swipe and screenshot preview slide
var screenshotFlashInDuration = 55; // m.captureFlash
var screenshotFlashOutDuration = 150; // m.captureFlash
var notificationExtraInset = 12; // Separate news from ordinary window edges.
var notificationCardWidth = 380; // Base width for live cards and history.
var contentMotionDuration = 120; // m.content
var popupMotionOffset = 4; // m.travel, paint only
// Bar popovers slide out from behind the bar.
// Attached to the bar; the panel then drops its top edge and upward shadow.
var popupBarGap = 0;
var popupSlideInDuration = 200;
var popupSlideOutDuration = 150;
var barSlideDuration = 150; // Fullscreen edge reveal, both directions.
// Opacity reaches 1 after 1/rate of the slide.
var popupSlideFadeRate = 2.5;
var disclosureMotionDuration = 180; // m.disclosure
var stateMotionDuration = 120; // m.state
var shiftMotionDuration = 140; // m.shift: phases driven by a process you started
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
var monospaceFontFamily = "JetBrainsMono Nerd Font";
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
// Footer controls already provide space below their label inside the target.
var popupFooterInset = spaceRelated;
var popupPrimaryRadius = 6;
var popupDisclosureSpacing = 12;
var popupDeviceHeight = 44;
// GNOME Shell submenu rhythm and Adwaita action-row geometry for the wireless study.
var wirelessFrameInset = 18;
var wirelessSectionGap = 18;
var wirelessFooterGap = 12;
var wirelessHeadingGap = 6;
var wirelessRowInset = 12;
var wirelessActionInset = 12;
var wirelessEndIconInset = 6;
var wirelessRowPadding = 9;
var wirelessIconGap = wirelessRowInset;
var wirelessActionGap = 6;
var wirelessTitleGap = 3;
var wirelessBoxedRowHeight = 50;
var wirelessInventoryHeight = 265;
var popupListMaximumHeight = 352;
var popupListReadingSize = 16;
// Gap between a leading glyph gutter and its row text.
var popupGlyphGutterGap = 12;
// Calendar reserves its footer independently of the current observations.
var calendarContentHeight = 680;
var calendarCellHeight = 48;
// Month and agenda sit side by side; event colors show as dots and agenda bars.
var calendarPaneGap = 24;
var calendarAgendaWidth = 296;
var calendarDotGap = 3;
var calendarEventBarWidth = 3;
var calendarEventBarGap = 10;
var calendarWeekdayHeight = 18;
var calendarChipWidth = 42;
// Square highlight holding the number and its dots.
var calendarChipHeight = calendarChipWidth;
var calendarChipRadius = 4;
var calendarDotSize = 4;
// Inside the box, with room below the dots.
var calendarDotBottom = 9;
// Event dots and agenda bars keep at least this WCAG contrast (non-text UI).
var calendarMarkContrast = 3;
var calendarTodayInset = 2;
var calendarHeadingHeight = 36;
var calendarDayBandHeight = 28;
var calendarEventHeight = 41;
var calendarTimeGap = 2;
var calendarAgendaMinimum = calendarHeadingHeight + calendarEventHeight;
var calendarFreezeMargin = 16;
var popupCompactHeaderIconSize = 26;
var popupCompactHeaderIconScale = 2;
var popupCompactHeaderIconSlot = 26;
var popupCompactHeaderIconHeight = 32;
var popupCompactHeaderTextSize = 18;
var popupTrailingActionWidth = 32;
var popupEllipsisInkInset = 14;
var popupChevronInkInset = 13;
var popupMenuIdentityLaneWidth = 24;
var popupFeedbackClearance = 2;
var popupInventoryHeaderBodySpacing = 16;
var sessionOuterInset = 20;
// Quiet feedback uses frame margins without moving visible content.
var popupQuietFeedbackOutset = 12;
// Legacy inset remains available to independent consumers.
var popupQuietPaintInsetX = 6;
var popupQuietPaintInsetY = 4;
var popupQuietFocusOpacity = 0.03;
var popupSectionInset = 12;
var popupSectionSpacing = 12;
var popupGroupSpacing = 16;
var popupTaskSpacing = 24;
var popupTabMinWidth = 96;
var popupTabIndicatorHeight = 2;
var popupSectionTint = 0.06;
var popupCornerScale = 1;
var popupOuterRadius = 0;
var popupInnerRadius = 4;
var popupButtonRadius = 18;
var popupFieldTextSize = 14;
var popupFieldInset = 12;
var popupFieldLabelInset = 6;
var popupFieldLabelGap = 6;
// Session rest tiles stay neutral; the confirmation carries the destructive color.
var sessionTileWidth = 96;
var sessionTileHeight = 88;
var sessionTileRadius = 6;
var sessionTileInset = 16;
var sessionTileGlyph = 24;
var sessionTileGlyphGap = 10;
var sessionTileGap = 8;
var sessionConfirmationWidth = 288;
var popupButtonHeight = 36;
var popupButtonVerticalInset = 4;
var popupSwitchWidth = 68;
var popupSwitchTrackWidth = 56;
var popupSwitchTrackHeight = 32;
var popupSwitchThumbSize = 24;
var popupSwitchThumbInset = 4;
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
// Switch thumb edge: a subtle 1px line, a darker shade of the thumb.
var popupSwitchThumbEdge = 1;
var popupSwitchThumbEdgeDarkening = 1.3;
var popupTrackOnTint = 0.30;
var popupSliderTrackHeight = 6;
var popupSliderThumbRatio = 14 / 6;
var popupSliderThumbFadeDuration = 100;
var appLabelHeight = 32;
var appRowHeight = 72;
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
var popupBase = Qt.color("#21201f");
var popupSurfaceOpacity = 0.90;
var popupSurface = Qt.rgba(popupBase.r, popupBase.g, popupBase.b, popupSurfaceOpacity);
var popupEdge = Qt.rgba(outline.r, outline.g, outline.b, 0.10);
var popupShadowPadding = 8;
var popupShadow = Qt.rgba(0, 0, 0, 0.10);
var buttonFillOpacity = 1;
var buttonEdge = Qt.rgba(1, 1, 1, 0.16);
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
