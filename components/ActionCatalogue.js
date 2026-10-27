.pragma library

// Pure definitions and activation plans. Hosts own probes, UI, and processes.
function freeze(value) {
    if (value && typeof value === "object") {
        Object.keys(value).forEach(key => freeze(value[key]));
        Object.freeze(value);
    }
    return value;
}

function command(id, label, category, keywords, argv, options) {
    return action(id, label, category, keywords, { kind: "command", argv: argv }, options);
}

function route(id, label, category, keywords, kind, target, options) {
    return action(id, label, category, keywords, { kind: kind, target: target }, options);
}

function action(id, label, category, keywords, execution, options) {
    return Object.assign({
        id: id, label: label, category: category, keywords: keywords.split(" "),
        description: "", execution: execution, features: [], stateKey: "",
        stateRequired: false, stateType: "boolean", activeLabel: "", inactiveLabel: "", confirmation: ""
    }, options || {});
}

var definitions = freeze([
    route("search.files", "Find files", "Search", "documents folders path", "workflow", "search.files"),
    route("search.calculator", "Calculator", "Search", "calculate math expression units", "workflow", "search.calculator"),
    route("search.clipboard", "Clipboard history", "Search", "paste copied text images", "workflow", "search.clipboard"),
    route("search.symbols", "Symbols and emoji", "Search", "unicode characters insert", "workflow", "search.symbols"),
    route("search.web", "Search the web", "Search", "google browser internet query", "workflow", "search.web"),
    command("capture.screenshot", "Take screenshot", "Capture", "screen region window image clipboard", ["capture-screenshot"]),
    command("capture.text", "Extract text from screen", "Capture", "ocr screenshot copy clipboard", ["capture-text-extraction"]),
    command("capture.color", "Pick color", "Capture", "eyedropper colour hex clipboard", ["hyprpicker", "-a"]),
    route("capture.record", "Record screen", "Capture", "video audio microphone", "workflow", "recording", {
        description: "Choose capture area and audio before starting."
    }),
    command("capture.stop", "Stop screen recording", "Capture", "video finish save recording", ["capture-screenrecording", "--stop-recording"], {
        stateKey: "recording", stateRequired: true, requiredState: true
    }),
    route("reminder.create", "Set reminder", "Reminders", "timer alarm minutes message", "workflow", "reminder.create"),
    route("reminder.list", "Show reminders", "Reminders", "timers alarms calendar upcoming", "panel", "reminders"),
    command("reminder.clear", "Clear all reminders", "Reminders", "timers alarms remove cancel", ["harmony-reminder", "clear"], {
        confirmation: "Clear all pending reminders?"
    }),
    route("share.clipboard", "Share clipboard", "Share", "localsend text send nearby", "workflow", "share.clipboard", {
        description: "Preview clipboard content before handing it to LocalSend."
    }),
    route("share.files", "Share files", "Share", "localsend send nearby documents", "workflow", "share.files"),
    route("share.folder", "Share folder", "Share", "localsend send nearby directory", "workflow", "share.folder"),
    route("media.convert", "Convert media", "Media", "transcode resize image video gif jpg png mp4", "workflow", "media.convert"),

    route("panel.audio", "Audio controls", "Controls", "volume sound speaker microphone input output", "panel", "audio"),
    route("panel.network", "Network controls", "Controls", "wifi wireless ethernet internet", "panel", "network"),
    route("panel.bluetooth", "Bluetooth controls", "Controls", "headphones devices pairing wireless", "panel", "bluetooth"),
    route("panel.power", "Battery and power profile", "Controls", "energy performance balanced saver", "panel", "power"),
    route("panel.calendar", "Calendar", "Controls", "clock date time", "panel", "calendar"),
    route("panel.controls", "Control center", "Controls", "quick settings dnd awake recording", "panel", "controls"),
    route("toggle.dnd", "Toggle do not disturb", "Controls", "notifications silence focus", "control", "dnd.toggle", {
        stateKey: "dnd", stateRequired: true, activeLabel: "Allow notifications", inactiveLabel: "Silence notifications"
    }),
    route("toggle.keep-awake", "Toggle keep awake", "Controls", "idle lock sleep inhibit", "control", "idle.toggle", {
        stateKey: "inhibited", stateRequired: true, activeLabel: "Resume idle lock and sleep", inactiveLabel: "Keep awake",
        description: "Temporarily inhibit automatic locking and sleep."
    }),
    route("toggle.nightlight", "Toggle nightlight", "Controls", "warm blue light colour temperature", "control", "nightlight.toggle", {
        stateKey: "nightlight", stateRequired: true, activeLabel: "Turn off nightlight", inactiveLabel: "Turn on nightlight"
    }),
    command("toggle.screensaver", "Toggle automatic screensaver", "Appearance", "idle animation", ["toggle-screensaver"], {
        stateKey: "screensaver", stateRequired: true, activeLabel: "Disable automatic screensaver", inactiveLabel: "Enable automatic screensaver"
    }),
    route("toggle.bar", "Toggle top bar", "Appearance", "panel visibility", "control", "bar.toggle", {
        stateKey: "barVisible", stateRequired: true,
        activeLabel: "Hide top bar", inactiveLabel: "Show top bar"
    }),
    command("workspace.layout", "Switch workspace layout", "Window management", "dwindle scrolling tiling", ["hyprland-workspace-layout-toggle"], {
        stateKey: "workspaceLayout", stateRequired: true, stateType: "string"
    }),
    command("window.gaps", "Toggle window gaps", "Window management", "spacing borders tiling", ["hyprland-window-gaps-toggle"], {
        stateKey: "gaps", stateRequired: true, activeLabel: "Remove window gaps", inactiveLabel: "Restore window gaps"
    }),
    command("window.ratio", "Toggle single-window aspect ratio", "Window management", "square width size tiling", ["hyprland-window-single-square-aspect-toggle"], {
        stateKey: "singleWindowRatio", stateRequired: true
    }),
    route("display.internal", "Laptop display", "Display and input", "internal monitor screen enable disable", "workflow", "display.internal", { features: ["internalDisplay"] }),
    route("display.mirror", "Mirror displays", "Display and input", "external monitor presentation duplicate", "workflow", "display.mirror", { features: ["internalDisplay", "externalDisplay"] }),
    route("display.scale", "Display scaling", "Display and input", "monitor resolution dpi zoom", "workflow", "display.scale"),
    command("input.touchpad", "Toggle touchpad", "Display and input", "trackpad pointer enable disable", ["toggle-touchpad"], {
        features: ["touchpad"], stateKey: "touchpad", stateRequired: true,
        activeLabel: "Disable touchpad", inactiveLabel: "Enable touchpad"
    }),
    command("input.touchscreen", "Toggle touchscreen", "Display and input", "touch input enable disable", ["toggle-touchscreen"], {
        features: ["touchscreen"], stateKey: "touchscreen", stateRequired: true,
        activeLabel: "Disable touchscreen", inactiveLabel: "Enable touchscreen"
    }),
    route("input.haptics", "Touchpad haptics", "Display and input", "dell feedback low mid high", "workflow", "input.haptics", { features: ["touchpadHaptics"] }),

    command("accounts.online", "Open Online Accounts", "Settings", "google calendar credentials signin", ["launch-or-focus", "gnome-online-accounts-gtk"]),
    route("settings.appearance", "Appearance settings", "Settings", "font monospace style", "workflow", "settings.appearance"),
    route("settings.browser", "Default browser", "Settings", "firefox chromium zen web links", "workflow", "settings.browser"),
    route("settings.terminal", "Default terminal", "Settings", "ghostty alacritty foot kitty", "workflow", "settings.terminal"),
    route("settings.editor", "Default editor", "Settings", "neovim nvim code vim text", "workflow", "settings.editor"),
    route("settings.displays", "Display settings", "Settings", "monitors arrangement resolution", "workflow", "settings.displays"),
    route("settings.input", "Input settings", "Settings", "keyboard mouse layout shortcuts bindings", "workflow", "settings.input"),
    route("settings.power-idle", "Power and idle settings", "Settings", "sleep suspend locking screensaver timeout", "workflow", "settings.power-idle", {
        description: "Configure actual lock and sleep policy, not menu visibility."
    }),
    route("settings.config", "Advanced configuration", "Settings", "hyprland hypridle hyprlock hyprsunset swayosd walker waybar xcompose config edit", "workflow", "settings.config", {
        description: "Choose an active configuration file; reload separately after editing."
    }),
    command("help.keybindings", "Keyboard shortcuts", "Help", "keybindings hotkeys learn", ["menu-keybindings"]),
    command("help.hyprland", "Hyprland documentation", "Help", "learn compositor wiki", ["launch-webapp", "https://wiki.hypr.land/"]),
    command("help.arch", "ArchWiki", "Help", "learn linux documentation", ["launch-webapp", "https://wiki.archlinux.org/title/Main_page"]),
    command("help.neovim", "Neovim keymap reference", "Help", "learn lazyvim editor documentation", ["launch-webapp", "https://www.lazyvim.org/keymaps"]),
    command("help.bash", "Bash reference", "Help", "learn shell documentation", ["launch-webapp", "https://devhints.io/bash"]),
    command("help.about", "System information", "Help", "about fastfetch hardware version", ["launch-about"]),

    command("session.lock", "Lock", "Session", "secure screen session", ["system-lock"]),
    command("session.logout", "Log out", "Session", "logout exit session", ["system-logout"], { confirmation: "Log out?" }),
    command("session.suspend", "Sleep", "Session", "suspend power", ["systemctl", "suspend"], { features: ["suspend"] }),
    command("session.restart", "Restart", "Session", "reboot computer power", ["system-reboot"], { confirmation: "Restart?" }),
    command("session.shutdown", "Shut down", "Session", "shutdown computer power off", ["system-shutdown"], { confirmation: "Shut down?" })
]);

