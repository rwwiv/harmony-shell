import QtQuick
import QtQuick.Effects
import "PanelStyle.js" as Style

// Light-theme separation for floating surfaces (OSD, notifications, launcher):
// a crisp ink lip offset below the card (PanelStyle's lightShadow* values).
// Nothing on dark.
RectangularShadow {
    visible: PopupStyle.light
    blur: Style.lightShadowBlur
    spread: Style.lightShadowSpread
    offset.x: 0
    offset.y: Style.lightShadowOffset
    color: PopupStyle.floatShadow
}
