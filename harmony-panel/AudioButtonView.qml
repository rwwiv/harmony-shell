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
    readonly property color inactiveForeground: pointerMotion.mix("#e0e0e0", "#ffffff", "#ffffff")
    Shared.PointerMotion {
        id: pointerMotion
        animationsEnabled: root.animationsEnabled
        interactive: root.enabled && root.available && !root.actionError
        hovered: root.hovered
    }
    readonly property color activeForeground: "#4a4a4a"
    readonly property string resolvedIconFont: loadedContent?.resolvedIconFont ?? ""
    shadowEnabled: !muted

    Rectangle {
        objectName: "muteBackdrop"
        anchors.centerIn: parent
        width: Math.min(root.width, root.height)
        height: width
        z: -1
        visible: root.muteAmount > 0
        opacity: root.muteAmount
        color: pointerMotion.mix("#e0e0e0", "#f2f2f2", "#f2f2f2")
    }

    contentComponent: Item {
        readonly property rect layoutBounds: Qt.rect(0, 0, implicitWidth, implicitHeight)
        // Union of known-state silhouettes, including mute and maximum waves.
        readonly property rect opticalBounds: root.microphone ? Qt.rect(1, 0, 14, 16) : Qt.rect(3, 0, 18, 22)
        readonly property string resolvedIconFont: barIcon.resolvedFontFamily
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
            color: !root.available ? "#888888" : root.muted ? "#4a4a4a" : root.hovered ? "#ffffff" : "#e0e0e0"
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
            color: !root.available ? "#888888" : root.muted ? "#4a4a4a" : root.hovered ? "#ffffff" : "#e0e0e0"
        }
    }
}
