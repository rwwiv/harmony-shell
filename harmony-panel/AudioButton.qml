pragma ComponentBehavior: Bound

import QtQuick
import "components" as Shared
import "AudioIcons.js" as AudioIcons

Rectangle {
    id: root
    property bool animationsEnabled: true

    required property var controller
    property bool anyPopupOpen: false
    property bool popupActive: false
    property bool pressedWhileOpen: false
    property bool closeRequested: false
    property string iconProfile: "ripple"
    property real centerPitch: 0
    property string iconFontFamily: AudioIcons.fontFamily(iconProfile)
    property var streamRows: []
    property real inputLevel: 0
    property bool inputLevelKnown: false
    property var dictationController: null
    // EasyEffectsState, or null; its presets show only while EasyEffects runs.
    property var effectsController: null
    property string streamError: ""
    signal streamVolumeRequested(int streamId, real volume)
    signal popupRequested
    signal closePopupRequested
    property Component menuComponent: AudioMenu {
        animationsEnabled: root.animationsEnabled
        deviceName: root.deviceName
        iconProfile: root.iconProfile
        iconFontFamily: root.iconFontFamily
        microphone: root.microphone
        inputLevel: root.inputLevel
        inputLevelKnown: root.inputLevelKnown
        dictationController: root.dictationController
        effectsController: root.effectsController
        available: root.available
        hasDefaultDevice: root.node !== null
        muted: root.muted
        ownFlip: root.controller.ownFlip ?? false
        volume: root.available ? root.node.audio.volume : 0
        devices: root.deviceRows
        streamRows: root.streamRows
        pendingDevice: root.controller.pendingDevice ?? -1
        deviceError: root.controller.deviceError ?? ""
        muteError: root.controller.muteError ?? ""
        mixerError: root.controller.mixerError ?? ""
        streamError: root.streamError
        onStreamVolumeRequested: (streamId, volume) => root.streamVolumeRequested(streamId, volume)
        onMuteRequested: root.controller.toggleMute()
        onVolumeRequested: volume => root.controller.setVolume(volume)
        onDeviceRequested: deviceId => root.controller.selectDevice(deviceId)
        onMixerRequested: {
            root.closePopupRequested();
            root.controller.openMixer();
        }
    }
    readonly property var node: controller.node
    readonly property bool microphone: controller.microphone
    readonly property bool available: controller.available
    readonly property bool muted: controller.muted
    readonly property int volume: available ? Math.round(node.audio.volume * 100) : 0
    readonly property string iconGlyph: available && !(iconProfile === "ripple" && !microphone) ? AudioIcons.glyph(microphone, muted, node.audio.volume, iconProfile) : ""
    readonly property string resolvedIconFont: presentation.resolvedIconFont
    readonly property rect layoutBounds: presentation.layoutBounds
    readonly property rect opticalBounds: presentation.opticalBounds
    readonly property real iconCenterX: presentation.iconCenterX
    readonly property string deviceName: controller.deviceName
    readonly property var deviceRows: controller.deviceRows
    readonly property string description: !available ? (microphone ? "Microphone unavailable" : "Output unavailable") : (microphone ? deviceName : volume + "% | " + deviceName)
    readonly property string actionError: controller.actionError

    implicitWidth: presentation.implicitWidth
    implicitHeight: 28
    color: "transparent"
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: (microphone ? "Microphone" : "Audio output") + (available ? ", " + (muted ? "muted" : volume + "%") : ", unavailable")
    Accessible.description: actionError || description
    Accessible.onPressAction: activate()
    Keys.onReturnPressed: event => activateKey(event)
    Keys.onEnterPressed: event => activateKey(event)
    Keys.onSpacePressed: event => activateKey(event)
    border.width: activeFocus ? 1 : 0
    border.color: Shared.PopupStyle.barForeground

    function activate() {
        if (!enabled || !visible)
            return;
        closeRequested = popupActive;
        popupRequested();
        closeRequested = false;
    }
    function activateKey(event) {
        event.accepted = true;
        if (!event.isAutoRepeat)
            activate();
    }

    AudioButtonView {
        id: presentation
        animationsEnabled: root.animationsEnabled
        anchors.fill: parent
        centerPitch: root.centerPitch
        available: root.available
        actionError: root.actionError
        hovered: mouse.containsMouse
        iconProfile: root.iconProfile
        microphone: root.microphone
        muted: root.muted
        volume: root.available ? root.node.audio.volume : 0
        iconFontFamily: root.iconFontFamily
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: event => {
            root.pressedWhileOpen = event.button === Qt.LeftButton && root.popupActive;
        }
        onCanceled: {
            root.pressedWhileOpen = false;
        }
        onClicked: event => {
            root.closeRequested = event.button === Qt.LeftButton && root.pressedWhileOpen;
            root.pressedWhileOpen = false;
            if (event.button === Qt.RightButton) {
                root.controller.toggleMute();
            } else {
                root.popupRequested();
            }
            root.closeRequested = false;
        }
        // Deliberately no scroll-volume handler, matching Waybar.
    }
}
