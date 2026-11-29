.pragma library

var maxBytes = 4 * 1024 * 1024;

function needed(text) {
    var bindings = JSON.parse(text);
    return bindings.some(function(binding) {
        return binding && (!binding.key || /^code:[0-9]+$/.test(binding.key))
            && (Number.isInteger(binding.keycode) && binding.keycode > 0 || /^code:[0-9]+$/.test(binding.key || ""));
    });
}

// hyprctl batch returns consecutive JSON objects, not a JSON array. Scan only
// balanced JSON containers, respecting braces and escapes inside strings.
function documents(text) {
    var result = [];
    var start = -1;
    var depth = 0;
    var quoted = false;
    var escaped = false;
    for (var i = 0; i < text.length; i++) {
        var c = text[i];
        if (quoted) {
            if (escaped) escaped = false;
            else if (c === "\\") escaped = true;
            else if (c === '"') quoted = false;
        } else if (c === '"') {
            quoted = true;
        } else if (c === "{" || c === "[") {
            if (depth++ === 0) start = i;
        } else if (c === "}" || c === "]") {
            if (--depth < 0) throw new Error("invalid_metadata");
            if (depth === 0) result.push(JSON.parse(text.slice(start, i + 1)));
        } else if (depth === 0 && !/\s/.test(c)) {
            throw new Error("invalid_metadata");
        }
    }
    if (depth || quoted || result.length !== 2) throw new Error("invalid_metadata");
    return result;
}

function metadata(text) {
    var docs = documents(text);
    if (!docs[0] || !Array.isArray(docs[0].keyboards) || !docs[1]
        || docs[1].option !== "input:kb_file" || typeof docs[1].str !== "string")
        throw new Error("invalid_metadata");
    if (docs[1].str !== "" && docs[1].str !== "[[EMPTY]]")
        throw new Error("custom_keymap");
    var keyboards = docs[0].keyboards.filter(function(keyboard) { return keyboard && keyboard.main === true; });
    if (keyboards.length !== 1) throw new Error("main_keyboard_unknown");
    var keyboard = keyboards[0];
    var fields = ["rules", "model", "layout", "variant", "options"];
    for (var i = 0; i < fields.length; i++) {
        var value = keyboard[fields[i]];
        if (typeof value !== "string" || value.length > 4096 || /[\x00-\x1f\x7f]/.test(value))
            throw new Error("invalid_metadata");
    }
    var group = keyboard.active_layout_index;
    if (!keyboard.layout || !Number.isInteger(group) || group < 0 || group >= keyboard.layout.split(",").length)
        throw new Error("invalid_metadata");
    return {
        group: group + 1,
        command: ["timeout", "--kill-after=0.5s", "2s", "xkbcli", "compile-keymap",
            "--rules", keyboard.rules || "evdev", "--model", keyboard.model || "pc105",
            "--layout", keyboard.layout, "--variant", keyboard.variant, "--options", keyboard.options]
    };
}

function blockEnd(text, start) {
    var depth = 1;
    var quoted = false;
    var escaped = false;
    for (var i = start; i < text.length; i++) {
        var c = text[i];
        if (quoted) {
            if (escaped) escaped = false;
            else if (c === "\\") escaped = true;
            else if (c === '"') quoted = false;
        } else if (c === '"') quoted = true;
        else if (c === "{") depth++;
        else if (c === "}" && --depth === 0) return i;
    }
    throw new Error("unsupported_keymap");
}

function names(text, group) {
    // Compiler comments cannot carry syntax. Keep quoted strings intact.
    text = text.replace(/"(?:\\.|[^"\\])*"|\/\*[\s\S]*?\*\/|\/\/[^\n]*/g, function(part) {
        return part[0] === '"' ? part : " ";
    });
    var codesStart = /\bxkb_keycodes\b[^{}]*\{/.exec(text);
    var symbolsStart = /\bxkb_symbols\b[^{}]*\{/.exec(text);
    if (!codesStart || !symbolsStart) throw new Error("unsupported_keymap");
    var codesOffset = codesStart.index + codesStart[0].length;
    var symbolsOffset = symbolsStart.index + symbolsStart[0].length;
    var codesText = text.slice(codesOffset, blockEnd(text, codesOffset));
    var symbolsText = text.slice(symbolsOffset, blockEnd(text, symbolsOffset));
    var codes = Object.create(null);
    var pattern = /<([A-Za-z0-9_]+)>\s*=\s*([0-9]+)\s*;/g;
    var match;
    while ((match = pattern.exec(codesText)) !== null) codes[match[1]] = String(Number(match[2]));
    var result = Object.create(null);
    pattern = /\bkey\s+<([A-Za-z0-9_]+)>\s*\{/g;
    while ((match = pattern.exec(symbolsText)) !== null) {
        var end = blockEnd(symbolsText, pattern.lastIndex);
        var body = symbolsText.slice(pattern.lastIndex, end);
        pattern.lastIndex = end + 1;
        var symbols = new RegExp("\\bsymbols\\s*\\[\\s*(?:Group)?" + group + "\\s*\\]\\s*=\\s*\\[([^\\]]*)\\]").exec(body);
        // Unqualified shorthand is group one only. Never guess group wrapping.
        if (!symbols && group === 1 && !/\bsymbols\s*\[/.test(body))
            symbols = /^\s*\[([^\]]*)\]/.exec(body);
        if (!symbols || codes[match[1]] === undefined) continue;
        var symbol = symbols[1].split(",")[0].trim();
        if (/^[A-Za-z0-9_]+$/.test(symbol) && symbol !== "NoSymbol" && symbol !== "VoidSymbol")
            result[codes[match[1]]] = symbol;
    }
    return result;
}
