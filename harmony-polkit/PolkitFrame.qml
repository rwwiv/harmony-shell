import "../harmony-panel/components"
import "../harmony-panel/components/PanelStyle.js" as Style

// Fill the native client rectangle. Hyprland owns rounding, border and blur;
// there is no second QML outline, shadow, or transparent perimeter.
PanelPopupFrame {
    variant: "osd"
    compositorDecorated: true
    color: PopupStyle.translucent(PopupStyle.osdSurface, 0.92)
    radius: 0
    implicitWidth: 260
    contentPadding: Style.outerInset
    contentMotionEnabled: false
}
