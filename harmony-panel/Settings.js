.pragma library
.import "components/PanelStyle.js" as Style
.import "components/PopupPalette.js" as Palette

// Official Zenbones dark bright palette; orange is its yellow terminal slot.
// https://github.com/zenbones-theme/zenbones.nvim/blob/8304d8df9b823ff11e103afa62f38c39f534abe6/extras/alacritty/zenbones_dark.toml
var zenbonesAccents = Object.freeze({red: "#E8838F", green: "#8BAE68", orange: "#D68C67", blue: "#61ABDA", magenta: "#CF86C1", cyan: "#65B8C1"});

function defaults() {
    return Object.freeze({panel: Object.freeze({edgeInset: Style.panelEdgeInset, launcherButton: false, nowPlaying: true, trayInline: false, tunnels: false, reorderModules: true, activeUnderline: true, hintDelayMs: 1500, popupContinuity: true, notificationButton: true}), workspaces: Object.freeze({
        animation: Style.workspaceAnimation,
        durationMs: Style.workspaceAnimationDuration
    }), notifications: Object.freeze({retainActions: false, includeInScreenshots: true, catchUp: true}), network: Object.freeze({captivePortalCheck: false}), dictation: Object.freeze({enabled: false}), appearance: Object.freeze({roundedCorners: true, sliderTrackHeight: Style.popupSliderTrackHeight, sliderHoverThumb: true, heavy: false, trayGlyph: "layers", trayBacking: "tile", notificationDismissAnimation: "slide", notificationGrouping: true, calendarMonthFadeTogether: true, popup: Palette.defaults()})});
}

function keys(value, allowed, field) {
    if (!value || typeof value !== "object" || Array.isArray(value))
        return field + ": expected object";
    if (Object.keys(value).some(key => !allowed.includes(key)))
        return field + ": unknown key (allowed: " + allowed.join(", ") + ")";
    return "";
}

function integer(value, maximum) {
    return typeof value === "number" && Number.isFinite(value)
        && Math.floor(value) === value && value >= 0 && value <= maximum;
}

