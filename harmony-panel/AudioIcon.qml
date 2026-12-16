import QtQuick
import "assets/icons" as Icons

Item {
    id: root
    property bool microphone: false
    property bool muted: false
    property real volume: 0
    property color color: "#e0e0e0"
    readonly property bool heavy: Icons.IconStyle.heavy
    // Separate fixed microphone/speaker unions include mute and maximum waves.
    readonly property rect headerOpticalBounds: microphone
        ? (heavy ? Qt.rect(-0.5, 0, 16.5, 16.5) : Qt.rect(1.375, 1.5, 13.25, 14.125))
        : (heavy ? Qt.rect(2.5, 3, 18.5, 16.5) : Qt.rect(3.5, 3.75, 17.125, 14.5))
    // Where the mute square centers, relative to the largest-state optical
    // center, tuned by eye on a 2x screen (0.5px steps land on device pixels).
    // The speaker's waves widen its optical box to the right, so its muted ink
    // box centers 1.125px (heavy 1.25px) left; the solid body outweighs the
    // thin slash, so the square sits further left still. The microphone's ink
    // is centered, but its stand reads slightly right.
    readonly property real mutedInkOffsetX: microphone ? 0.5 : heavy ? -2.25 : -2
    implicitWidth: microphone ? 16 : speakerArtwork.implicitWidth
    implicitHeight: microphone ? 16 : speakerArtwork.implicitHeight

    SpeakerIcon {
        id: speakerArtwork
        objectName: "speakerVector"
        anchors.fill: parent
        visible: !root.heavy && !root.microphone
        volume: root.volume
        muted: root.muted
        color: root.color
    }
    CustomIcon {
        objectName: "microphoneVector"
        anchors.fill: parent
        visible: !root.heavy && root.microphone
        kind: "microphone"
        muted: root.muted
        color: root.color
    }
    HeavyIcon {
        anchors.centerIn: parent
        visible: root.heavy
        kind: root.microphone ? (root.muted ? "microphone-muted" : "microphone") : root.muted ? "speaker-muted" : "speaker-" + speakerArtwork.waves
        color: root.color
    }
}
