.pragma library

function bounds(item, relativeTo) {
    const start = item.mapToItem(relativeTo, 0, 0);
    const end = item.mapToItem(relativeTo, item.width, item.height);
    return { left: start.x, top: start.y, right: end.x, bottom: end.y };
}

function inset(test, item, background, horizontal, vertical) {
    const rect = bounds(item, background);
    const epsilon = 0.5;
    test.verify(rect.left >= horizontal - epsilon && rect.right <= background.width - horizontal + epsilon,
                item.objectName + " horizontal inset: " + JSON.stringify(rect));
    test.verify(rect.top >= vertical - epsilon && rect.bottom <= background.height - vertical + epsilon,
                item.objectName + " vertical inset: " + JSON.stringify(rect));
}

function gap(test, first, second, parent, minimum, vertical) {
    const a = bounds(first, parent);
    const b = bounds(second, parent);
    const actual = vertical ? b.top - a.bottom : b.left - a.right;
    test.verify(actual >= minimum - 0.5, first.objectName + " → " + second.objectName + " gap: " + actual);
}
