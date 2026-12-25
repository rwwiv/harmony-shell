pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

// A section row owns the whole pointer band; its caret is the single keyboard stop.
Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property var adwaita: null
    property string text: ""
    property bool expanded: false
    property bool animationsEnabled: true
    readonly property alias focusControl: caret
    readonly property alias label: rowLabel
    signal clicked

    padding: 0
    hoverEnabled: true
    focusPolicy: Qt.NoFocus
    font.pixelSize: Style.contentSize
    implicitHeight: Math.max(Style.popupDeviceHeight, rowLabel.implicitHeight + 2 * Style.spaceAttached)
    Accessible.ignored: true

    PointerMotion {
        id: motion
        animationsEnabled: root.animationsEnabled
        interactive: root.enabled
        visualFocus: caret.visualFocus
        hovered: root.hovered || pointer.hovered || caret.hovered
        pressed: pointer.down || caret.down
    }

    background: Rectangle {
        x: -Style.popupQuietPaintInsetX
        width: root.width + 2 * Style.popupQuietPaintInsetX
        height: root.height
        radius: root.adwaita?.controlRadius ?? 0
        color: !root.enabled ? "transparent" : root.adwaita ? motion.mix("transparent", root.adwaita.hover, root.adwaita.pressed) : caret.visualFocus ? PopupStyle.quietFocus : motion.mix("transparent", PopupStyle.hoverFill, PopupStyle.buttonPressed)
        PopupFocusRing {
            active: root.enabled && caret.visualFocus
            inset: true
            targetRadius: parent.radius
            ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
        }
    }
    contentItem: Item {
        Controls.Button {
            id: pointer
            objectName: "disclosurePointer"
            x: -Style.popupQuietPaintInsetX
            width: root.width + 2 * Style.popupQuietPaintInsetX
            height: root.height
            padding: 0
            hoverEnabled: true
            focusPolicy: Qt.NoFocus
            Accessible.ignored: true
            background: null
            contentItem: Item {}
            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }
            onPressed: caret.focusReason = Qt.MouseFocusReason
            onClicked: {
                caret.forceActiveFocus(Qt.MouseFocusReason);
                root.clicked();
            }
        }
        Text {
            id: rowLabel
            width: Math.max(0, caret.x - Style.spaceRelated)
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            textFormat: Text.PlainText
            font: root.font
            color: root.adwaita ? (root.enabled ? root.adwaita.foreground : root.adwaita.disabled) : !root.enabled ? PopupStyle.disabledText : caret.visualFocus ? PopupStyle.quietHoverText : motion.mix(PopupStyle.foreground, PopupStyle.quietHoverText, PopupStyle.quietPressedText)
            elide: Text.ElideRight
            Accessible.ignored: true
        }
        PopupIconButton {
            id: caret
            x: root.width - width
            anchors.verticalCenter: parent.verticalCenter
            kind: "next"
            tooltipSuppressed: true
            activeFocusOnTab: true
            name: root.expanded ? qsTr("Hide %1").arg(root.text) : qsTr("Show %1").arg(root.text)
            Accessible.checkable: true
            Accessible.checked: root.expanded
            Accessible.description: root.expanded ? qsTr("Expanded") : qsTr("Collapsed")
            animationsEnabled: root.animationsEnabled
            // The row owns feedback; the caret is not a second painted command.
            background.visible: false
            label.color: rowLabel.color
            property real turn: root.expanded ? 90 : 0
            Behavior on turn {
                enabled: root.animationsEnabled
                NumberAnimation {
                    duration: Style.disclosureMotionDuration
                    easing.type: Easing.InOutCubic
                }
            }
            label.rotation: turn
            onClicked: root.clicked()
        }
    }
}
