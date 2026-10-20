.pragma library

var centerY = 0.8;

// UI size preference on lower-scale displays, not a correction for Qt's DPR.
function sizeBoost(devicePixelRatio, referenceScale, maxSizeBoost) {
    if (!Number.isFinite(devicePixelRatio) || devicePixelRatio <= 0)
        return 1;
    return Math.max(1, Math.min(maxSizeBoost, Math.sqrt(referenceScale / devicePixelRatio)));
}

function top(screenHeight, surfaceHeight) {
    var available = Math.max(0, screenHeight - surfaceHeight);
    var inset = Math.min(8, Math.floor(available / 2));
    return Math.max(inset, Math.min(available - inset,
        Math.round(screenHeight * centerY - surfaceHeight / 2)));
}

function slot(screenHeight, surfaceHeight, sizeScale, stripHeight) {
    var available = Math.max(0, screenHeight - surfaceHeight);
    var inset = Math.min(8, Math.floor(available / 2));
    return Math.max(inset, Math.min(available - inset,
        Math.round(screenHeight * centerY - 55.96 * sizeScale - stripHeight / 2) - (surfaceHeight - stripHeight)));
}

function fullscreen(screenName, monitors, toplevels, active) {
    var monitor = monitors.find(candidate => candidate.name === screenName);
    if (!monitor || !monitor.activeWorkspace)
        return true;
    var workspace = monitor.activeWorkspace;
    // activewindowv2 can lag workspacev2 (or retain the previous window on an
    // empty workspace). A different ordinary workspace is not visible here.
    var activeOnWorkspace = active && active.monitor === monitor
        && (active.workspace === workspace
            || active.workspace?.name?.startsWith("special:"));
    if (typeof workspace.hasFullscreen === "boolean") {
        // Native workspace objects can exist before their initial IPC readback.
        // Unknown placement uses standalone OSD, never delays bar mapping.
        if (!workspace.lastIpcObject || workspace.lastIpcObject.id !== workspace.id)
            return true;
        if (workspace.hasFullscreen)
            return true;
        if (!activeOnWorkspace || active.workspace === workspace)
            return false;
    }
    // The active window also covers an active special workspace. Other screens
    // use their own native workspace/window state, not the focused screen's state.
    if (activeOnWorkspace)
        return !active.wayland || active.wayland.fullscreen;
    return toplevels.some(window => window.monitor === monitor
        && window.workspace === monitor.activeWorkspace
        && (!window.wayland || window.wayland.fullscreen));
}
