import "PanelStyle.js" as Style

// Quiet identity header; artwork and commands retain independent hit geometry.
PopupTitle {
    singleLine: true
    // Switch targets extend 6px into the frame inset/body gap; paint aligns
    // with the same 32px header row as icon-only and overflow-only panels.
    trailingLayoutHeight: Math.min(32, loadedTrailing ? loadedTrailing.height : 0)
    iconSize: Style.popupCompactHeaderIconSize
    iconSlotSize: Style.popupCompactHeaderIconSlot
    iconSlotHeight: Style.popupCompactHeaderIconHeight
    iconTextSpacing: Style.smallSpacing
    iconOpticalGap: Style.smallSpacing
    subtitleSpacing: Style.compactSpacing
    titleLabel.font.pixelSize: Style.popupCompactHeaderTextSize
    titleLabel.font.bold: false
}
