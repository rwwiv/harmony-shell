.pragma library
.import "PanelStyle.js" as Style

// Discrete shades exported in Matugen's primary palette.
var primaryTones = Object.freeze([0, 5, 10, 15, 20, 25, 30, 35, 40, 50, 60, 70, 80, 90, 95, 98, 99, 100]);

function defaults() {
    return Object.freeze({
        surface: Object.freeze({color: String(Style.popupBase), opacity: Style.popupSurfaceOpacity}),
        list: Object.freeze({color: "#403c37", opacity: 0.60}),
        button: Object.freeze({normal: "#333230", hover: "#3e3d3a", focus: "#42413e", pressed: "#494845", disabled: "#2A2725", priority: "#5F5953", priorityHover: "#69635C", priorityPressed: "#746D66", opacity: 1}),
        text: Object.freeze({foreground: "#D1D4D1", secondary: "#B0B4AE", disabled: "#888F94", error: "#DE6E7C"}),
        accent: Object.freeze({color: "#777570", foreground: "#21201f", darkTone: 30, lightTone: 70}),
        attention: Object.freeze({color: "#F07083"}),
        edge: Object.freeze({color: "#b4bdc3", opacity: 0.10}),
        shadow: Object.freeze({color: "#000000", opacity: 0.10})
    });
}

// Official Zenbones light palette, keyed by the dark accent it replaces.
// https://github.com/zenbones-theme/zenbones.nvim/blob/8304d8df9b823ff11e103afa62f38c39f534abe6/extras/alacritty/zenbones_light.toml
var lightAccents = Object.freeze({
    "#e8838f": "#A8334C", "#8bae68": "#4F6C31", "#d68c67": "#944927",
    "#61abda": "#286486", "#cf86c1": "#88507D", "#65b8c1": "#3B8992"
});

// Light desktop preference: dark text on Zenbones light surfaces. Opacity
// settings carry over; the accent becomes its Zenbones light counterpart, or
// lightAccent when the caller already resolved one.
function light(palette, lightAccent) {
    if (!palette)
        return palette;
    const accent = String(palette.accent.color).toLowerCase();
    return Object.freeze({
        mode: "light",
        surface: Object.freeze({color: Style.lightSurface, opacity: Math.min(palette.surface.opacity, Style.lightPopupSurfaceOpacity)}),
        list: Object.freeze({color: "#E4DFDD", opacity: palette.list.opacity}),
        button: Object.freeze({normal: "#E2DCDA", hover: "#DED8D5", focus: "#D4CCC9", pressed: "#CCC3BF", disabled: "#E8E4E2", priority: "#CFC1BA", priorityHover: "#C6B6AE", priorityPressed: "#BCAAA1", opacity: palette.button.opacity}),
        text: Object.freeze({foreground: "#2C363C", secondary: "#4F5E68", disabled: "#8E979C", error: "#A8334C"}),
        accent: Object.freeze(lightAccent ? Object.assign({}, palette.accent, lightAccent) : Object.assign({}, palette.accent, {color: lightAccents[accent] || palette.accent.color, foreground: "#F0EDEC"})),
        attention: Object.freeze({color: "#94253E"}),
        edge: Object.freeze({color: "#2C363C", opacity: 0.10}),
        shadow: Object.freeze({color: "#000000", opacity: 0.12})
    });
}

// Shown until the first matugen result arrives (Zenbones dark green).
var dynamicFallback = Object.freeze({dark: {color: "#8BAE68", foreground: "#21201f"}, light: {color: "#4F6C31", foreground: "#F0EDEC"}});

function validAccent(accent) {
    const hex = value => typeof value === "string" && /^#[0-9a-f]{6}$/i.test(value);
    return !!accent && hex(accent.color) && hex(accent.foreground);
}

function validTones(tones) {
    return !!tones && [tones.dark, tones.light].every(validAccent);
}

// The palette Harmony draws with: accent "dynamic" takes matugen's colors for
// the wallpaper (dynamic: the DynamicAccent tone sets, or null before the first
// result), then a light desktop swaps in the light palette.
function resolve(palette, lightScheme, dynamic) {
    if (!palette)
        return palette;
    if (palette.accent.color !== "dynamic")
        return lightScheme ? light(palette) : palette;
    const mode = lightScheme ? "light" : "dark";
    const tone = lightScheme ? palette.accent.lightTone : palette.accent.darkTone;
    const primary = typeof tone === "number" ? dynamic?.primary?.[tone] : null;
    // Until an old cache is refreshed, keep its Material shade available.
    const material = dynamic?.material?.[mode];
    const named = tone === "zenbones" ? dynamic?.zenbones?.[mode] : material;
    const pick = validAccent(primary) ? primary : validAccent(named) ? named : dynamicFallback[mode];
    // A surface-facing mark needs the Material role's contrast, not the fill tone.
    const ink = validAccent(material) ? material : dynamicFallback[mode];
    const accent = {color: pick.color, foreground: pick.foreground, ink: ink.color, inkForeground: ink.foreground};
    if (lightScheme)
        return light(palette, accent);
    return Object.freeze(Object.assign({}, palette, {accent: Object.freeze(Object.assign({}, palette.accent, accent))}));
}
