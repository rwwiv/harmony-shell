.pragma library
.import "components/PanelStyle.js" as Style
.import "components/PopupPalette.js" as Palette

function defaults() {
    return Object.freeze({panel: Object.freeze({edgeInset: Style.panelEdgeInset, studyLayout: true, launcherButton: false}), workspaces: Object.freeze({
        animation: Style.workspaceAnimation,
        durationMs: Style.workspaceAnimationDuration
    }), network: Object.freeze({captivePortalCheck: false}), interaction: Object.freeze({focusFollowsPointer: false}), dictation: Object.freeze({enabled: false}), appearance: Object.freeze({roundedCorners: true, heavy: false, trayGlyph: "layers", trayBacking: "tile", notificationDismissAnimation: "slide", notificationGrouping: true, calendarMonthFadeTogether: true, popup: Palette.defaults()})});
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
    let error = keys(value, ["panel", "workspaces", "appearance", "dictation", "interaction", "network"], "$");
    if (error)
        return {error: error};
    const fallback = defaults();
    const has = (object, key) => Object.prototype.hasOwnProperty.call(object, key);
    const network = has(value, "network") ? value.network : {};
    error = keys(network, ["captivePortalCheck"], "$.network");
    if (error)
        return {error: error};
    if (has(network, "captivePortalCheck") && typeof network.captivePortalCheck !== "boolean")
        return {error: "$.network.captivePortalCheck: expected boolean"};
    const captivePortalCheck = has(network, "captivePortalCheck") ? network.captivePortalCheck : fallback.network.captivePortalCheck;
    const interaction = has(value, "interaction") ? value.interaction : {};
    error = keys(interaction, ["focusFollowsPointer"], "$.interaction");
    if (error)
        return {error: error};
    if (has(interaction, "focusFollowsPointer") && typeof interaction.focusFollowsPointer !== "boolean")
        return {error: "$.interaction.focusFollowsPointer: expected boolean"};
    const focusFollowsPointer = has(interaction, "focusFollowsPointer") ? interaction.focusFollowsPointer : fallback.interaction.focusFollowsPointer;
    const dictation = has(value, "dictation") ? value.dictation : {};
    error = keys(dictation, ["enabled"], "$.dictation");
    if (error)
        return {error: error};
    if (has(dictation, "enabled") && typeof dictation.enabled !== "boolean")
        return {error: "$.dictation.enabled: expected boolean"};
    const dictationEnabled = has(dictation, "enabled") ? dictation.enabled : fallback.dictation.enabled;
    const panel = has(value, "panel") ? value.panel : {};
    error = keys(panel, ["edgeInset", "studyLayout", "launcherButton"], "$.panel");
    if (error)
        return {error: error};
    if (has(panel, "edgeInset") && !integer(panel.edgeInset, 256))
        return {error: "$.panel.edgeInset: expected integer 0..256"};
    if (has(panel, "studyLayout") && typeof panel.studyLayout !== "boolean")
        return {error: "$.panel.studyLayout: expected boolean"};
    if (has(panel, "launcherButton") && typeof panel.launcherButton !== "boolean")
        return {error: "$.panel.launcherButton: expected boolean"};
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
    const studyLayout = has(panel, "studyLayout") ? panel.studyLayout : fallback.panel.studyLayout;
    const launcherButton = has(panel, "launcherButton") ? panel.launcherButton : fallback.panel.launcherButton;
    const appearance = has(value, "appearance") ? value.appearance : {};
    error = keys(appearance, ["roundedCorners", "heavy", "harmonySymbol", "trayGlyph", "trayBacking", "notificationDismissAnimation", "notificationGrouping", "calendarMonthFadeTogether", "popup"], "$.appearance");
    if (error)
        return {error: error};
    if (has(appearance, "roundedCorners") && typeof appearance.roundedCorners !== "boolean")
        return {error: "$.appearance.roundedCorners: expected boolean"};
    const roundedCorners = has(appearance, "roundedCorners") ? appearance.roundedCorners : fallback.appearance.roundedCorners;
    if (has(appearance, "harmonySymbol") && !["mochiy", "dela"].includes(appearance.harmonySymbol))
        return {error: "$.appearance.harmonySymbol: expected mochiy or dela"};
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
    // Accept the former selector at the input boundary, never in snapshots.
    const heavy = has(appearance, "heavy") ? appearance.heavy : appearance.harmonySymbol === "dela";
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
            const item = has(input, key) ? input[key] : popupDefaults[group][key];
            if (group === "accent" && key === "enabled") {
                if (typeof item !== "boolean")
                    return {error: field + ".enabled: expected boolean"};
            } else if (key === "opacity") {
                if (typeof item !== "number" || !Number.isFinite(item) || item < 0 || item > 1)
                    return {error: field + ".opacity: expected number 0..1"};
            } else if (typeof item !== "string" || !/^#[0-9a-fA-F]{6}$/.test(item)) {
                return {error: field + "." + key + ": expected #RRGGBB color"};
            }
            result[key] = item;
        }
        palette[group] = Object.freeze(result);
    }
    return {snapshot: Object.freeze({panel: Object.freeze({edgeInset: edgeInset, studyLayout: studyLayout, launcherButton: launcherButton}), workspaces: Object.freeze({
        animation: own("animation") ? workspace.animation : fallback.workspaces.animation,
        durationMs: own("durationMs") ? workspace.durationMs : fallback.workspaces.durationMs
    }), network: Object.freeze({captivePortalCheck: captivePortalCheck}), interaction: Object.freeze({focusFollowsPointer: focusFollowsPointer}), dictation: Object.freeze({enabled: dictationEnabled}), appearance: Object.freeze({roundedCorners: roundedCorners, heavy: heavy, trayGlyph: trayGlyph, trayBacking: trayBacking, notificationDismissAnimation: notificationDismissAnimation, notificationGrouping: notificationGrouping, calendarMonthFadeTogether: calendarMonthFadeTogether, popup: Object.freeze(palette)})})};
}
