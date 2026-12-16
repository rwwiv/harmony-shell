pragma ComponentBehavior: Bound
import QtQuick
import "PanelStyle.js" as Style

PopupActionRow {
    id: root

    property bool heading: false
    property real cornerScale: PopupStyle.cornerScale
    readonly property string chevronKind: expanded ? "up" : "down"

    disclosure: true
    tonal: false
    font.pixelSize: heading ? Style.groupHeadingSize : Style.contentSize
    font.weight: heading ? Style.groupHeadingWeight : Font.Normal
    cornerRadius: Style.popupInnerRadius * cornerScale
    background.x: -Style.popupQuietPaintInsetX
    background.width: width + 2 * Style.popupQuietPaintInsetX
    trailingComponent: Component {
        UtilityIcon {
            objectName: "disclosureChevron"
            kind: root.chevronKind
            color: root.textColor
        }
    }
}
