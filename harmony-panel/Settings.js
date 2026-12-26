.pragma library
.import "components/PanelStyle.js" as Style
.import "components/PopupPalette.js" as Palette
.import "components/WallpaperConfig.js" as Wallpaper

// Official Zenbones dark bright palette; orange is its yellow terminal slot.
// https://github.com/zenbones-theme/zenbones.nvim/blob/8304d8df9b823ff11e103afa62f38c39f534abe6/extras/alacritty/zenbones_dark.toml
var zenbonesAccents = Object.freeze({red: "#E8838F", green: "#8BAE68", orange: "#D68C67", blue: "#61ABDA", magenta: "#CF86C1", cyan: "#65B8C1"});

var hideableModules = Object.freeze(["tailscale", "tunnels", "bluetooth", "network", "audio", "battery"]);

function defaults() {
    return Object.freeze({audio: Object.freeze({logicalOutputs: false, logicalInputs: false}), panel: Object.freeze({edgeInset: Style.panelEdgeInset, clockPosition: "center", reservedCenterWidths: Object.freeze({}), fullscreenEdgeReveal: false, launcherButton: false, nowPlaying: true, trayInline: false, tunnels: false, disabledModules: Object.freeze([]), reorderModules: true, activeUnderline: true, hintDelayMs: 1500, popupContinuity: true, notificationButton: true}), workspaces: Object.freeze({
        animation: Style.workspaceAnimation,
        durationMs: Style.workspaceAnimationDuration
    }), power: Object.freeze({lowBattery: Object.freeze({enabled: false, lowPercent: 20, recoverPercent: 25})}), idle: Object.freeze({enabled: false, lockSeconds: 300, suspendSeconds: 600}), wallpaper: Object.freeze(Wallpaper.parse(undefined)), notifications: Object.freeze({retainActions: false, includeInScreenshots: true, catchUp: true}), network: Object.freeze({captivePortalCheck: false}), bluetooth: Object.freeze({popupAgent: true}), dictation: Object.freeze({enabled: false}), appearance: Object.freeze({fontFamily: "", monospaceFontFamily: Style.monospaceFontFamily, adwaitaPopups: false, roundedCorners: true, sliderTrackHeight: Style.popupSliderTrackHeight, sliderHoverThumb: true, heavy: false, trayGlyph: "layers", trayBacking: "tile", notificationDismissAnimation: "slide", notificationGrouping: true, calendarMonthFadeTogether: true, popup: Palette.defaults()})});
}

