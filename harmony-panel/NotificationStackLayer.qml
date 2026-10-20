import QtQuick
import "components/PanelStyle.js" as Style

// Cut covered rounded silhouettes out of the tier, not its rectangular bounds.
// This preserves the tucked-under corners without accumulating translucent fill.
Canvas {
    id: root
    property color color: "transparent"
    property color edge: "transparent"
    property real radius: 0
    property var covers: []
    enabled: false
    renderTarget: Canvas.Image
    onAvailableChanged: if (available)
        requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onColorChanged: requestPaint()
    onEdgeChanged: requestPaint()
    onRadiusChanged: requestPaint()
    onCoversChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        if (!ctx) {
            console.warn("harmony-notifications: stack layer context unavailable width=" + width + " height=" + height);
            return;
        }
        ctx.reset();
        ctx.clearRect(0, 0, width, height);
        if (width <= 0 || height <= 0)
            return;
        const inset = Style.osdBorderWidth / 2;
        const r = Math.max(0, radius - inset);
        ctx.beginPath();
        ctx.roundedRect(inset, inset, Math.max(0, width - 2 * inset), Math.max(0, height - 2 * inset), r, r);
        ctx.fillStyle = color;
        ctx.fill();
        // Replace the fill at the edge instead of compositing a second alpha
        // over it. Border opacity belongs to osdEdge, not the tier's tint.
        ctx.globalCompositeOperation = "copy";
        ctx.strokeStyle = edge;
        ctx.lineWidth = Style.osdBorderWidth;
        ctx.stroke();
        ctx.globalCompositeOperation = "destination-out";
        ctx.fillStyle = "white";
        for (const cover of covers) {
            ctx.beginPath();
            ctx.roundedRect(cover.x, cover.y, cover.width, cover.height, cover.radius, cover.radius);
            ctx.fill();
        }
    }
}
