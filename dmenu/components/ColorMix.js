.pragma library

// Accept both QML color properties and static palette strings. Channels mix
// premultiplied, so a transparent endpoint ("transparent" is black at zero
// alpha) contributes no color: a fade-in never passes through dark grays.
function mix(from, to, amount) {
    if (typeof from === "string") from = Qt.color(from);
    if (typeof to === "string") to = Qt.color(to);
    const alpha = from.a + (to.a - from.a) * amount;
    if (alpha <= 0)
        return Qt.rgba(0, 0, 0, 0);
    const channel = (f, t) => (f * from.a + (t * to.a - f * from.a) * amount) / alpha;
    return Qt.rgba(channel(from.r, to.r), channel(from.g, to.g), channel(from.b, to.b), alpha);
}

// WCAG relative luminance of an opaque color.
function luminance(color) {
    if (typeof color === "string") color = Qt.color(color);
    const channel = c => c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    return 0.2126 * channel(color.r) + 0.7152 * channel(color.g) + 0.0722 * channel(color.b);
}

function contrast(a, b) {
    const la = luminance(a), lb = luminance(b);
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
}

// The color itself if it already reaches `ratio` against `background`; otherwise
// the least mix toward white (dark backgrounds) or black (light ones) that does.
function readable(color, background, ratio) {
    if (typeof color === "string") color = Qt.color(color);
    if (contrast(color, background) >= ratio)
        return color;
    const target = luminance(background) < 0.18 ? Qt.rgba(1, 1, 1, 1) : Qt.rgba(0, 0, 0, 1);
    for (let step = 1; step <= 20; step++) {
        const candidate = mix(color, target, step / 20);
        if (contrast(candidate, background) >= ratio)
            return candidate;
    }
    return target;
}
