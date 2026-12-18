.pragma library

var maxBytes = 2 * 1024 * 1024;
var maxBindings = 4096;
// Most specific first: Hyper includes every modifier that makes up Meh.
var modifierAliases = [
    {name: "Hyper", mask: 77, modifiers: ["Super", "Ctrl", "Alt", "Shift"]},
    {name: "Meh", mask: 13, modifiers: ["Ctrl", "Alt", "Shift"]}
];
var categories = ["Applications", "Search & clipboard", "Windows", "Workspaces", "Capture & session", "Audio & media", "Display & input", "Desktop", "Other"];

// Count UTF-8 bytes without building another copy of a potentially large payload.
function byteLength(text) {
    var size = 0;
    for (var i = 0; i < text.length; i++) {
        var code = text.charCodeAt(i);
        if (code < 0x80)
            size++;
        else if (code < 0x800)
            size += 2;
        else if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length && text.charCodeAt(i + 1) >= 0xdc00 && text.charCodeAt(i + 1) <= 0xdfff) {
            size += 4;
            i++;
        } else
            size += 3;
        if (size > maxBytes)
            return size;
    }
    return size;
}

function physicalCode(binding) {
    var key = typeof binding.key === "string" ? binding.key : "";
    if (/^code:[0-9]+$/.test(key))
        return key;
    return !key && Number.isInteger(binding.keycode) && binding.keycode > 0 ? "code:" + binding.keycode : "";
}

function trigger(binding, keyNames) {
    var key = typeof binding.key === "string" ? binding.key : "";
    var rawCode = physicalCode(binding);
    if (rawCode) {
        var code = String(Number(rawCode.slice(5)));
        var resolved = keyNames && Object.prototype.hasOwnProperty.call(keyNames, code) ? keyNames[code] : "";
        if (typeof resolved !== "string" || !resolved || /^(NoSymbol|VoidSymbol)$/i.test(resolved))
            return "code:" + code;
        key = resolved;
    }
    if (!key && binding.catch_all === true)
        return "Any key";
    var names = {
        space: "Space", return: "Enter", kp_enter: "Numpad Enter", escape: "Esc", tab: "Tab",
        iso_left_tab: "Tab", backspace: "Backspace", delete: "Delete", insert: "Insert",
        left: "Left", right: "Right", up: "Up", down: "Down", home: "Home", end: "End",
        prior: "Page Up", next: "Page Down", print: "Print Screen", slash: "/",
        minus: "-", equal: "=", bracketleft: "[", bracketright: "]", backslash: "\\",
        semicolon: ";", apostrophe: "'", grave: "`", comma: ",", period: ".",
        caps_lock: "Caps Lock", num_lock: "Num Lock", scroll_lock: "Scroll Lock",
        "mouse:272": "Mouse Left", "mouse:273": "Mouse Right", "mouse:274": "Mouse Middle",
        "mouse:275": "Mouse Back", "mouse:276": "Mouse Forward",
        mouse_up: "Scroll Up", mouse_down: "Scroll Down", mouse_left: "Scroll Left", mouse_right: "Scroll Right",
        xf86audioraisevolume: "Volume Up", xf86audiolowervolume: "Volume Down", xf86audiomute: "Audio Mute",
        xf86audiomicmute: "Mic Mute", xf86audioplay: "Media Play", xf86audiopause: "Media Pause",
        xf86audionext: "Media Next", xf86audioprev: "Media Previous", xf86audiostop: "Media Stop",
        xf86monbrightnessup: "Brightness Up", xf86monbrightnessdown: "Brightness Down",
        xf86kbdbrightnessup: "Keyboard Brightness Up", xf86kbdbrightnessdown: "Keyboard Brightness Down",
        xf86kbdlightonoff: "Keyboard Light", xf86poweroff: "Power", xf86calculator: "Calculator",
        xf86touchpadtoggle: "Touchpad Toggle", xf86touchpadon: "Touchpad On", xf86touchpadoff: "Touchpad Off"
    };
    var name = key.toLowerCase();
    return Object.prototype.hasOwnProperty.call(names, name) ? names[name] : (key.length === 1 ? key.toUpperCase() : key);
}