function all() {
    return definitions;
}

function get(id) {
    return definitions.find(entry => entry.id === id) || null;
}

function own(object, key) {
    return object && Object.prototype.hasOwnProperty.call(object, key);
}

function unavailableReason(entry, context) {
    const execution = entry.execution;
    if (execution.kind === "command") {
        const executable = execution.argv[0];
        if (!own(context.commands, executable))
            return "Command availability unknown: " + executable;
        if (context.commands[executable] !== true)
            return "Command unavailable: " + executable;
    } else {
        const handler = execution.kind + "." + execution.target;
        if (!own(context.handlers, handler) || context.handlers[handler] !== true)
            return "Not connected yet: " + handler;
    }
    for (const feature of entry.features) {
        if (!own(context.features, feature))
            return "Capability unknown: " + feature;
        if (context.features[feature] !== true)
            return "Capability unavailable: " + feature;
    }
    if (entry.stateRequired) {
        const value = own(context.state, entry.stateKey) ? context.state[entry.stateKey] : null;
        if (typeof value !== entry.stateType || (entry.stateType === "string" && !value.length))
            return "Current state unknown: " + entry.stateKey;
        if (own(entry, "requiredState") && value !== entry.requiredState)
            return "Not applicable in the current state: " + entry.stateKey;
    }
    return "";
}

