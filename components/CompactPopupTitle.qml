import "PanelStyle.js" as Style

// Quiet identity header; artwork and commands retain independent hit geometry.
PopupTitle {
    // Switch targets extend 6px into the frame inset/body gap; paint aligns
    // with the same 32px header row as icon-only and overflow-only panels.
    trailingLayoutHeight: Math.min(32, loadedTrailing ? loadedTrailing.height : 0)
    iconSize: Style.popupCompactHeaderIconSize
    nativeIcon: true
    fixedIconColumn: true
    iconScale: nativeIcon ? 1 : Style.popupCompactHeaderIconScale
    iconSlotSize: nativeIcon ? (loadedIcon ? loadedIcon.implicitWidth : 0) : Style.popupCompactHeaderIconSlot * iconScale
    iconSlotHeight: Style.popupCompactHeaderIconHeight
    iconTextSpacing: nativeIcon ? Style.spaceRelated : Style.popupTitleIconGap
    iconOpticalGap: iconTextSpacing
    subtitleSpacing: Style.compactSpacing
    titleLabel.font.pixelSize: Style.popupCompactHeaderTextSize
    titleLabel.font.bold: false
}
