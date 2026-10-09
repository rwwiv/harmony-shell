import QtQuick
import Quickshell.Services.Pipewire
import "AudioStreams.js" as AudioStreams

QtObject {
    id: root
    readonly property var trackedStreams: Pipewire.ready ? AudioStreams.streams(Pipewire.nodes.values, PwNodeType.AudioInStream).concat(AudioStreams.streams(Pipewire.nodes.values, PwNodeType.AudioOutStream)) : []
    readonly property var playbackRows: Pipewire.ready ? AudioStreams.rows(trackedStreams, PwNodeType.AudioOutStream) : []
    readonly property var recordingRows: Pipewire.ready ? AudioStreams.rows(trackedStreams, PwNodeType.AudioInStream) : []
    property string errorText: ""
    property PwObjectTracker tracker: PwObjectTracker {
        objects: root.trackedStreams
    }
    // Bound warning rate during repeated slider events on a disappearing stream.
    property Timer warningCooldown: Timer {
        interval: 2000
    }

    function setVolume(id: int, value: real, microphone: bool) {
        errorText = AudioStreams.setVolume(Pipewire.nodes.values, Pipewire.ready, microphone ? PwNodeType.AudioInStream : PwNodeType.AudioOutStream, id, value);
        if (errorText && !warningCooldown.running) {
            console.warn("harmony-panel: stream volume rejected; id:", id, "microphone:", microphone, "volume:", value, "error:", errorText);
            warningCooldown.start();
        }
    }
}
