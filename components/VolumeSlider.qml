import QtQuick
import QtQuick.Controls.Basic
import "PanelStyle.js" as Style

Slider {
    id: root
    property string appearance: "square"
    property real cornerScale: rounded ? 1 : PopupStyle.continuousCornerScale
    property color foreground: PopupStyle.foreground
    property bool muted: false
    property bool animateMuted: false
    property bool known: true
    property bool animationsEnabled: true
    property bool motionReady: false
    Component.onCompleted: motionReady = true
    readonly property bool muteMotionEnabled: motionReady && animationsEnabled && enabled && known
    onMuteMotionEnabledChanged: if (!muteMotionEnabled) {
        fillFade.complete();
        thumbFade.complete();
        fill.color = Qt.binding(() => root.fillColor);
        thumb.color = Qt.binding(() => root.rounded ? root.foreground : root.fillColor);
    }
    readonly property bool filled: appearance === "filled"
    readonly property bool rounded: appearance === "rounded"
    readonly property real thumbWidth: filled ? 0 : rounded ? Style.popupThumbWidth : 12
    readonly property color fillColor: rounded ? muted || !enabled ? PopupStyle.disabledText : PopupStyle.foreground : !enabled ? PopupStyle.disabledText : visualFocus ? PopupStyle.foreground : muted ? PopupStyle.disabledText : pointerMotion.mix(foreground, Qt.lighter(foreground, 1.08), Qt.lighter(foreground, 1.08))
    PointerMotion {
        id: pointerMotion
        animationsEnabled: root.animationsEnabled
        interactive: root.enabled && !root.muted
        visualFocus: root.visualFocus
        hovered: root.hovered
        pressed: root.pressed
    }

    from: 0
    to: 1
    stepSize: 0.01
    wheelEnabled: false
    hoverEnabled: true
    padding: 0
    // Native pointer mapping and paint share the inset travel bounds.
    leftPadding: rounded ? thumbWidth / 2 : 0
    rightPadding: rounded ? thumbWidth / 2 : 0
    PopupFocusRing {
        active: root.enabled && root.visualFocus
        targetRadius: Style.popupInnerRadius * root.cornerScale
    }

    Rectangle {
        objectName: "sliderFocus"
        anchors.fill: parent
        z: -2
        visible: root.rounded && root.enabled && root.visualFocus
        radius: Style.popupInnerRadius * root.cornerScale
        color: PopupStyle.buttonColor(true, root.pressed, true, root.hovered, Math.max(0.8, PopupStyle.buttonFillOpacity))
    }
    TapHandler {
        onPressedChanged: if (pressed && root.rounded && root.enabled)
            root.focusReason = Qt.MouseFocusReason
    }

    background: Rectangle {
        objectName: "sliderTrack"
        radius: root.rounded ? height / 2 * root.cornerScale : Style.radius
        border.width: Style.borderWidth
        x: root.leftPadding + (root.rounded ? 0 : root.thumbWidth / 2)
        y: root.topPadding + (root.availableHeight - height) / 2
        implicitWidth: 180
        implicitHeight: root.filled ? 12 : root.rounded ? Style.popupSliderTrackHeight : 4
        width: root.availableWidth - (root.rounded ? 0 : root.thumbWidth)
        height: implicitHeight
        color: root.rounded ? PopupStyle.controlTrackColor(false, root.pressed, root.hovered) : root.visualFocus ? PopupStyle.buttonFocus : "#55514d"
        opacity: root.rounded && !root.enabled ? 0.5 : 1
        scale: root.mirrored ? -1 : 1

        Rectangle {
            id: fill
            objectName: "sliderFill"
            visible: root.known
            radius: parent.radius
            border.width: Style.borderWidth
            width: root.position * parent.width
            height: parent.height
            color: root.fillColor
            Behavior on color {
                enabled: root.muteMotionEnabled && root.animateMuted
                ColorAnimation {
                    id: fillFade
                    duration: Style.stateMotionDuration
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    handle: Rectangle {
        id: thumb
        objectName: "sliderThumb"
        x: root.leftPadding + root.visualPosition * (root.availableWidth - width)
        y: root.topPadding + (root.availableHeight - height) / 2
        implicitWidth: root.thumbWidth
        implicitHeight: root.rounded ? Style.popupThumbHeight : root.thumbWidth
        visible: root.known && !root.filled
        radius: root.rounded ? Math.min(width, height) / 2 * root.cornerScale : Style.radius
        border.width: Style.borderWidth
        color: root.rounded ? root.foreground : root.fillColor
        Behavior on color {
            enabled: root.muteMotionEnabled && root.animateMuted
            ColorAnimation {
                id: thumbFade
                duration: Style.stateMotionDuration
                easing.type: Easing.OutCubic
            }
        }
        opacity: root.rounded && !root.enabled ? 0.5 : 1
    }
}
