import QtQuick
import "components"
import "components/PanelStyle.js" as Style

// Alpha-aware compositor blur supplies the wallpaper blur. This cached paint
// supplies its feathered coverage and tint, not another interactive surface.
Canvas {
    id: root
    property real fadeTop: Style.notificationHistoryFadeTop
    property real fadeLeft: Style.notificationHistoryFadeLeft
    property real fadeBottom: Style.notificationHistoryFadeBottom
    property color tint: PopupStyle.translucent(Qt.darker(PopupStyle.osdSolid, 1.1), Style.notificationHistoryBackdropOpacity)
    enabled: false
    renderTarget: Canvas.Image
    onAvailableChanged: if (available)
        requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onFadeTopChanged: requestPaint()
    onFadeLeftChanged: requestPaint()
    onFadeBottomChanged: requestPaint()
    onTintChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        if (!ctx) {
            console.warn("harmony-notifications: history backdrop context unavailable width=" + width + " height=" + height);
            return;
        }
        ctx.reset();
        ctx.clearRect(0, 0, width, height);
        if (width <= 0 || height <= 0)
            return;
        const left = Math.min(Math.max(0, fadeLeft), Math.max(0, width - 1));
        const vertical = Math.max(0, fadeTop) + Math.max(0, fadeBottom);
        const scale = Math.min(1, Math.max(0, height - 2) / Math.max(1, vertical));
        const top = Math.max(0, fadeTop) * scale;
        const bottom = Math.max(0, fadeBottom) * scale;
        const clear = Qt.rgba(tint.r, tint.g, tint.b, 0);

        ctx.fillStyle = tint;
        ctx.fillRect(left, top, width - left, height - top - bottom);
        if (left > 0) {
            const side = ctx.createLinearGradient(0, 0, left, 0);
            side.addColorStop(0, clear);
            side.addColorStop(1, tint);
            ctx.fillStyle = side;
            ctx.fillRect(0, top, left, height - top - bottom);
        }
        if (top > 0) {
            const upper = ctx.createLinearGradient(0, 0, 0, top);
            upper.addColorStop(0, clear);
            upper.addColorStop(1, tint);
            ctx.fillStyle = upper;
            ctx.fillRect(left, 0, width - left, top);
        }
        if (bottom > 0) {
            const lower = ctx.createLinearGradient(0, height - bottom, 0, height);
            lower.addColorStop(0, tint);
            lower.addColorStop(1, clear);
            ctx.fillStyle = lower;
            ctx.fillRect(left, height - bottom, width - left, bottom);
        }
        // Quarter-elliptical ramps meet each straight fade tangentially. Unlike
        // multiplying horizontal/vertical ramps, these round the left corners.
        for (const corner of [
            {
                y: top,
                height: top,
                start: -1
            },
            {
                y: height - bottom,
                height: bottom,
                start: 0
            }
        ]) {
            if (left <= 0 || corner.height <= 0)
                continue;
            ctx.save();
            ctx.translate(left, corner.y);
            ctx.scale(left, corner.height);
            const rounded = ctx.createRadialGradient(0, 0, 0, 0, 0, 1);
            rounded.addColorStop(0, tint);
            rounded.addColorStop(1, clear);
            ctx.fillStyle = rounded;
            ctx.fillRect(-1, corner.start, 1, 1);
            ctx.restore();
        }
    }
}
