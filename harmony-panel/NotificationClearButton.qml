pragma ComponentBehavior: Bound
import QtQuick
import "components"
import "components/PanelStyle.js" as Style

PopupIconButton {
    id: root
    property bool armed: false
    property bool iconOnly: false
    property bool restPainted: true
    property string restText: qsTr("Clear all")
    property string artworkNamePrefix: "notificationClear"
    property real reveal: 0
    property bool guardedPress: false
    readonly property bool guarded: guard.running
    readonly property real restWidth: iconOnly ? Style.popupTrailingActionWidth : restMetrics.advanceWidth + leftPadding + rightPadding
    readonly property real confirmWidth: confirmMetrics.advanceWidth + (iconOnly ? 2 * Style.popupQuietFeedbackOutset : leftPadding + rightPadding)
    signal triggered

    glyph: armed ? qsTr("Confirm") : restText
    name: text
    implicitWidth: restWidth + (confirmWidth - restWidth) * reveal
    font.pixelSize: Style.quietSize
    font.family: PopupStyle.fontFamily
    topPadding: iconOnly ? 0 : Style.spaceAttached
    bottomPadding: topPadding
    tooltipSuppressed: armed || !iconOnly
    label.wrapMode: Text.NoWrap
    onArmedChanged: {
        if (armed)
            guard.restart();
        else
            guard.stop();
        motion.stop();
        if (animationsEnabled && visible) {
            motion.from = reveal;
            motion.to = armed ? 1 : 0;
            motion.start();
        } else {
            reveal = armed ? 1 : 0;
        }
    }
    onAnimationsEnabledChanged: if (!animationsEnabled) {
        motion.stop();
        reveal = armed ? 1 : 0;
    }
    onVisibleChanged: if (!visible) {
        motion.stop();
        reveal = armed ? 1 : 0;
    }
    onPressed: guardedPress = guarded
    onClicked: {
        if (!guardedPress && !guarded)
            triggered();
        guardedPress = false;
    }
    onCanceled: guardedPress = false
    Timer {
        id: guard
        readonly property var platformHints: Qt.styleHints
        interval: platformHints.mouseDoubleClickInterval
    }
    NumberAnimation {
        id: motion
        target: root
        property: "reveal"
        duration: Style.disclosureMotionDuration
        easing.type: Easing.InOutCubic
    }
    TextMetrics {
        id: restMetrics
        font: root.font
        text: root.restText
    }
    TextMetrics {
        id: confirmMetrics
        font: root.font
        text: qsTr("Confirm")
    }
    iconComponent: Component {
        Item {
            width: root.width
            height: root.height
            clip: true
            Text {
                objectName: root.artworkNamePrefix + "CloseGlyph"
                x: root.iconOnly ? parent.width - width : (parent.width - width) / 2
                width: root.iconOnly ? Style.popupTrailingActionWidth : implicitWidth
                height: parent.height
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.restText
                font: root.iconOnly ? Qt.font({family: root.font.family, pixelSize: 16, weight: root.font.weight}) : root.font
                color: root.textColor
                opacity: 1 - root.reveal
            }
            Text {
                objectName: root.artworkNamePrefix + "ConfirmLabel"
                anchors.centerIn: parent
                text: confirmMetrics.text
                font: root.font
                color: root.adwaita && root.armed ? "#fff" : root.textColor
                opacity: root.reveal
            }
        }
    }
    background: Rectangle {
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        width: root.iconOnly ? Style.popupDetailPaintHeight + (root.confirmWidth - Style.popupDetailPaintHeight) * root.reveal : root.width
        height: root.iconOnly ? Style.popupDetailPaintHeight : root.height
        radius: root.adwaita?.controlRadius ?? height / 2
        color: root.adwaita ? (root.armed ? root.adwaita.destructive : root.pointerMotion.mix("transparent", root.adwaita.hover, root.adwaita.pressed))
            : root.restPainted || root.reveal > 0 ? root.pointerMotion.mix(PopupStyle.osdSurface, PopupStyle.hoverFill, PopupStyle.buttonPressed) : "transparent"
        border.width: !root.adwaita && (root.restPainted || root.reveal > 0) ? Style.osdBorderWidth : 0
        border.color: PopupStyle.osdEdge
        PopupFocusRing {
            active: root.enabled && root.visualFocus
            inset: true
            targetRadius: parent.radius
            ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
        }
    }
}
