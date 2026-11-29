import QtQuick
import Quickshell
import Quickshell.Io
import "AudioDevices.js" as AudioDevices

Scope {
    id: root
    required property var pipewire
    required property var node
    property bool microphone: false
    readonly property bool available: pipewire.ready && node !== null && node.ready && node.audio !== null
    readonly property bool muted: available && node.audio.muted
    readonly property real volume: available ? node.audio.volume : 0
    readonly property string deviceName: available ? AudioDevices.name(node) : (microphone ? "Input unavailable" : "Output unavailable")
    readonly property var deviceRows: pipewire.ready ? AudioDevices.rows(pipewire.nodes.values, microphone, node ? node.id : -1) : []
    property string deviceError: ""
    property string muteError: ""
    property string mixerError: ""
    readonly property string actionError: deviceError || muteError || mixerError
    property bool ownFlip: false
    onMutedChanged: Qt.callLater(clearOwnFlip)
    onAvailableChanged: if (!available)
        ownFlip = false
    property int pendingDevice: -1
    property int switchTimeout: 2000
    property bool mixerAttempted: false
    property bool mixerStarted: false
    // Injectable transport for isolated tests. Production owns exactly one per direction.
    property var mixerProcess: launcher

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
        ownFlip = true;
        node.audio.muted = desired;
        if (node.audio.muted !== desired) {
            ownFlip = false;
            muteError = desired ? "Mute was not confirmed." : "Unmute was not confirmed.";
            console.warn("harmony-panel: mute write did not take; microphone:", microphone, "node:", node.id, "requested:", desired, "actual:", node.audio.muted);
        }
    }

    function clearOwnFlip() {
        ownFlip = false;
    }

    function keyReadback(value) {
        if (available && typeof value === "boolean" && value !== muted)
            ownFlip = true;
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

    function openMixer() {
        if (mixerProcess.running)
            return;
        mixerError = "";
        mixerAttempted = true;
        mixerStarted = false;
        // Bound compositor admission, not the detached terminal's lifetime.
        // Only fixed commands enter this shell expression; admission is not app readiness.
        mixerProcess.command = ["timeout", "--kill-after=1s", "10s", "hyprctl", "dispatch", "hl.dsp.exec_cmd('xdg-terminal-exec --app-id=org.harmony.wiremix -- wiremix" + (microphone ? " -v recording" : "") + "')"];
        mixerProcess.running = true;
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

    Connections {
        target: root.mixerProcess
        function onStarted() {
            root.mixerStarted = true;
        }
        function onRunningChanged() {
            if (!root.mixerProcess.running && root.mixerAttempted && !root.mixerStarted) {
                root.mixerAttempted = false;
                root.mixerError = "Could not request audio mixer.";
                console.error("harmony-panel: mixer admission request failed to start; microphone:", root.microphone);
            }
        }
        function onExited(exitCode, exitStatus) {
            root.mixerAttempted = false;
            if (exitCode !== 0 || exitStatus !== 0) {
                root.mixerError = "Could not request audio mixer.";
                console.error("harmony-panel: mixer admission request failed:", JSON.stringify(root.mixerProcess.command), "exitCode:", exitCode, "exitStatus:", exitStatus);
            }
        }
    }

    Process {
        id: launcher
        stderr: SplitParser {
            onRead: data => console.warn("harmony-panel launcher stderr; microphone:", root.microphone, data)
        }
        stdout: SplitParser {
            // Drain compositor admission output, which does not confirm app readiness.
            onRead: data => {}
        }
    }
}
