pragma ComponentBehavior: Bound
import QtQuick
import "../harmony-panel" as Panel
import "../harmony-panel/AudioIcons.js" as AudioIcons
import "PanelStyle.js" as Style

PopupActionRow {
    id: root

    property bool heading: false
    property real cornerScale: PopupStyle.cornerScale
    property string iconProfile: "ripple"
    property string iconFontFamily: AudioIcons.fontFamily(iconProfile)
    readonly property string chevronKind: expanded ? "up" : "down"

    disclosure: true
    tonal: false
    font.pixelSize: heading ? Style.groupHeadingSize : Style.contentSize
    font.weight: heading ? Style.groupHeadingWeight : Font.Normal
    cornerRadius: Style.popupInnerRadius * cornerScale
    background.x: -Style.popupQuietPaintInsetX
    background.width: width + 2 * Style.popupQuietPaintInsetX
    trailingComponent: Component {
        Panel.UtilityIcon {
            objectName: "disclosureChevron"
            profile: root.iconProfile
            kind: root.chevronKind
            fontFamily: root.iconFontFamily
            color: root.textColor
        }
    }
}
