.pragma library
.import "components/PanelStyle.js" as Style

function phaseOffset(coordinate, reference, devicePixelRatio) {
    const delta = (reference - coordinate) * devicePixelRatio;
    return (delta - Math.floor(delta + 0.5)) / devicePixelRatio;
}

function pixelPosition(coordinate, devicePixelRatio) {
    return devicePixelRatio > 0 ? Math.round(coordinate * devicePixelRatio) / devicePixelRatio : coordinate;
}

function pixelExtent(extent, devicePixelRatio) {
    return devicePixelRatio > 0 ? Math.ceil(extent * devicePixelRatio) / devicePixelRatio : extent;
}

// Match the normal OSD's paint origin inside its integral, padded native host.
// Correct only the resting origin, never quantize animation or scroll travel.
function offset(origin, sizeBoost, devicePixelRatio) {
    if (!Number.isFinite(devicePixelRatio) || devicePixelRatio <= 0)
        return {x: 0, y: 0};
    const scale = Style.osdSizeScale * sizeBoost;
    const width = Style.osdWidth * scale;
    const height = Style.osdHeight * scale;
    const hostWidth = Math.ceil(Math.max(Style.osdWidth, Style.osdMutedWidth) * scale) + 2 * Style.osdSurfacePadding;
    const hostHeight = Math.ceil(Math.max(Style.osdHeight, Style.osdMutedHeight) * scale) + 2 * Style.osdSurfacePadding;
    return {
        x: phaseOffset(origin.x, (hostWidth - width) / 2, devicePixelRatio),
        y: phaseOffset(origin.y, (hostHeight - height) / 2, devicePixelRatio)
    };
}