function parse(text) {
    let value;
    try {
        value = JSON.parse(text);
    } catch (_) {
        // Parser exception messages can include the input. Never log them.
        return {error: "$: invalid JSON syntax"};
    }
    let error = keys(value, ["panel", "workspaces", "appearance", "dictation", "interaction", "network", "notifications"], "$");
    if (error)
        return {error: error};
    const fallback = defaults();
    const has = (object, key) => Object.prototype.hasOwnProperty.call(object, key);
    const notifications = has(value, "notifications") ? value.notifications : {};
    error = keys(notifications, ["retainActions", "includeInScreenshots", "attachedHistory", "catchUp"], "$.notifications");
    if (error)
        return {error: error};
    if (has(notifications, "retainActions") && typeof notifications.retainActions !== "boolean")
        return {error: "$.notifications.retainActions: expected boolean"};
    const retainActions = has(notifications, "retainActions") ? notifications.retainActions : fallback.notifications.retainActions;
    if (has(notifications, "includeInScreenshots") && typeof notifications.includeInScreenshots !== "boolean")
        return {error: "$.notifications.includeInScreenshots: expected boolean"};
    const includeInScreenshots = has(notifications, "includeInScreenshots") ? notifications.includeInScreenshots : fallback.notifications.includeInScreenshots;
    // Accept configurations from the separate history host without reviving it.
    if (has(notifications, "attachedHistory") && typeof notifications.attachedHistory !== "boolean")
        return {error: "$.notifications.attachedHistory: expected boolean"};
    if (has(notifications, "catchUp") && typeof notifications.catchUp !== "boolean")
        return {error: "$.notifications.catchUp: expected boolean"};
    const catchUp = has(notifications, "catchUp") ? notifications.catchUp : fallback.notifications.catchUp;
    const network = has(value, "network") ? value.network : {};
    error = keys(network, ["captivePortalCheck"], "$.network");
    if (error)
        return {error: error};
    if (has(network, "captivePortalCheck") && typeof network.captivePortalCheck !== "boolean")
        return {error: "$.network.captivePortalCheck: expected boolean"};
    const captivePortalCheck = has(network, "captivePortalCheck") ? network.captivePortalCheck : fallback.network.captivePortalCheck;
    // Accept retired booleans so older settings still load. Neither is
    // published: pointer focus and the current panel layout are unconditional.
    const interaction = has(value, "interaction") ? value.interaction : {};
    error = keys(interaction, ["focusFollowsPointer"], "$.interaction");
    if (error)
        return {error: error};
    if (has(interaction, "focusFollowsPointer") && typeof interaction.focusFollowsPointer !== "boolean")
        return {error: "$.interaction.focusFollowsPointer: expected boolean"};
    const dictation = has(value, "dictation") ? value.dictation : {};
    error = keys(dictation, ["enabled"], "$.dictation");
    if (error)
        return {error: error};
    if (has(dictation, "enabled") && typeof dictation.enabled !== "boolean")
        return {error: "$.dictation.enabled: expected boolean"};
    const dictationEnabled = has(dictation, "enabled") ? dictation.enabled : fallback.dictation.enabled;
    const panel = has(value, "panel") ? value.panel : {};
    error = keys(panel, ["edgeInset", "studyLayout", "launcherButton", "nowPlaying", "trayInline", "tunnels", "reorderModules", "activeUnderline", "hintDelayMs", "popupContinuity", "notificationButton"], "$.panel");
    if (error)
        return {error: error};
    if (has(panel, "edgeInset") && !integer(panel.edgeInset, 256))
        return {error: "$.panel.edgeInset: expected integer 0..256"};
    if (has(panel, "studyLayout") && typeof panel.studyLayout !== "boolean")
        return {error: "$.panel.studyLayout: expected boolean"};
    if (has(panel, "launcherButton") && typeof panel.launcherButton !== "boolean")
        return {error: "$.panel.launcherButton: expected boolean"};
    if (has(panel, "nowPlaying") && typeof panel.nowPlaying !== "boolean")
        return {error: "$.panel.nowPlaying: expected boolean"};
    if (has(panel, "trayInline") && typeof panel.trayInline !== "boolean")
        return {error: "$.panel.trayInline: expected boolean"};
    if (has(panel, "tunnels") && typeof panel.tunnels !== "boolean")
        return {error: "$.panel.tunnels: expected boolean"};
    if (has(panel, "reorderModules") && typeof panel.reorderModules !== "boolean")
        return {error: "$.panel.reorderModules: expected boolean"};
    if (has(panel, "activeUnderline") && typeof panel.activeUnderline !== "boolean")
        return {error: "$.panel.activeUnderline: expected boolean"};
    if (has(panel, "popupContinuity") && typeof panel.popupContinuity !== "boolean")
        return {error: "$.panel.popupContinuity: expected boolean"};
    if (has(panel, "notificationButton") && typeof panel.notificationButton !== "boolean")
        return {error: "$.panel.notificationButton: expected boolean"};
    if (has(panel, "hintDelayMs") && !integer(panel.hintDelayMs, 10000))
        return {error: "$.panel.hintDelayMs: expected integer 0..10000"};
    const workspace = has(value, "workspaces") ? value.workspaces : {};
    error = keys(workspace, ["animation", "durationMs"], "$.workspaces");
    if (error)
        return {error: error};
    const own = key => Object.prototype.hasOwnProperty.call(workspace, key);
    if (own("animation") && !["fade", "slide", "none"].includes(workspace.animation))
        return {error: "$.workspaces.animation: expected fade, slide, or none"};
    if (own("durationMs") && !integer(workspace.durationMs, 1000))
        return {error: "$.workspaces.durationMs: expected integer 0..1000"};
    const edgeInset = has(panel, "edgeInset") ? panel.edgeInset : fallback.panel.edgeInset;
    const launcherButton = has(panel, "launcherButton") ? panel.launcherButton : fallback.panel.launcherButton;
    const nowPlaying = has(panel, "nowPlaying") ? panel.nowPlaying : fallback.panel.nowPlaying;
    const trayInline = has(panel, "trayInline") ? panel.trayInline : fallback.panel.trayInline;
    const tunnels = has(panel, "tunnels") ? panel.tunnels : fallback.panel.tunnels;
    const reorderModules = has(panel, "reorderModules") ? panel.reorderModules : fallback.panel.reorderModules;
    const activeUnderline = has(panel, "activeUnderline") ? panel.activeUnderline : fallback.panel.activeUnderline;
    const popupContinuity = has(panel, "popupContinuity") ? panel.popupContinuity : fallback.panel.popupContinuity;
    const notificationButton = has(panel, "notificationButton") ? panel.notificationButton : fallback.panel.notificationButton;
    const hintDelayMs = has(panel, "hintDelayMs") ? panel.hintDelayMs : fallback.panel.hintDelayMs;
    const appearance = has(value, "appearance") ? value.appearance : {};
    error = keys(appearance, ["roundedCorners", "sliderTrackHeight", "sliderHoverThumb", "heavy", "trayGlyph", "trayBacking", "notificationDismissAnimation", "notificationGrouping", "calendarMonthFadeTogether", "popup"], "$.appearance");
    if (error)
        return {error: error};
    if (has(appearance, "roundedCorners") && typeof appearance.roundedCorners !== "boolean")
        return {error: "$.appearance.roundedCorners: expected boolean"};
    const roundedCorners = has(appearance, "roundedCorners") ? appearance.roundedCorners : fallback.appearance.roundedCorners;
    if (has(appearance, "sliderTrackHeight") && (!integer(appearance.sliderTrackHeight, 12) || appearance.sliderTrackHeight < 4))
        return {error: "$.appearance.sliderTrackHeight: expected integer 4..12"};
    const sliderTrackHeight = has(appearance, "sliderTrackHeight") ? appearance.sliderTrackHeight : fallback.appearance.sliderTrackHeight;
    if (has(appearance, "sliderHoverThumb") && typeof appearance.sliderHoverThumb !== "boolean")
        return {error: "$.appearance.sliderHoverThumb: expected boolean"};
    const sliderHoverThumb = has(appearance, "sliderHoverThumb") ? appearance.sliderHoverThumb : fallback.appearance.sliderHoverThumb;
    if (has(appearance, "trayBacking") && !["tile", "well"].includes(appearance.trayBacking))
        return {error: "$.appearance.trayBacking: expected tile or well"};
    const trayBacking = has(appearance, "trayBacking") ? appearance.trayBacking : fallback.appearance.trayBacking;
    if (has(appearance, "notificationDismissAnimation") && !["slide", "fade"].includes(appearance.notificationDismissAnimation))
        return {error: "$.appearance.notificationDismissAnimation: expected slide or fade"};
    const notificationDismissAnimation = has(appearance, "notificationDismissAnimation") ? appearance.notificationDismissAnimation : fallback.appearance.notificationDismissAnimation;
    if (has(appearance, "notificationGrouping") && typeof appearance.notificationGrouping !== "boolean")
        return {error: "$.appearance.notificationGrouping: expected boolean"};
    const notificationGrouping = has(appearance, "notificationGrouping") ? appearance.notificationGrouping : fallback.appearance.notificationGrouping;
    if (has(appearance, "calendarMonthFadeTogether") && typeof appearance.calendarMonthFadeTogether !== "boolean")
        return {error: "$.appearance.calendarMonthFadeTogether: expected boolean"};
    const calendarMonthFadeTogether = has(appearance, "calendarMonthFadeTogether") ? appearance.calendarMonthFadeTogether : fallback.appearance.calendarMonthFadeTogether;
    if (has(appearance, "trayGlyph") && !["layers", "circle"].includes(appearance.trayGlyph))
        return {error: "$.appearance.trayGlyph: expected layers or circle"};
    const trayGlyph = has(appearance, "trayGlyph") ? appearance.trayGlyph : fallback.appearance.trayGlyph;
    if (has(appearance, "heavy") && typeof appearance.heavy !== "boolean")
        return {error: "$.appearance.heavy: expected boolean"};
    const heavy = has(appearance, "heavy") ? appearance.heavy : fallback.appearance.heavy;
    const popup = has(appearance, "popup") ? appearance.popup : {};
    const popupDefaults = fallback.appearance.popup;
    error = keys(popup, Object.keys(popupDefaults), "$.appearance.popup");
    if (error)
        return {error: error};
    const palette = {};
    for (const group of Object.keys(popupDefaults)) {
        const field = "$.appearance.popup." + group;
        const input = has(popup, group) ? popup[group] : {};
        error = keys(input, Object.keys(popupDefaults[group]), field);
        if (error)
            return {error: error};
        const result = {};
        for (const key of Object.keys(popupDefaults[group])) {
            let item = has(input, key) ? input[key] : popupDefaults[group][key];
            if (group === "accent" && key === "color" && typeof item === "string" && has(zenbonesAccents, item))
                item = zenbonesAccents[item];
            if (group === "accent" && key === "enabled") {
                if (typeof item !== "boolean")
                    return {error: field + ".enabled: expected boolean"};
            } else if (group === "accent" && key === "tones") {
                // Which matugen colors a dynamic accent uses.
                if (item !== "material" && item !== "zenbones")
                    return {error: field + ".tones: expected material or zenbones"};
            } else if (group === "accent" && key === "color" && item === "dynamic") {
                // From the wallpaper, via matugen; resolved by PopupPalette.resolve.
            } else if (key === "opacity") {
                if (typeof item !== "number" || !Number.isFinite(item) || item < 0 || item > 1)
                    return {error: field + ".opacity: expected number 0..1"};
            } else if (typeof item !== "string" || !/^#[0-9a-fA-F]{6}$/.test(item)) {
                if (group === "accent" && key === "color")
                    return {error: field + ".color: expected #RRGGBB color, dynamic, or Zenbones name (" + Object.keys(zenbonesAccents).join(", ") + ")"};
                return {error: field + "." + key + ": expected #RRGGBB color"};
            }
            result[key] = item;
        }
        palette[group] = Object.freeze(result);
    }
    return {snapshot: Object.freeze({panel: Object.freeze({edgeInset: edgeInset, launcherButton: launcherButton, nowPlaying: nowPlaying, trayInline: trayInline, tunnels: tunnels, reorderModules: reorderModules, activeUnderline: activeUnderline, hintDelayMs: hintDelayMs, popupContinuity: popupContinuity, notificationButton: notificationButton}), workspaces: Object.freeze({
        animation: own("animation") ? workspace.animation : fallback.workspaces.animation,
        durationMs: own("durationMs") ? workspace.durationMs : fallback.workspaces.durationMs
    }), notifications: Object.freeze({retainActions: retainActions, includeInScreenshots: includeInScreenshots, catchUp: catchUp}), network: Object.freeze({captivePortalCheck: captivePortalCheck}), dictation: Object.freeze({enabled: dictationEnabled}), appearance: Object.freeze({roundedCorners: roundedCorners, sliderTrackHeight: sliderTrackHeight, sliderHoverThumb: sliderHoverThumb, heavy: heavy, trayGlyph: trayGlyph, trayBacking: trayBacking, notificationDismissAnimation: notificationDismissAnimation, notificationGrouping: notificationGrouping, calendarMonthFadeTogether: calendarMonthFadeTogether, popup: Object.freeze(palette)})})};
}
