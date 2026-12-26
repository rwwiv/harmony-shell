pragma ComponentBehavior: Bound

import QtQuick
import "components" as Shared

Rectangle {
    id: root
    property bool animationsEnabled: true

    required property var controller
    property bool anyPopupOpen: false
    property bool popupActive: false
    property bool pressedWhileOpen: false
    property bool closeRequested: false
    property real centerPitch: 0
    property var streamRows: []
    property real inputLevel: 0
    property bool inputLevelKnown: false
    property var dictationController: null
    // EasyEffectsState, or null; its presets show only while EasyEffects runs.
    property var effectsController: null
    property string streamError: ""
    signal streamVolumeRequested(int streamId, real volume)
    signal popupRequested
    property Component menuComponent: AudioMenu {
        adwaita: root.adwaita
        animationsEnabled: root.animationsEnabled
        deviceName: root.deviceName
        microphone: root.microphone
        inputLevel: root.inputLevel
        inputLevelKnown: root.inputLevelKnown
        dictationController: root.dictationController
        effectsController: root.effectsController
        available: root.available
        hasDefaultDevice: root.node !== null
        inventoryReady: root.controller.inventoryReady
        discovering: root.controller.discovering
        muted: root.muted
        ownFlip: root.controller.ownFlip ?? false
        volume: root.available ? root.node.audio.volume : 0
        devices: root.deviceRows
        streamRows: root.streamRows
        selectingDevice: root.controller.selectingDevice ?? false
        deviceError: root.controller.selectionError ?? ""
        muteError: root.controller.muteError ?? ""
        streamError: root.streamError
        onStreamVolumeRequested: (streamId, volume) => root.streamVolumeRequested(streamId, volume)
        onMuteRequested: root.controller.toggleMute()
        onVolumeRequested: volume => root.controller.setVolume(volume)
        onDeviceRequested: deviceId => root.controller.selectDevice(deviceId)
    }
    property var adwaita: null
    readonly property var node: controller.node
    readonly property bool microphone: controller.microphone
    readonly property bool available: controller.available
    readonly property bool muted: controller.muted
    readonly property int volume: available ? Math.round(node.audio.volume * 100) : 0
    readonly property rect layoutBounds: presentation.layoutBounds
    readonly property rect opticalBounds: presentation.opticalBounds
    readonly property real iconCenterX: presentation.iconCenterX
    readonly property string deviceName: controller.deviceName
    readonly property var deviceRows: controller.deviceRows
    readonly property string deviceLabel: microphone ? "Microphone" : "Audio output"
    readonly property string deviceStatus: {
        if (controller.discovering)
            return "";
        if (available)
            return muted ? "Muted" : volume + "%";
        if (!controller.inventoryReady || node)
            return "Unavailable";
        if (deviceRows.length)
            return microphone ? "No default input" : "No default output";
        return microphone ? "No input device" : "No output device";
    }
    readonly property string description: available ? (microphone ? deviceName : volume + "% | " + deviceName) : deviceStatus
    readonly property string actionError: controller.actionError
    readonly property string barHint: [microphone ? "Microphone" : "Volume", deviceStatus].filter(Boolean).join(" · ")
    readonly property bool hintHovered: mouse.containsMouse && !mouse.pressed
    readonly property point hintPoint: Qt.point(mouse.mouseX, mouse.mouseY)

    implicitWidth: presentation.implicitWidth
    implicitHeight: 28
    color: "transparent"
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: [deviceLabel, deviceStatus].filter(Boolean).join(", ")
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
        microphone: root.microphone
        muted: root.muted
        volume: root.available ? root.node.audio.volume : 0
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
