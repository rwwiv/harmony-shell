pragma ComponentBehavior: Bound

import QtQuick
import "assets/icons" as Icons
import "components" as Shared
import "AudioIcons.js" as AudioIcons
import "components/ColorMix.js" as Colors
import "components/PanelStyle.js" as Style

Shared.BarIconSlot {
    id: root
    property string iconProfile: "ripple"
    property string iconFontFamily: AudioIcons.fontFamily(iconProfile)
    property bool microphone: false
    property bool muted: false
    property real volume: 0
    property bool available: true
    property bool hovered: false
    property string actionError: ""
    property bool animationsEnabled: true
    property bool motionReady: false
    Component.onCompleted: motionReady = true
    property real muteAmount: muted ? 1 : 0
    Behavior on muteAmount {
        enabled: root.motionReady && root.animationsEnabled && root.available && !root.actionError
        onEnabledChanged: if (!enabled) {
            stateFade.complete();
            root.muteAmount = Qt.binding(() => root.muted ? 1 : 0);
        }
        NumberAnimation {
            id: stateFade
            duration: Style.stateMotionDuration
            easing.type: Easing.OutCubic
        }
    }
    readonly property color inactiveForeground: pointerMotion.mix(Shared.PopupStyle.barForeground, Shared.PopupStyle.barHoverForeground, Shared.PopupStyle.barHoverForeground)
    Shared.PointerMotion {
        id: pointerMotion
        animationsEnabled: root.animationsEnabled
        interactive: root.enabled && root.available && !root.actionError
        hovered: root.hovered
    }
    readonly property color activeForeground: Shared.PopupStyle.barActiveForeground
    readonly property string resolvedIconFont: loadedContent?.resolvedIconFont ?? ""
    property real mutedInkOffsetX: 0
    shadowEnabled: !muted

    Rectangle {
        objectName: "muteBackdrop"
        anchors.centerIn: parent
        // Centered on the muted glyph, not the slot: the icon stays put.
        anchors.horizontalCenterOffset: root.mutedInkOffsetX
        width: Math.min(28, root.width)
        height: Math.min(Style.barHighlightSize, root.height)
        z: -1
        visible: root.muteAmount > 0
        opacity: root.muteAmount
        color: pointerMotion.mix(Shared.PopupStyle.barActiveFill, Shared.PopupStyle.barActiveFillHover, Shared.PopupStyle.barActiveFillHover)
    }

    contentComponent: Item {
        readonly property rect layoutBounds: Qt.rect(0, 0, implicitWidth, implicitHeight)
        // Union of known-state silhouettes, including mute and maximum waves.
        readonly property rect opticalBounds: root.microphone ? Qt.rect(1, 0, 14, 16) : Qt.rect(3, 0, 18, 22)
        readonly property string resolvedIconFont: barIcon.resolvedFontFamily
        Binding {
            target: root
            property: "mutedInkOffsetX"
            value: barIcon.mutedInkOffsetX
        }
        implicitWidth: root.microphone ? 16 : 22
        implicitHeight: implicitWidth

        AudioIcon {
            id: barIcon
            objectName: "barAudioIcon"
            anchors.centerIn: parent
            // Align Custom microphone ink with the bar, without moving its slot.
            transform: Translate {
                y: root.microphone && barIcon.ripple && !barIcon.heavy ? -0.5 : 0
            }
            visible: root.available && !root.actionError
            profile: root.iconProfile
            microphone: root.microphone
            muted: root.muted
            volume: root.volume
            fontFamily: root.iconFontFamily
            color: Colors.mix(root.inactiveForeground, root.activeForeground, root.muteAmount)
        }
        Text {
            anchors.centerIn: parent
            visible: !Icons.IconStyle.heavy && (!!root.actionError || (!root.available && root.iconProfile !== "ripple"))
            text: root.actionError ? "!" : "?"
            font.family: "Dank Mono"
            font.pixelSize: 16
            color: !root.available ? Shared.PopupStyle.barDisabledForeground : root.muted ? Shared.PopupStyle.barActiveForeground : root.hovered ? Shared.PopupStyle.barHoverForeground : Shared.PopupStyle.barForeground
        }
        CustomIcon {
            anchors.centerIn: parent
            width: 18
            height: 18
            visible: !Icons.IconStyle.heavy && root.iconProfile === "ripple" && !root.available && !root.actionError
            kind: "unknown"
            color: "#888888"
        }
        HeavyIcon {
            anchors.centerIn: parent
            visible: Icons.IconStyle.heavy && (!root.available || !!root.actionError)
            kind: root.actionError ? "error" : "unknown"
            color: !root.available ? Shared.PopupStyle.barDisabledForeground : root.muted ? Shared.PopupStyle.barActiveForeground : root.hovered ? Shared.PopupStyle.barHoverForeground : Shared.PopupStyle.barForeground
        }
    }
}
