import "components"
import "components/PanelStyle.js" as Style

PanelPopupFrame {
    color: PopupStyle.sessionSurface
    // The tile row sets the card's width. Horizontal focus rings use the
    // frame's feedback clearance, as the former full-width rows did.
    implicitWidth: Math.max(Style.popupWidth, (menu ? menu.implicitWidth : 0) + 2 * contentPadding)
    contentPadding: Style.sessionOuterInset
    // SessionMenu reserves focus-ring clearance inside its own vertical padding.
    // Share the existing margin rather than adding it to the resting card.
    verticalContentPadding: contentPadding - (menu && "topPadding" in menu ? menu.topPadding : 0)
}
