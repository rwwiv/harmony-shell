.pragma library
.import "KeybindsModel.js" as Model

// Translate before handing bindings to presentation. Dispatcher and argument
// distinguish otherwise identical shortcuts here, but never leave the adapter.
function translate(text) {
    if (typeof text !== "string" || text.length > Model.maxBytes || Model.byteLength(text) > Model.maxBytes)
        throw new Error("Binding response too large");
    const source = JSON.parse(text);
    if (!Array.isArray(source) || source.length > Model.maxBindings)
        throw new Error("Invalid binding list");
    const result = [];
    const seen = new Set();
    const modifiers = [[64, "Super"], [4, "Ctrl"], [8, "Alt"], [1, "Shift"], [2, "Caps Lock"], [16, "Mod2"], [32, "Mod3"], [128, "Mod5"]];
    for (const native of source) {
        if (!native || typeof native !== "object" || Array.isArray(native))
            throw new Error("Invalid binding data");
        const description = typeof native.description === "string" ? native.description.trim() : "";
        const key = typeof native.key === "string" ? native.key : "";
        if (!description || /^Observe Harmony /i.test(description) || /^switch:/i.test(key))
            continue;
        const code = /^code:[0-9]+$/.test(key) ? Number(key.slice(5))
            : !key && Number.isInteger(native.keycode) && native.keycode > 0 ? native.keycode : null;
        if (!key && code === null && native.catch_all !== true)
            continue;
        if (!Number.isInteger(native.modmask) || native.modmask < 0 || native.modmask > 255)
            throw new Error("Invalid modifier mask");
        const context = typeof native.submap === "string" ? native.submap.trim() : "";
        const binding = {
            key: code !== null ? "" : key || "Any key",
            code: code,
            modifiers: modifiers.filter(pair => native.modmask & pair[0]).map(pair => pair[1]),
            description: description,
            context: context,
            release: native.release === true, hold: native.longPress === true,
            repeat: native.repeat === true, drag: native.mouse === true
        };
        const identity = JSON.stringify([binding, native.dispatcher, native.arg]);
        if (!seen.has(identity)) {
            seen.add(identity);
            result.push(binding);
        }
    }
    return result;
}