function chord(binding, keyNames, expanded) {
    var key = trigger(binding, keyNames);
    if (!key)
        return "";
    var mask = binding.modmask;
    if (!Number.isInteger(mask) || mask < 0 || mask > 255)
        throw new Error("Invalid binding data");
    var parts = [];
    if (!expanded) {
        for (var alias = 0; alias < modifierAliases.length; alias++) {
            if ((mask & modifierAliases[alias].mask) === modifierAliases[alias].mask) {
                parts.push(modifierAliases[alias].name);
                mask &= ~modifierAliases[alias].mask;
                break;
            }
        }
    }
    var modifiers = [[64, "Super"], [4, "Ctrl"], [8, "Alt"], [1, "Shift"], [2, "Caps Lock"], [16, "Mod2"], [32, "Mod3"], [128, "Mod5"]];
    for (var i = 0; i < modifiers.length; i++) {
        if (mask & modifiers[i][0])
            parts.push(modifiers[i][1]);
    }
    parts.push(key);
    var result = parts.join(" + ");
    if (binding.release === true)
        result += " (release)";
    if (binding.longPress === true)
        result += " (hold)";
    if (binding.repeat === true)
        result += " (repeat)";
    if (binding.mouse === true)
        result += " (drag)";
    return result;
}

// First matching English description rule wins. These labels organize every
// described shortcut, never decide which dispatchers/actions are supported.
// Unknown descriptions remain visible in Other; workspace wins over window.
function category(description) {
    var text = description.toLowerCase();
    if (/clipboard|\b(copy|paste|cut|search|emoji)\b/.test(text))
        return "Search & clipboard";
    if (/workspace|scratchpad/.test(text))
        return "Workspaces";
    if (/window|\b(full screen|full width|split|float|tiling|group)\b|focus on .*monitor/.test(text))
        return "Windows";
    if (/capture|screenshot|record|\bocr\b|color picker|dictation|\b(lock|locking|logout|log out|sleep|suspend|reboot|shutdown|shut down|power menu|system menu)\b/.test(text))
        return "Capture & session";
    if (/audio|volume|mute|microphone|\b(media|track|play|pause|next|previous)\b/.test(text))
        return "Audio & media";
    if (/brightness|backlight|keylight|touchpad|display|monitor|scaling|nightlight|\bzoom\b/.test(text))
        return "Display & input";
    if (/background|wallpaper|waybar|top bar|show (time|battery|weather)|bluetooth|wifi|wi-fi/.test(text))
        return "Desktop";
    if (/\b(launch|open|terminal|browser|editor|calculator|file manager|tmux|docker|signal|obsidian|typora|passwords|google messages|google photos|activity)\b/.test(text))
        return "Applications";
    return "Other";
}

function compareText(a, b) {
    var lowerA = a.toLowerCase();
    var lowerB = b.toLowerCase();
    return lowerA < lowerB ? -1 : lowerA > lowerB ? 1 : a < b ? -1 : a > b ? 1 : 0;
}

function compareRows(a, b) {
    return categories.indexOf(a.category) - categories.indexOf(b.category) || compareText(a.key, b.key) || compareText(a.action, b.action);
}

function parse(text, keyNames) {
    if (typeof text !== "string" || text.length > maxBytes || byteLength(text) > maxBytes)
        throw new Error("Binding response too large");
    var bindings;
    try {
        bindings = JSON.parse(text);
    } catch (error) {
        // JSON engine errors can quote input, including private command arguments.
        throw new Error("Invalid binding response");
    }
    if (!Array.isArray(bindings) || bindings.length > maxBindings)
        throw new Error("Invalid binding list");
    var rows = [];
    var seen = Object.create(null);
    for (var i = 0; i < bindings.length; i++) {
        var binding = bindings[i];
        if (!binding || typeof binding !== "object" || Array.isArray(binding))
            throw new Error("Invalid binding data");
        var description = typeof binding.description === "string" ? binding.description.trim() : "";
        if (!description || /^Observe Harmony /i.test(description) || /^switch:/i.test(binding.key || ""))
            continue;
        var key = chord(binding, keyNames);
        if (!key)
            continue;
        var submap = typeof binding.submap === "string" ? binding.submap.trim() : "";
        var group = category(description);
        // Dispatcher/arg participate only in identity, never display or execution.
        // Retain conflicting actions even when their descriptions are identical.
        var identity = JSON.stringify([key, binding.keycode, description, submap, binding.release === true, binding.dispatcher, binding.arg]);
        if (seen[identity])
            continue;
        seen[identity] = true;
        var action = description;
        if (submap) {
            key = "[" + submap + "] " + key;
            action += " [" + submap + "]";
        }
        var rawCode = physicalCode(binding);
        var expandedKey = chord(binding, keyNames, true);
        rows.push({key: key, action: action, category: group, needsKeymap: !!rawCode && !keyNames, search: (key + " " + expandedKey + " " + action + " " + group + (rawCode ? " " + rawCode : "")).toLowerCase()});
    }
    return rows.sort(compareRows);
}