function describe(id, context) {
    const entry = get(id);
    if (!entry)
        return null;
    context = context || {};
    const value = own(context.state, entry.stateKey) ? context.state[entry.stateKey] : null;
    const state = typeof value === entry.stateType ? value : null;
    const label = state === true && entry.activeLabel ? entry.activeLabel : state === false && entry.inactiveLabel ? entry.inactiveLabel : entry.label;
    const reason = unavailableReason(entry, context);
    return {
        id: entry.id, text: label, category: entry.category,
        description: entry.description, state: state,
        available: !reason, unavailableReason: reason,
        confirmation: entry.confirmation
    };
}

function search(query, context) {
    const terms = String(query || "").toLowerCase().trim().split(/\s+/).filter(Boolean);
    return definitions.map(entry => {
        const row = describe(entry.id, context);
        const text = [entry.label, row.text, entry.category, entry.id].concat(entry.keywords).join(" ").toLowerCase();
        return { row: row, matches: terms.every(term => text.includes(term)), rank: terms.length && row.text.toLowerCase().startsWith(terms.join(" ")) ? 0 : 1 };
    }).filter(match => match.matches).sort((a, b) => a.rank - b.rank).map(match => match.row);
}

// Re-evaluate against the activation-time snapshot, not a cached search row.
// This plans a side effect; only the host can execute it and enforce its policy.
function prepare(id, context, confirmed) {
    const row = describe(id, context);
    if (!row)
        return { ok: false, error: "unknown-action", message: "Unknown action: " + id };
    if (!row.available)
        return { ok: false, error: "unavailable", message: row.unavailableReason };
    if (row.confirmation && confirmed !== true)
        return { ok: false, error: "confirmation-required", message: row.confirmation };
    return { ok: true, actionId: id, execution: get(id).execution };
}
