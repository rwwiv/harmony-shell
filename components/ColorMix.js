.pragma library

// Accept both QML color properties and static palette strings.
function mix(from, to, amount) {
    if (typeof from === "string") from = Qt.color(from);
    if (typeof to === "string") to = Qt.color(to);
    return Qt.rgba(from.r + (to.r - from.r) * amount,
                   from.g + (to.g - from.g) * amount,
                   from.b + (to.b - from.b) * amount,
                   from.a + (to.a - from.a) * amount);
}
