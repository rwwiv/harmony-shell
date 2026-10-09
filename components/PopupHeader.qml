import "PanelStyle.js" as Style
import QtQuick
import QtQuick.Controls.Basic as Controls

Controls.Control {
    id: root

    property alias title: titleLabel.text
    property alias subtitle: subtitleLabel.text
    property bool titleMonospace: false
    property bool singleLine: false
    property real trailingLayoutHeight: trailing.height
    property alias titleLabel: titleLabel
    property alias subtitleLabel: subtitleLabel
    property Component iconComponent: null
    property Component trailingComponent: null
    readonly property Item loadedTrailing: trailing.item as Item
    readonly property real trailingSpace: trailing.active ? trailing.width + Style.compactSpacing : 0
    readonly property var loadedIcon: iconLoader.item
    property real iconSlotSize: iconSize + 2 * Style.smallSpacing
    property real iconSlotHeight: iconSlotSize
    property real iconSize: 40
    property real iconTextSpacing: Style.smallSpacing
    // Icon-owned fixed family union, never the current state's painted bounds.
    property rect iconOpticalBounds: loadedIcon && loadedIcon.headerOpticalBounds !== undefined ? loadedIcon.headerOpticalBounds : Qt.rect(0, 0, 0, 0)
    property real iconOpticalGap: Style.popupHeaderOpticalGap
    property real subtitleSpacing: Style.smallSpacing
    readonly property real textOffset: iconComponent ? (iconOpticalBounds.width > 0 ? iconOpticalBounds.width * iconLoader.scale + iconOpticalGap : iconSlotSize + iconTextSpacing) : 0

    padding: 0
    horizontalPadding: 0
    leftPadding: 0
    implicitWidth: Math.max(titleLabel.implicitWidth, subtitleLabel.implicitWidth) + textOffset + leftPadding + rightPadding + trailingSpace
    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding

    contentItem: Item {
        implicitHeight: Math.max(iconLoader.active ? root.iconSlotHeight : 0, labels.implicitHeight, trailing.active ? root.trailingLayoutHeight : 0)

        Loader {
            id: trailing
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            active: root.trailingComponent !== null
            sourceComponent: root.trailingComponent
        }

        Item {
            objectName: "headerIconSlot"
            width: root.iconSlotSize
            height: root.iconSlotHeight
            anchors.verticalCenter: parent.verticalCenter
            Loader {
                id: iconLoader
                anchors.centerIn: parent
                // Align visible artwork, not its transparent native canvas, to
                // the same leading edge as the panel's body content.
                transform: Translate {
                    x: root.iconOpticalBounds.width > 0 ? -iconLoader.x - iconLoader.width / 2 - (root.iconOpticalBounds.x - iconLoader.width / 2) * iconLoader.scale : 0
                }
                active: root.iconComponent !== null
                sourceComponent: root.iconComponent
                // Keep artwork's native coordinate system and aspect ratio.
                scale: root.loadedIcon ? root.iconSize / Math.max(root.loadedIcon.implicitWidth, root.loadedIcon.implicitHeight, 1) : 1
            }
        }

        Item {
            id: labels
            objectName: "headerLabels"
            x: root.textOffset
            width: Math.max(0, parent.width - x - root.trailingSpace)
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: root.singleLine ? Math.max(titleLabel.implicitHeight, subtitleLabel.visible ? subtitleLabel.implicitHeight : 0) : titleLabel.implicitHeight + (subtitleLabel.visible ? root.subtitleSpacing + subtitleLabel.implicitHeight : 0)
            TextMetrics {
                id: titleMetrics
                text: root.title
                font: titleLabel.font
            }

            SelectableLabel {
                id: titleLabel

                width: root.singleLine ? Math.min(parent.width, Math.ceil(titleMetrics.advanceWidth)) : parent.width
                y: root.singleLine ? (parent.implicitHeight - height) / 2 : 0
                textFormat: Text.PlainText
                font.family: root.titleMonospace ? Style.fontFamily : root.font.family
                font.pixelSize: Style.headingSize
                color: PopupStyle.foreground
                wrapMode: root.singleLine ? Text.NoWrap : Text.WrapAnywhere
                clip: root.singleLine
            }

            SelectableLabel {
                id: subtitleLabel

                x: root.singleLine ? titleLabel.width + root.subtitleSpacing : 0
                y: root.singleLine ? (parent.implicitHeight - height) / 2 : titleLabel.height + root.subtitleSpacing
                width: root.singleLine ? Math.max(0, parent.width - x) : parent.width
                visible: text.length > 0
                textFormat: Text.PlainText
                font.pixelSize: Style.secondarySize
                color: PopupStyle.secondary
                wrapMode: root.singleLine ? Text.NoWrap : Text.Wrap
                clip: root.singleLine
            }
        }
    }
}
