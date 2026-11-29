.pragma library

function contains(rect, x, y) {
    return x >= rect.x && y >= rect.y && x < rect.x + rect.width && y < rect.y + rect.height;
}

function intersection(a, b) {
    const x = Math.max(a.x, b.x);
    const y = Math.max(a.y, b.y);
    return { x: x, y: y, width: Math.max(0, Math.min(a.x + a.width, b.x + b.width) - x), height: Math.max(0, Math.min(a.y + a.height, b.y + b.height) - y) };
}

function region(x1, y1, x2, y2) {
    return { x: Math.floor(Math.min(x1, x2)), y: Math.floor(Math.min(y1, y2)), width: Math.max(1, Math.ceil(Math.max(x1, x2)) - Math.floor(Math.min(x1, x2))), height: Math.max(1, Math.ceil(Math.max(y1, y2)) - Math.floor(Math.min(y1, y2))) };
}

function grabDimension(pixels, devicePixelRatio) {
    const target = Math.max(1, Math.round(pixels / devicePixelRatio));
    return Math.round(target * devicePixelRatio) < pixels ? target + 1 : target;
}

function readoutScreenName(screens, target) {
    if (!screens.length)
        return "";
    const centerX = target.x + target.width / 2;
    const centerY = target.y + target.height / 2;
    const centered = screens.find(screen => contains(screen, centerX, centerY));
    if (centered)
        return centered.name;

    // A spanning selection can have its center in a gap between displays.
    let best = screens[0];
    let bestArea = -1;
    let bestDistance = Infinity;
    for (const screen of screens) {
        const overlap = intersection(target, screen);
        const area = overlap.width * overlap.height;
        const dx = centerX - Math.max(screen.x, Math.min(screen.x + screen.width, centerX));
        const dy = centerY - Math.max(screen.y, Math.min(screen.y + screen.height, centerY));
        const distance = dx * dx + dy * dy;
        if (area > bestArea || (area === bestArea && distance < bestDistance)) {
            best = screen;
            bestArea = area;
            bestDistance = distance;
        }
    }
    return best.name;
}

function readoutPlacement(target, screen, width, height, outside, preferredSide, gap, inset) {
    const centerX = target.x + target.width / 2;
    const centerY = target.y + target.height / 2;
    const minX = screen.x + inset;
    const minY = screen.y + inset;
    const maxX = Math.max(minX, screen.x + screen.width - width - inset);
    const maxY = Math.max(minY, screen.y + screen.height - height - inset);
    function clamp(point) {
        return { x: Math.max(minX, Math.min(maxX, point.x)), y: Math.max(minY, Math.min(maxY, point.y)), width: width, height: height };
    }
    function local(point, isOutside) {
        return { x: point.x - screen.x, y: point.y - screen.y, outside: isOutside };
    }
    const centered = clamp({ x: centerX - width / 2, y: centerY - height / 2 });
    if (!outside)
        return local(centered, false);

    const candidates = {
        above: { x: centerX - width / 2, y: target.y - height - gap },
        below: { x: centerX - width / 2, y: target.y + target.height + gap },
        right: { x: target.x + target.width + gap, y: centerY - height / 2 },
        left: { x: target.x - width - gap, y: centerY - height / 2 }
    };
    const sides = preferredSide === "below" ? ["below", "above", "right", "left"] : ["above", "below", "right", "left"];
    for (const side of sides) {
        const candidate = clamp(candidates[side]);
        const overlap = intersection(candidate, target);
        if (overlap.width === 0 || overlap.height === 0)
            return local(candidate, true);
    }
    // A near-fullscreen region leaves no clear edge: visibility takes priority.
    return local(centered, false);
}
