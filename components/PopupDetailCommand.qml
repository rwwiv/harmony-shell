import QtQuick
import "PanelStyle.js" as Style

// Compact local command with the shared command's focus and activation policy.
PopupCommand {
    minimumTargetHeight: quiet ? Style.popupDetailTargetHeight : Style.popupButtonHeight
    paintVerticalInset: quiet ? (Style.popupDetailTargetHeight - Style.popupDetailPaintHeight) / 2 : 0
    paintRadius: quiet ? Style.popupDetailRadius : Style.popupButtonRadius
    leftPadding: quiet ? 0 : Style.popupDetailInset
    rightPadding: quiet ? 0 : Style.popupDetailInset
    topPadding: 4
    bottomPadding: 4
    implicitWidth: contentItem.implicitWidth + leftPadding + rightPadding
    font.pixelSize: Style.popupDetailTextSize
}
