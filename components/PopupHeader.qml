pragma ComponentBehavior: Bound
import "PanelStyle.js" as Style
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Templates as Templates

Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property var adwaita: null

    property alias title: headerTitleLabel.text
    property alias subtitle: headerSubtitleLabel.text
    property bool titleMonospace: false
    property bool navigationAnimationsEnabled: true
    property string navigation: ""
    readonly property bool centeredNavigation: navigation === "centered"
    readonly property int navigationSize: centeredNavigation ? 38 : Style.popupTrailingActionWidth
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
    readonly property var loadedNavigation: navigationLoader.item
    readonly property Templates.Control backControl: loadedNavigation?.backControl ?? null
    readonly property Templates.Control nextControl: loadedNavigation?.nextControl ?? null
    property real iconSlotSize: iconSize + 2 * Style.smallSpacing
    property real iconSlotHeight: iconSlotSize
    property real iconSize: 40
    property real iconTextSpacing: Style.smallSpacing
    // Icon-owned fixed family union, never the current state's painted bounds.
    property rect iconOpticalBounds: loadedIcon && loadedIcon.headerOpticalBounds !== undefined ? loadedIcon.headerOpticalBounds : Qt.rect(0, 0, 0, 0)
    property bool fixedIconColumn: false
    property bool nativeIcon: false
    property real iconScale: loadedIcon ? iconSize / Math.max(loadedIcon.implicitWidth, loadedIcon.implicitHeight, 1) : 1
    property real iconOpticalGap: Style.popupHeaderOpticalGap
    property real subtitleSpacing: Style.compactSpacing
    readonly property real textOffset: centeredNavigation ? navigationSize + Style.spaceRelated
        : navigation.length ? (navigation === "sequence" ? 2 : 1) * Style.popupTrailingActionWidth - Style.popupChevronInkInset + Style.compactSpacing : iconComponent ? (nativeIcon ? Math.ceil(iconLoader.x + (iconOpticalBounds.width > 0 ? iconOpticalBounds.x + iconOpticalBounds.width : iconLoader.width)) + iconTextSpacing : fixedIconColumn ? iconSlotSize + iconTextSpacing : iconOpticalBounds.width > 0 ? iconOpticalBounds.width * iconLoader.scale + iconOpticalGap : iconSlotSize + iconTextSpacing) : 0
    readonly property bool statusInline: headerSubtitleLabel.visible && Math.ceil(fitMetrics.advanceWidth) + subtitleSpacing + Math.ceil(statusMetrics.advanceWidth) + headerSubtitleLabel.leftPadding + headerSubtitleLabel.rightPadding <= labels.width

    padding: 0
    horizontalPadding: 0
    leftPadding: 0
    implicitWidth: Math.max(headerTitleLabel.implicitWidth, headerSubtitleLabel.implicitWidth) + (centeredNavigation ? 2 * textOffset : textOffset + trailingSpace) + leftPadding + rightPadding
    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding

    contentItem: Item {
        implicitHeight: Math.max(iconLoader.active ? root.iconSlotHeight : 0, navigationLoader.active ? root.navigationSize : 0, labels.implicitHeight, cluster.width > 0 ? root.trailingLayoutHeight : 0)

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
                anchors.verticalCenter: parent.verticalCenter
                active: root.trailingComponent !== null
                visible: active
                sourceComponent: root.trailingComponent
            }
            Loader {
                id: stateControl
                anchors.verticalCenter: parent.verticalCenter
                active: root.stateControlComponent !== null
                visible: active
                sourceComponent: root.stateControlComponent
            }
            Loader {
                id: overflow
                anchors.verticalCenter: parent.verticalCenter
                active: root.overflowComponent !== null
                visible: active
                sourceComponent: root.overflowComponent
            }
        }

        Loader {
            id: navigationLoader

            x: root.centeredNavigation ? 0 : -Style.popupChevronInkInset
            width: root.centeredNavigation ? parent.width : (root.navigation === "sequence" ? 2 : 1) * root.navigationSize
            anchors.verticalCenter: parent.verticalCenter
            active: root.navigation.length > 0
            sourceComponent: Component {
                Row {
                    height: root.navigationSize
                    readonly property alias backControl: previousButton
                    readonly property alias nextControl: nextButton

                    PopupIconButton {
                        id: previousButton
                        adwaita: root.adwaita
                        width: root.navigationSize
                        height: root.navigationSize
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
                    Item {
                        visible: root.centeredNavigation
                        width: Math.max(0, parent.width - 2 * root.navigationSize)
                        height: 1
                    }
                    PopupIconButton {
                        id: nextButton
                        adwaita: root.adwaita
                        width: root.navigationSize
                        height: root.navigationSize
                        animationsEnabled: root.navigationAnimationsEnabled
                        objectName: "headerNext"
                        visible: root.navigation === "sequence" || root.centeredNavigation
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
                anchors.centerIn: root.nativeIcon ? null : parent
                // Native artwork uses its fixed family union for the leading
                // edge and vertical center, snapped to whole logical pixels.
                x: root.iconOpticalBounds.width > 0 ? Math.round(-root.iconOpticalBounds.x) : 0
                y: Math.round(parent.height / 2 - (root.iconOpticalBounds.height > 0 ? root.iconOpticalBounds.y + root.iconOpticalBounds.height / 2 : height / 2))
                // Align visible artwork, not its transparent native canvas, to
                // the same leading edge as the panel's body content.
                transform: Translate {
                    x: !root.nativeIcon && root.iconOpticalBounds.width > 0 ? -iconLoader.x - iconLoader.width / 2 - (root.iconOpticalBounds.x - iconLoader.width / 2) * iconLoader.scale : 0
                    y: !root.nativeIcon && root.fixedIconColumn && root.iconOpticalBounds.height > 0 ? (iconLoader.height / 2 - root.iconOpticalBounds.y - root.iconOpticalBounds.height / 2) * iconLoader.scale : 0
                }
                active: root.iconComponent !== null && !root.navigation.length
                sourceComponent: root.iconComponent
                // Keep artwork's native coordinate system and aspect ratio.
                scale: root.iconScale
            }
        }

        Item {
            id: labels
            objectName: "headerLabels"
            x: root.textOffset
            width: Math.max(0, parent.width - x - (root.centeredNavigation ? root.textOffset : root.trailingSpace))
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: root.statusInline ? Math.max(headerTitleLabel.implicitHeight, headerSubtitleLabel.implicitHeight) : headerTitleLabel.implicitHeight + (headerSubtitleLabel.visible ? root.subtitleSpacing + headerSubtitleLabel.implicitHeight : 0)
            TextMetrics {
                id: titleMetrics
                text: root.title
                font: headerTitleLabel.font
            }
            // A fixed cap reference centers visible text without moving the
            // baseline when a status gains a descender or changes wording.
            TextMetrics {
                id: titleInkMetrics
                text: "H"
                font: headerTitleLabel.font
            }
            TextMetrics {
                id: subtitleInkMetrics
                text: "H"
                font: headerSubtitleLabel.font
            }

            SelectableLabel {
                id: headerTitleLabel

                width: root.statusInline ? Math.min(parent.width, Math.ceil(titleMetrics.advanceWidth)) : parent.width
                y: root.statusInline ? (parent.implicitHeight - height) / 2 : 0
                transform: Translate {
                    id: titleTranslate
                    y: Math.round(Math.ceil(titleInkMetrics.boundingRect.height) / 2 - headerTitleLabel.baselineOffset - titleInkMetrics.tightBoundingRect.y - titleInkMetrics.tightBoundingRect.height / 2)
                }
                textFormat: Text.PlainText
                font.family: root.titleMonospace ? PopupStyle.monospaceFontFamily : root.font.family
                font.pixelSize: Style.headingSize
                color: root.adwaita?.foreground ?? PopupStyle.foreground
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                Binding on horizontalAlignment {
                    when: root.centeredNavigation
                    value: Text.AlignHCenter
                }
            }

            SelectableLabel {
                id: headerSubtitleLabel

                x: root.statusInline ? headerTitleLabel.width + root.subtitleSpacing : 0
                y: root.statusInline ? headerTitleLabel.y + titleTranslate.y + headerTitleLabel.baselineOffset - baselineOffset : headerTitleLabel.height + root.subtitleSpacing
                transform: Translate {
                    y: root.statusInline ? 0 : Math.round(Math.ceil(subtitleInkMetrics.boundingRect.height) / 2 - headerSubtitleLabel.baselineOffset - subtitleInkMetrics.tightBoundingRect.y - subtitleInkMetrics.tightBoundingRect.height / 2)
                }
                width: Math.max(0, parent.width - x)
                visible: text.length > 0
                textFormat: Text.PlainText
                font.pixelSize: Style.secondarySize
                color: root.adwaita?.secondary ?? PopupStyle.secondary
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
