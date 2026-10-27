pragma ComponentBehavior: Bound
import "PanelStyle.js" as Style
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Templates as Templates

Controls.Control {
    id: root

    property alias title: headerTitleLabel.text
    property alias subtitle: headerSubtitleLabel.text
    property bool titleMonospace: false
    property bool navigationAnimationsEnabled: true
    property string navigation: ""
    property string backName: "Back"
    property string previousName: "Previous"
    property string nextName: "Next"
    property string previousDescription: ""
    property string nextDescription: ""
    property string titleFitText: title
    property alias status: headerSubtitleLabel.text
    signal backRequested
    signal previousRequested
    signal nextRequested
    property real trailingLayoutHeight: cluster.height
    property alias titleLabel: headerTitleLabel
    property alias subtitleLabel: headerSubtitleLabel
    property Component iconComponent: null
    property Component trailingComponent: null
    property Component stateControlComponent: null
    property Component overflowComponent: null
    readonly property Item loadedStateControl: stateControl.item as Item
    readonly property Item loadedOverflow: overflow.item as Item
    readonly property Item loadedTrailing: loadedOverflow ?? loadedStateControl ?? trailing.item as Item
    readonly property var trailingForInk: loadedTrailing
    readonly property var lastInkItem: trailingForInk && trailingForInk.overflow !== undefined ? trailingForInk.overflow : trailingForInk
    readonly property real trailingInkInset: lastInkItem && lastInkItem.inkInsetEnd !== undefined ? lastInkItem.inkInsetEnd : 0
    readonly property real trailingSpace: cluster.width > 0 ? Math.max(0, cluster.width - trailingInkInset) + Style.compactSpacing : 0
    readonly property var loadedIcon: iconLoader.item
    readonly property Templates.Control backControl: navigationLoader.item ? (navigationLoader.item as Item).children[0] as Templates.Control : null
    property real iconSlotSize: iconSize + 2 * Style.smallSpacing
    property real iconSlotHeight: iconSlotSize
    property real iconSize: 40
    property real iconTextSpacing: Style.smallSpacing
    // Icon-owned fixed family union, never the current state's painted bounds.
    property rect iconOpticalBounds: loadedIcon && loadedIcon.headerOpticalBounds !== undefined ? loadedIcon.headerOpticalBounds : Qt.rect(0, 0, 0, 0)
    property real iconOpticalGap: Style.popupHeaderOpticalGap
    property real subtitleSpacing: Style.compactSpacing
    readonly property real textOffset: navigation.length ? (navigation === "sequence" ? 2 : 1) * Style.popupTrailingActionWidth - Style.popupChevronInkInset + Style.compactSpacing : iconComponent ? (iconOpticalBounds.width > 0 ? iconOpticalBounds.width * iconLoader.scale + iconOpticalGap : iconSlotSize + iconTextSpacing) : 0
    readonly property bool statusInline: headerSubtitleLabel.visible && Math.ceil(fitMetrics.advanceWidth) + subtitleSpacing + Math.ceil(statusMetrics.advanceWidth) + headerSubtitleLabel.leftPadding + headerSubtitleLabel.rightPadding <= labels.width

    padding: 0
    horizontalPadding: 0
    leftPadding: 0
    implicitWidth: Math.max(headerTitleLabel.implicitWidth, headerSubtitleLabel.implicitWidth) + textOffset + leftPadding + rightPadding + trailingSpace
    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding

    contentItem: Item {
        implicitHeight: Math.max(iconLoader.active ? root.iconSlotHeight : 0, navigationLoader.active ? Style.popupTrailingActionWidth : 0, labels.implicitHeight, cluster.width > 0 ? root.trailingLayoutHeight : 0)

        Row {
            id: cluster

            spacing: Style.compactSpacing
            readonly property int members: (trailing.active ? 1 : 0) + (stateControl.active ? 1 : 0) + (overflow.active ? 1 : 0)
            width: (trailing.active ? trailing.width : 0) + (stateControl.active ? stateControl.width : 0) + (overflow.active ? overflow.width : 0) + Math.max(0, members - 1) * spacing
            anchors.right: parent.right
            anchors.rightMargin: -root.trailingInkInset
            anchors.verticalCenter: parent.verticalCenter
            Loader {
                id: trailing
                active: root.trailingComponent !== null
                visible: active
                sourceComponent: root.trailingComponent
            }
            Loader {
                id: stateControl
                active: root.stateControlComponent !== null
                visible: active
                sourceComponent: root.stateControlComponent
            }
            Loader {
                id: overflow
                active: root.overflowComponent !== null
                visible: active
                sourceComponent: root.overflowComponent
            }
        }

        Loader {
            id: navigationLoader

            x: -Style.popupChevronInkInset
            anchors.verticalCenter: parent.verticalCenter
            active: root.navigation.length > 0
            sourceComponent: Component {
                Row {
                    PopupIconButton {
                        id: previousButton
                        animationsEnabled: root.navigationAnimationsEnabled
                        objectName: "headerPrevious"
                        kind: "previous"
                        name: root.navigation === "back" ? root.backName : root.previousName
                        description: root.navigation === "back" ? "" : root.previousDescription
                        tooltip.text: root.navigation === "back" ? "Back" : name
                        onClicked: root.navigation === "back" ? root.backRequested() : root.previousRequested()
                        contentItem: Item {
                            UtilityIcon {
                                anchors.centerIn: parent
                                kind: "left"
                                color: previousButton.textColor
                            }
                        }
                    }
                    PopupIconButton {
                        id: nextButton
                        animationsEnabled: root.navigationAnimationsEnabled
                        objectName: "headerNext"
                        visible: root.navigation === "sequence"
                        kind: "next"
                        name: root.nextName
                        description: root.nextDescription
                        onClicked: root.nextRequested()
                        contentItem: Item {
                            UtilityIcon {
                                anchors.centerIn: parent
                                kind: "right"
                                color: nextButton.textColor
                            }
                        }
                    }
                }
            }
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
                active: root.iconComponent !== null && !root.navigation.length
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
            implicitHeight: root.statusInline ? Math.max(headerTitleLabel.implicitHeight, headerSubtitleLabel.implicitHeight) : headerTitleLabel.implicitHeight + (headerSubtitleLabel.visible ? root.subtitleSpacing + headerSubtitleLabel.implicitHeight : 0)
            TextMetrics {
                id: titleMetrics
                text: root.title
                font: headerTitleLabel.font
            }

            SelectableLabel {
                id: headerTitleLabel

                width: root.statusInline ? Math.min(parent.width, Math.ceil(titleMetrics.advanceWidth)) : parent.width
                y: root.statusInline ? (parent.implicitHeight - height) / 2 : 0
                textFormat: Text.PlainText
                font.family: root.titleMonospace ? Style.monospaceFontFamily : root.font.family
                font.pixelSize: Style.headingSize
                color: PopupStyle.foreground
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }

            SelectableLabel {
                id: headerSubtitleLabel

                x: root.statusInline ? headerTitleLabel.width + root.subtitleSpacing : 0
                y: root.statusInline ? (parent.implicitHeight - height) / 2 : headerTitleLabel.height + root.subtitleSpacing
                width: Math.max(0, parent.width - x)
                visible: text.length > 0
                textFormat: Text.PlainText
                font.pixelSize: Style.secondarySize
                color: PopupStyle.secondary
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }
        }
    }
    TextMetrics {
        id: fitMetrics
        text: root.titleFitText
        font: headerTitleLabel.font
    }
    TextMetrics {
        id: statusMetrics
        text: root.status
        font: headerSubtitleLabel.font
    }
}
