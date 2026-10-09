.pragma library

// Waybar's configured ID groups are labels, never monitor ownership rules.
function label(id) {
    return Number.isInteger(id) && id >= 1 && id <= 30
        ? ["一", "二", "三", "四", "五", "六", "七", "八", "九", "〇"][(id - 1) % 10]
        : "余";
}

function monitorFor(monitors, screenName) {
    return screenName ? monitors.find(monitor => monitor.name === screenName) || null : null;
}

function onMonitor(workspaces, monitor) {
    if (!monitor) return [];
    return workspaces.filter(workspace => workspace && workspace.monitor
        && workspace.monitor.id === monitor.id
        && workspace.monitor.name === monitor.name
        && workspace.name !== "special" && !workspace.name.startsWith("special:"))
        .sort((a, b) => a.id - b.id);
}
