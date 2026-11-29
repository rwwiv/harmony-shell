.import "MathQuery.js" as MathQuery

function modes() {
    return [
        {kind: "mode", mode: "apps", text: ":apps", detail: "Applications", iconGlyph: "󰀻"},
        {kind: "mode", mode: "files", text: ":files", detail: "Files", iconGlyph: "󰉋"},
        {kind: "mode", mode: "calculator", text: ":calc", detail: "Calculator", iconGlyph: "󰃬"},
        {kind: "mode", mode: "clipboard", text: ":clipboard", detail: "Clipboard history", iconGlyph: "󰅌"},
        {kind: "mode", mode: "emoji", text: ":emoji", detail: "Emoji", iconGlyph: "󰞅"},
        {kind: "mode", mode: "auto", text: ":auto", detail: "Automatic search", iconGlyph: "󰍉"}
    ];
}

function suggestions(input) {
    const query = String(input || "").toLowerCase();
    return /^:[a-z]*$/.test(query) ? modes().filter(row => row.text.startsWith(query)) : [];
}

function command(input) {
    const prefix = /^\s*:(emoji|clipboard|apps|files|calc|auto)\s+/i.exec(String(input || ""));
    return prefix ? {
        mode: prefix[1].toLowerCase() === "calc" ? "calculator" : prefix[1].toLowerCase(),
        query: String(input).slice(prefix[0].length).trim()
    } : null;
}

// Only complete, named prefixes are commands; paths and ordinary colons stay text.
function resolve(input, selectedMode) {
    let query = String(input || "").trim();
    let mode = selectedMode || "auto";
    const prefix = command(input);
    if (prefix) {
        mode = prefix.mode;
        query = prefix.query;
    }
    if (mode === "auto")
        mode = MathQuery.isMath(query) ? "calculator" : "mixed";
    if (!["mixed", "apps", "files", "calculator", "clipboard", "emoji"].includes(mode))
        throw new Error("Unknown search mode");
    return {
        mode: mode,
        prefixed: !!prefix,
        query: query,
        apps: mode === "mixed" || mode === "apps",
        files: mode === "mixed" || mode === "files",
        calculator: mode === "calculator",
        clipboard: mode === "clipboard",
        emoji: mode === "emoji"
    };
}

function results(route, apps, files, calculations, clipboard, emoji) {
    if (route.emoji)
        return emoji || [];
    if (route.clipboard)
        return clipboard || [];
    if (route.calculator)
        return calculations;
    return (route.apps ? apps : []).concat(route.files ? files : []);
}
