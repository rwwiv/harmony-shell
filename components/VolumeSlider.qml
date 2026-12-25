import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import "PanelStyle.js" as Style

Slider {
    id: root
    property string appearance: "square"
    property var adwaita: null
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
        thumb.color = Qt.binding(() => root.thumbColor);
    }
    readonly property bool filled: appearance === "filled"
    readonly property bool rounded: appearance === "rounded"
    readonly property bool hoverThumb: rounded && !adwaita && PopupStyle.sliderHoverThumb
    readonly property real thumbWidth: adwaita ? adwaita.sliderThumb : filled ? 0 : rounded ? hoverThumb ? PopupStyle.sliderTrackHeight * Style.popupSliderThumbRatio : Style.popupThumbWidth : 12
    readonly property bool thumbNearby: thumbHover.hovered && Math.abs(thumbHover.point.position.x - thumb.x - thumb.width / 2) <= 18 && Math.abs(thumbHover.point.position.y - thumb.y - thumb.height / 2) <= 18
    readonly property bool thumbRevealed: !hoverThumb || enabled && (thumbNearby || pressed || visualFocus)
    readonly property real thumbOpacity: !thumbRevealed ? 0 : rounded && !enabled ? 0.5 : 1
    readonly property bool thumbMotionEnabled: motionReady && animationsEnabled && hoverThumb && enabled && known && !pressed && !visualFocus
    onThumbMotionEnabledChanged: if (!thumbMotionEnabled) {
        thumbReveal.complete();
        thumb.revealAmount = Qt.binding(() => root.thumbOpacity);
    }
    readonly property color fillColor: adwaita ? (muted || !enabled ? adwaita.disabled : hovered || pressed ? Qt.tint(adwaita.accent, "#1affffff") : adwaita.accent)
        : rounded ? muted || !enabled ? PopupStyle.disabledText : PopupStyle.foreground : !enabled ? PopupStyle.disabledText : visualFocus ? PopupStyle.foreground : muted ? PopupStyle.disabledText : pointerMotion.mix(foreground, PopupStyle.emphasize(foreground, 1.08), PopupStyle.emphasize(foreground, 1.08))
    readonly property color thumbColor: adwaita ? (hovered || pressed ? "#ffffff" : adwaita.thumb) : rounded ? foreground : fillColor
    HoverHandler {
        id: thumbHover
        enabled: root.hoverThumb && root.enabled && root.known
        // Observe proximity without taking clicks or drags from the native slider.
        blocking: false
    }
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
    leftPadding: rounded ? Math.max(Style.popupThumbWidth, thumbWidth) / 2 : 0
    rightPadding: leftPadding
    PopupFocusRing {
        active: !root.adwaita && root.enabled && root.visualFocus
        targetRadius: Style.popupInnerRadius * root.cornerScale
    }

    Rectangle {
        objectName: "sliderFocus"
        anchors.fill: parent
        z: -2
        visible: !root.adwaita && root.rounded && root.enabled && root.visualFocus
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
        x: root.leftPadding + (root.rounded && !root.adwaita ? 0 : root.thumbWidth / 2)
        y: root.topPadding + (root.availableHeight - height) / 2
        implicitWidth: 180
        implicitHeight: root.adwaita ? 4 : root.filled ? 12 : root.rounded ? PopupStyle.sliderTrackHeight : 4
        width: Math.max(0, root.availableWidth - (root.rounded && !root.adwaita ? 0 : root.thumbWidth))
        height: implicitHeight
        color: root.adwaita ? (root.hovered || root.pressed ? root.adwaita.trackHover : root.adwaita.track)
            : root.rounded ? root.hoverThumb ? Qt.tint(PopupStyle.controlTrackColor(false, root.pressed, false), PopupStyle.translucent(PopupStyle.controlTrackColor(false, root.pressed, true), thumb.opacity)) : PopupStyle.controlTrackColor(false, root.pressed, root.hovered) : root.visualFocus ? PopupStyle.buttonFocus : "#55514d"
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
        implicitHeight: root.adwaita ? root.thumbWidth : root.rounded && !root.hoverThumb ? Style.popupThumbHeight : root.thumbWidth
        visible: root.known && !root.filled
        radius: root.rounded ? Math.min(width, height) / 2 * root.cornerScale : Style.radius
        border.width: root.adwaita ? 1 : Style.borderWidth
        border.color: root.adwaita ? "#26000000" : "black"
        color: root.thumbColor
        RectangularShadow {
            visible: !!root.adwaita && root.enabled
            anchors.fill: parent
            z: -1
            radius: thumb.radius
            blur: 4
            offset.y: 2
            color: "#33000006"
        }
        PopupFocusRing {
            active: !!root.adwaita && root.enabled && root.visualFocus
            targetRadius: thumb.radius
            ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
        }
        Behavior on color {
            enabled: root.muteMotionEnabled && root.animateMuted
            ColorAnimation {
                id: thumbFade
                duration: Style.stateMotionDuration
                easing.type: Easing.OutCubic
            }
        }
        property real revealAmount: root.thumbOpacity
        opacity: root.thumbMotionEnabled ? revealAmount : root.thumbOpacity
        scale: root.hoverThumb ? opacity : 1
        Behavior on revealAmount {
            enabled: root.thumbMotionEnabled
            NumberAnimation {
                id: thumbReveal
                duration: Style.popupSliderThumbFadeDuration
                easing.type: Easing.OutCubic
            }
        }
    }
}
