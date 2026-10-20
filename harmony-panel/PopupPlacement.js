// The nearest button/section declaration wins; unannotated consumers keep right alignment.
function alignmentFor(item) {
    for (let current = item; current; current = current.parent) {
        if (current.popupAlignment !== undefined)
            return current.popupAlignment;
    }
    return "right";
}

function alignedRightMargin(screenWidth, triggerScreenRight, triggerWidth, popupWidth, alignment) {
    const inset = 8;
    const factor = alignment === "left" ? 1 : alignment === "center" ? 0.5 : 0;
    const desiredRight = triggerScreenRight + (triggerWidth - popupWidth) * factor;
    return Math.max(inset, Math.min(Math.max(inset, screenWidth - popupWidth - inset), desiredRight));
}

// Position above a bottom bar. Coordinates are logical pixels; the trigger's
// right edge is relative to the bar, not to the full screen.
function aboveBottomBar(screenWidth, screenHeight, barWidth, barHeight, barLeft, barRight, barBottom, anchoredLeft, anchoredRight, triggerRight, popupWidth, popupHeight, gap, triggerWidth = 0, alignment = "right") {
    const inset = 8;
    const barScreenRight = anchoredRight ? barRight : anchoredLeft ? screenWidth - barLeft - barWidth : (screenWidth - barWidth) / 2;
    return {
        right: alignedRightMargin(screenWidth, barScreenRight + barWidth - triggerRight, triggerWidth, popupWidth, alignment),
        bottom: Math.max(inset, Math.min(Math.max(inset, screenHeight - popupHeight - inset), barBottom + barHeight + gap))
    };
}

// Normal exclusion already accounts for reservedHeight. Only the remaining
// bar height belongs in the popup margin; other bars' reservations stay native.
function unreservedOffset(barHeight, reservedHeight) {
    return Math.max(0, barHeight - Math.max(0, reservedHeight));
}

function belowTopBar(screenWidth, barWidth, barRight, triggerRight, popupWidth, barHeight, reservedHeight, gap, triggerWidth = 0, alignment = "right") {
    return {
        right: alignedRightMargin(screenWidth, barRight + barWidth - triggerRight, triggerWidth, popupWidth, alignment),
        top: unreservedOffset(barHeight, reservedHeight) + gap
    };
}

// Root frame stays stationary. Tiny displays overlap rather than leave the screen.
function childLeft(screenWidth, rootLeft, rootWidth, childWidth, gap = 12) {
    const left = rootLeft - gap - childWidth;
    const right = rootLeft + rootWidth + gap;
    const preferLeft = rootLeft + rootWidth / 2 >= screenWidth / 2;
    const fits = x => x >= 8 && x + childWidth <= screenWidth - 8;
    const preferred = preferLeft ? left : right;
    const alternate = preferLeft ? right : left;
    const desired = fits(preferred) ? preferred : fits(alternate) ? alternate : preferred;
    return Math.max(0, Math.min(Math.max(0, screenWidth - childWidth), desired));
}

// Share the actual child placement with native-layer disambiguation. A root
// near the left edge can put its child on the right, despite the helper's name.
function childSide(screenWidth, rootRight, rootWidth, childLeft) {
    return childLeft < screenWidth - rootRight - rootWidth ? "left" : "right";
}
