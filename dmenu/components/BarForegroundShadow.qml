import QtQuick
import QtQuick.Effects

// Waybar's 0 1px 2px rgba(0, 0, 0, 0.4), approximated by Qt's blur kernel.
// Render a shadow-only copy behind an unlayered foreground. MultiEffect's
// combined shadow pass also darkens antialiased source edges; a separate copy
// leaves native text, curve rendering, and existing alpha masks untouched.
MultiEffect {
    x: source ? source.x : 0
    y: source ? source.y + 1 : 0
    width: source ? source.width : 0
    height: source ? source.height : 0
    colorization: 1
    colorizationColor: "black"
    // Dark ink on the light bar casts no shadow. Gated here because callers
    // bind visible themselves; a caller's opacity is a multiplier (layer).
    opacity: PopupStyle.barShadowEnabled ? 0.4 : 0
    blurEnabled: true
    blur: 1
    blurMax: 2
    blurMultiplier: 0
    autoPaddingEnabled: true
}
