import QtQuick
import Quickshell
import "AudioDevices.js" as AudioDevices

Scope {
    id: root
    required property var pipewire
    required property var node
    property bool microphone: false
    property bool observedInventory: false
    readonly property bool inventoryReady: pipewire.ready
    readonly property bool discovering: inventoryReady ? !!node && !node.ready : !observedInventory
    onInventoryReadyChanged: if (inventoryReady)
        observedInventory = true
    Component.onCompleted: observedInventory = inventoryReady
    readonly property bool available: inventoryReady && node !== null && node.ready && node.audio !== null
    readonly property bool muted: available && node.audio.muted
    readonly property real volume: available ? node.audio.volume : 0
    readonly property string deviceName: available ? AudioDevices.name(node) : (microphone ? "Input unavailable" : "Output unavailable")
    readonly property var deviceRows: inventoryReady ? AudioDevices.rows(pipewire.nodes.values, microphone, node ? node.id : -1) : []
    property string deviceError: ""
    property string muteError: ""
    readonly property string actionError: deviceError || muteError
    property bool ownFlip: false
    onMutedChanged: if (ownFlip) {
        flipExpiry.interval = 0;
        flipExpiry.restart();
    }
    onAvailableChanged: if (!available)
        ownFlip = false
    property int pendingDevice: -1
    property int switchTimeout: 2000

    onNodeChanged: {
        ownFlip = false;
        if (node && node.id === pendingDevice) {
            pendingDevice = -1;
            switchDeadline.stop();
        }
    }

    function toggleMute() {
        if (!available)
            return;
        muteError = "";
        const desired = !muted;
        flipExpiry.stop();
        ownFlip = true;
        node.audio.muted = desired;
        if (node.audio.muted !== desired) {
            ownFlip = false;
            muteError = desired ? "Mute was not confirmed." : "Unmute was not confirmed.";
            console.warn("harmony-panel: mute write did not take; microphone:", microphone, "node:", node.id, "requested:", desired, "actual:", node.audio.muted);
        }
    }

    function keyReadback(value, toggleMute) {
        // A volume read also reports mute, but doesn't own a mute transition.
        ownFlip = available && toggleMute && typeof value === "boolean" && value !== muted;
        if (ownFlip) {
            flipExpiry.interval = 700;
            flipExpiry.restart();
        }
    }

    Timer {
        id: flipExpiry
        // Hold through the observed change, but never arm a later passive flip
        // indefinitely if the native property doesn't catch up.
        onTriggered: root.ownFlip = false
    }

    function setVolume(value) {
        if (!available || !Number.isFinite(value))
            return;
        node.audio.volume = Math.max(0, Math.min(1, value));
    }

    function selectDevice(deviceId) {
        const target = pipewire.nodes.values.find(candidate => candidate.id === deviceId && AudioDevices.selectable(candidate, microphone));
        if (!pipewire.ready || !target) {
            deviceError = "That device is no longer available.";
            console.warn("harmony-panel: device unavailable; microphone:", microphone, "id:", deviceId);
            return;
        }
        deviceError = "";
        switchDeadline.stop();
        pendingDevice = deviceId;
        if (microphone)
            pipewire.preferredDefaultAudioSource = target;
        else
            pipewire.preferredDefaultAudioSink = target;
        if (node && node.id === deviceId)
            pendingDevice = -1;
        else
            switchDeadline.restart();
    }

    Timer {
        id: switchDeadline
        interval: root.switchTimeout
        onTriggered: {
            if (root.pendingDevice < 0)
                return;
            root.deviceError = "Device switch was not confirmed.";
            console.warn("harmony-panel: switch unconfirmed; microphone:", root.microphone, "requested:", root.pendingDevice, "actual:", root.node ? root.node.id : -1);
            root.pendingDevice = -1;
        }
    }
}
