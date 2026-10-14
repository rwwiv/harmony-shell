.pragma library

// One cubic per corner approximates the launcher's fourth-power superellipse.
function path(x, y, w, h, r) {
    w = Math.max(0, w);
    h = Math.max(0, h);
    r = Math.max(0, Math.min(r, w / 2, h / 2));
    const a = r * 0.0909;
    const right = x + w;
    const bottom = y + h;
    return `M ${x + r} ${y} L ${right - r} ${y}`
        + ` C ${right - a} ${y} ${right} ${y + a} ${right} ${y + r}`
        + ` L ${right} ${bottom - r}`
        + ` C ${right} ${bottom - a} ${right - a} ${bottom} ${right - r} ${bottom}`
        + ` L ${x + r} ${bottom}`
        + ` C ${x + a} ${bottom} ${x} ${bottom - a} ${x} ${bottom - r}`
        + ` L ${x} ${y + r}`
        + ` C ${x} ${y + a} ${x + a} ${y} ${x + r} ${y} Z`;
}