function objectError(value, field) {
    if (!value || typeof value !== "object" || Array.isArray(value))
        return field + ": expected object";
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
    let error = objectError(value, "$");
    if (error)
        return {error: error};
    const wallpaper = Wallpaper.parse(value.wallpaper);
    if (!wallpaper)
        return {error: "$.wallpaper: expected one absolute image or folder path; folder intervalMinutes must be an integer from 0 to 1440"};
    const fallback = defaults();
    const has = (object, key) => Object.prototype.hasOwnProperty.call(object, key);
    const audio = has(value, "audio") ? value.audio : {};
    error = objectError(audio, "$.audio");
    if (error)
        return {error: error};
    for (const key of ["logicalOutputs", "logicalInputs"]) {
        if (has(audio, key) && typeof audio[key] !== "boolean")
            return {error: "$.audio." + key + ": expected boolean"};
    }
    const audioConfig = Object.freeze({
        logicalOutputs: audio.logicalOutputs ?? fallback.audio.logicalOutputs,
        logicalInputs: audio.logicalInputs ?? fallback.audio.logicalInputs
    });
    const bluetooth = has(value, "bluetooth") ? value.bluetooth : {};
    error = objectError(bluetooth, "$.bluetooth");
    if (error)
        return {error: error};
    if (has(bluetooth, "popupAgent") && typeof bluetooth.popupAgent !== "boolean")
        return {error: "$.bluetooth.popupAgent: expected boolean"};
    const power = has(value, "power") ? value.power : {};
    error = objectError(power, "$.power");
    if (error)
        return {error: error};
    const lowBattery = has(power, "lowBattery") ? power.lowBattery : {};
    error = objectError(lowBattery, "$.power.lowBattery");
    if (error)
        return {error: error};
    if (has(lowBattery, "enabled") && typeof lowBattery.enabled !== "boolean")
        return {error: "$.power.lowBattery.enabled: expected boolean"};
    for (const key of ["lowPercent", "recoverPercent"]) {
        if (has(lowBattery, key) && !integer(lowBattery[key], 99))
            return {error: "$.power.lowBattery." + key + ": expected integer 0..99"};
    }
    const lowBatteryConfig = Object.freeze({
        enabled: lowBattery.enabled ?? fallback.power.lowBattery.enabled,
        lowPercent: lowBattery.lowPercent ?? fallback.power.lowBattery.lowPercent,
        recoverPercent: lowBattery.recoverPercent ?? fallback.power.lowBattery.recoverPercent
    });
    if (lowBatteryConfig.recoverPercent <= lowBatteryConfig.lowPercent)
        return {error: "$.power.lowBattery.recoverPercent: must exceed lowPercent"};
    const idle = has(value, "idle") ? value.idle : {};
    error = objectError(idle, "$.idle");
    if (error)
        return {error: error};
    if (has(idle, "enabled") && typeof idle.enabled !== "boolean")
        return {error: "$.idle.enabled: expected boolean"};
    for (const key of ["lockSeconds", "suspendSeconds"]) {
        if (has(idle, key) && (!integer(idle[key], 86400) || idle[key] === 0))
            return {error: "$.idle." + key + ": expected integer 1..86400"};
    }
    const idleConfig = Object.freeze({
        enabled: idle.enabled ?? fallback.idle.enabled,
        lockSeconds: idle.lockSeconds ?? fallback.idle.lockSeconds,
        suspendSeconds: idle.suspendSeconds ?? fallback.idle.suspendSeconds
    });
    if (idleConfig.suspendSeconds <= idleConfig.lockSeconds)
        return {error: "$.idle.suspendSeconds: must exceed lockSeconds"};
    const notifications = has(value, "notifications") ? value.notifications : {};
    error = objectError(notifications, "$.notifications");
    if (error)
        return {error: error};
    if (has(notifications, "retainActions") && typeof notifications.retainActions !== "boolean")
        return {error: "$.notifications.retainActions: expected boolean"};
    const retainActions = has(notifications, "retainActions") ? notifications.retainActions : fallback.notifications.retainActions;
    if (has(notifications, "includeInScreenshots") && typeof notifications.includeInScreenshots !== "boolean")
        return {error: "$.notifications.includeInScreenshots: expected boolean"};
    const includeInScreenshots = has(notifications, "includeInScreenshots") ? notifications.includeInScreenshots : fallback.notifications.includeInScreenshots;
    if (has(notifications, "catchUp") && typeof notifications.catchUp !== "boolean")
        return {error: "$.notifications.catchUp: expected boolean"};
    const catchUp = has(notifications, "catchUp") ? notifications.catchUp : fallback.notifications.catchUp;
    const network = has(value, "network") ? value.network : {};
    error = objectError(network, "$.network");
    if (error)
        return {error: error};
    if (has(network, "captivePortalCheck") && typeof network.captivePortalCheck !== "boolean")
        return {error: "$.network.captivePortalCheck: expected boolean"};
    const captivePortalCheck = has(network, "captivePortalCheck") ? network.captivePortalCheck : fallback.network.captivePortalCheck;
    const dictation = has(value, "dictation") ? value.dictation : {};
    error = objectError(dictation, "$.dictation");
    if (error)
        return {error: error};
    if (has(dictation, "enabled") && typeof dictation.enabled !== "boolean")
        return {error: "$.dictation.enabled: expected boolean"};
    const dictationEnabled = has(dictation, "enabled") ? dictation.enabled : fallback.dictation.enabled;
    const panel = has(value, "panel") ? value.panel : {};
    error = objectError(panel, "$.panel");
    if (error)
        return {error: error};
    if (has(panel, "edgeInset") && !integer(panel.edgeInset, 256))
        return {error: "$.panel.edgeInset: expected integer 0..256"};
    if (has(panel, "clockPosition") && !["center", "right"].includes(panel.clockPosition))
        return {error: "$.panel.clockPosition: expected center or right"};
    const reservedCenterWidths = has(panel, "reservedCenterWidths") ? panel.reservedCenterWidths : fallback.panel.reservedCenterWidths;
    error = objectError(reservedCenterWidths, "$.panel.reservedCenterWidths");
    if (error)
        return {error: error};
    if (!Object.entries(reservedCenterWidths).every(([output, width]) => output.length > 0 && integer(width, 4096)))
        return {error: "$.panel.reservedCenterWidths: expected output names mapped to integer widths 0..4096"};
    if (has(panel, "fullscreenEdgeReveal") && typeof panel.fullscreenEdgeReveal !== "boolean")
        return {error: "$.panel.fullscreenEdgeReveal: expected boolean"};
    if (has(panel, "launcherButton") && typeof panel.launcherButton !== "boolean")
        return {error: "$.panel.launcherButton: expected boolean"};
    if (has(panel, "nowPlaying") && typeof panel.nowPlaying !== "boolean")
        return {error: "$.panel.nowPlaying: expected boolean"};
    if (has(panel, "trayInline") && typeof panel.trayInline !== "boolean")
        return {error: "$.panel.trayInline: expected boolean"};
    if (has(panel, "tunnels") && typeof panel.tunnels !== "boolean")
        return {error: "$.panel.tunnels: expected boolean"};
    const disabledModules = has(panel, "disabledModules") ? panel.disabledModules : fallback.panel.disabledModules;
    if (!Array.isArray(disabledModules) || !disabledModules.every(key => hideableModules.includes(key)))
        return {error: "$.panel.disabledModules: expected an array of " + hideableModules.join(", ")};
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
    error = objectError(workspace, "$.workspaces");
    if (error)
        return {error: error};
    const own = key => Object.prototype.hasOwnProperty.call(workspace, key);
    if (own("animation") && !["fade", "slide", "none"].includes(workspace.animation))
        return {error: "$.workspaces.animation: expected fade, slide, or none"};
    if (own("durationMs") && !integer(workspace.durationMs, 1000))
        return {error: "$.workspaces.durationMs: expected integer 0..1000"};
    const edgeInset = has(panel, "edgeInset") ? panel.edgeInset : fallback.panel.edgeInset;
    const fullscreenEdgeReveal = panel.fullscreenEdgeReveal ?? fallback.panel.fullscreenEdgeReveal;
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
    error = objectError(appearance, "$.appearance");
    if (error)
        return {error: error};
    for (const key of ["fontFamily", "monospaceFontFamily"]) {
        if (has(appearance, key) && (typeof appearance[key] !== "string" || !appearance[key].trim()))
            return {error: "$.appearance." + key + ": expected a non-empty font family name"};
    }
    if (has(appearance, "roundedCorners") && typeof appearance.roundedCorners !== "boolean")
        return {error: "$.appearance.roundedCorners: expected boolean"};
    if (has(appearance, "adwaitaPopups") && typeof appearance.adwaitaPopups !== "boolean")
        return {error: "$.appearance.adwaitaPopups: expected boolean"};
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
    error = objectError(popup, "$.appearance.popup");
    if (error)
        return {error: error};
    const palette = {};
    for (const group of Object.keys(popupDefaults)) {
        const field = "$.appearance.popup." + group;
        const input = has(popup, group) ? popup[group] : {};
        error = objectError(input, field);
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
            } else if (group === "accent" && (key === "darkTone" || key === "lightTone")) {
                let toneField = key;
                if (key === "darkTone" && !has(input, key) && has(input, "tones")) {
                    item = input.tones;
                    toneField = "tones";
                } else if (key === "lightTone") {
                    // The old named presets applied to both modes; numeric tones only changed dark.
                    const legacyPreset = input.tones === "material" || input.tones === "zenbones";
                    if (item === null || (!has(input, key) && legacyPreset))
                        item = legacyPreset ? input.tones : "material";
                }
                if (item !== "material" && item !== "zenbones" && !Palette.primaryTones.includes(item))
                    return {error: field + "." + toneField + ": expected material, zenbones, or a primary tone (" + Palette.primaryTones.join(", ") + ")"};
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
    return {snapshot: Object.freeze({audio: audioConfig, panel: Object.freeze({edgeInset: edgeInset, clockPosition: panel.clockPosition ?? fallback.panel.clockPosition, reservedCenterWidths: Object.freeze(reservedCenterWidths), fullscreenEdgeReveal: fullscreenEdgeReveal, launcherButton: launcherButton, nowPlaying: nowPlaying, trayInline: trayInline, tunnels: tunnels, disabledModules: Object.freeze(disabledModules), reorderModules: reorderModules, activeUnderline: activeUnderline, hintDelayMs: hintDelayMs, popupContinuity: popupContinuity, notificationButton: notificationButton}), workspaces: Object.freeze({
        animation: own("animation") ? workspace.animation : fallback.workspaces.animation,
        durationMs: own("durationMs") ? workspace.durationMs : fallback.workspaces.durationMs
    }), power: Object.freeze({lowBattery: lowBatteryConfig}), idle: idleConfig, wallpaper: Object.freeze(wallpaper), notifications: Object.freeze({retainActions: retainActions, includeInScreenshots: includeInScreenshots, catchUp: catchUp}), network: Object.freeze({captivePortalCheck: captivePortalCheck}), bluetooth: Object.freeze({popupAgent: bluetooth.popupAgent ?? fallback.bluetooth.popupAgent}), dictation: Object.freeze({enabled: dictationEnabled}), appearance: Object.freeze({fontFamily: appearance.fontFamily?.trim() ?? fallback.appearance.fontFamily, monospaceFontFamily: appearance.monospaceFontFamily?.trim() ?? fallback.appearance.monospaceFontFamily, adwaitaPopups: appearance.adwaitaPopups ?? fallback.appearance.adwaitaPopups, roundedCorners: roundedCorners, sliderTrackHeight: sliderTrackHeight, sliderHoverThumb: sliderHoverThumb, heavy: heavy, trayGlyph: trayGlyph, trayBacking: trayBacking, notificationDismissAnimation: notificationDismissAnimation, notificationGrouping: notificationGrouping, calendarMonthFadeTogether: calendarMonthFadeTogether, popup: Object.freeze(palette)})})};
}