function sectionGroups(rows, query) {
    var result = [];
    var needle = String(query || "").trim().toLowerCase();
    var selected = rows.filter(function(row) {
        return !needle || row.search.indexOf(needle) !== -1;
    }).sort(compareRows);
    var start = 0;
    while (start < selected.length) {
        var title = selected[start].category;
        var end = start + 1;
        while (end < selected.length && selected[end].category === title)
            end++;
        result.push({title: title, rows: selected.slice(start, end)});
        start = end;
    }
    return result;
}

function sectionColumns(rows, query, count, measuredHeights, spacing) {
    count = Number.isFinite(count) ? Math.max(1, Math.min(32, Math.floor(count))) : 1;
    spacing = Number.isFinite(spacing) ? Math.max(0, spacing) : 0;
    var sections = sectionGroups(rows, query).map(function(section, index) {
        var measured = measuredHeights && measuredHeights[section.title];
        return {section: section, order: index, height: Number.isFinite(measured) && measured > 0 ? measured : section.rows.length + 2};
    }).sort(function(a, b) { return b.height - a.height || a.order - b.order; });
    var columns = [];
    var heights = [];
    for (var i = 0; i < count; i++) {
        columns.push([]);
        heights.push(0);
    }
    // Largest-first gives a fast upper bound before refining the small set of
    // whole sections. Width/font-dependent measurements include wrapped rows.
    for (var index = 0; index < sections.length; index++) {
        var target = 0;
        for (var column = 1; column < count; column++) {
            if (heights[column] < heights[target]) target = column;
        }
        heights[target] += sections[index].height + (columns[target].length ? spacing : 0);
        columns[target].push(sections[index]);
    }
    var best = columns.map(function(column) { return column.slice(); });
    var bestMaximum = Math.max.apply(null, heights);
    var bestSpread = bestMaximum - Math.min.apply(null, heights);
    var visits = 0;
    function place(index) {
        // Bound work as well as inputs if new categories are added later.
        if (++visits > 20000) return;
        if (index === sections.length) {
            var maximum = Math.max.apply(null, heights);
            var spread = maximum - Math.min.apply(null, heights);
            if (spread < bestSpread - 0.001 || Math.abs(spread - bestSpread) < 0.001 && maximum < bestMaximum - 0.001) {
                bestMaximum = maximum;
                bestSpread = spread;
                best = columns.map(function(column) { return column.slice(); });
            }
            return;
        }
        var seen = [];
        for (var column = 0; column < count; column++) {
            if (seen.indexOf(heights[column]) >= 0) continue;
            seen.push(heights[column]);
            var previous = heights[column];
            var next = previous + sections[index].height + (columns[column].length ? spacing : 0);
            heights[column] = next;
            columns[column].push(sections[index]);
            place(index + 1);
            columns[column].pop();
            heights[column] = previous;
        }
    }
    if (sections.length <= 12 && count <= 4) {
        columns = columns.map(function() { return []; });
        heights = heights.map(function() { return 0; });
        place(0);
    }
    // Reading order stays stable within each column; early sections lead the sheet.
    best.forEach(function(column) { column.sort(function(a, b) { return a.order - b.order; }); });
    best.sort(function(a, b) { return (a.length ? a[0].order : Infinity) - (b.length ? b[0].order : Infinity); });
    return best.map(function(column) { return column.map(function(item) { return item.section; }); });
}
