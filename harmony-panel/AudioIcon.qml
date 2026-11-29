import QtQuick
import "assets/icons" as Icons
import "AudioIcons.js" as AudioIcons

Item {
    id: root
    property string profile: "ripple"
    property string fontFamily: AudioIcons.fontFamily(profile)
    property bool microphone: false
    property bool muted: false
    property real volume: 0
    property color color: "#e0e0e0"
    readonly property bool heavy: Icons.IconStyle.heavy
    readonly property bool ripple: profile === "ripple"
    // Separate fixed microphone/speaker unions include mute and maximum waves.
    readonly property rect headerOpticalBounds: !heavy && !ripple ? Qt.rect(0, 0, 0, 0) : microphone ? (heavy ? Qt.rect(-0.5, 0, 16.5, 16.5) : Qt.rect(1.375, 1.5, 13.25, 14.125)) : (heavy ? Qt.rect(2.5, 3, 18.5, 16.5) : Qt.rect(3.5, 3.75, 17.125, 14.5))
    // Where the mute square centers, relative to the largest-state optical
    // center, tuned by eye on a 2x screen (0.5px steps land on device pixels).
    // The speaker's waves widen its optical box to the right, so its muted ink
    // box centers 1.125px (heavy 1.25px) left; the solid body outweighs the
    // thin slash, so the square sits further left still. The microphone's ink
    // is centered, but its stand reads slightly right.
    readonly property real mutedInkOffsetX: !(heavy || ripple) ? 0 : microphone ? 0.5 : heavy ? -2.25 : -2
    readonly property string resolvedFontFamily: heavy || ripple ? "QML vector" : glyph.resolvedFontFamily
    implicitWidth: ripple && !microphone ? speakerArtwork.implicitWidth : 16
    implicitHeight: ripple && !microphone ? speakerArtwork.implicitHeight : 16

    GlyphIcon {
        id: glyph
        objectName: "audioGlyph"
        verticalInkCentered: true
        // Keep the speaker body fixed when waves or the mute slash change its bounds.
        verticalReferenceBaseline: !root.microphone
        anchors.fill: parent
        visible: !root.heavy && !root.ripple
        text: AudioIcons.glyph(root.microphone, root.muted, root.volume, root.profile)
        referenceText: root.microphone ? text : AudioIcons.glyph(false, false, 1, root.profile)
        anchorToReferenceOrigin: !root.microphone && (root.profile === "waybar" || root.ripple)
        // Installed JetBrainsMono Nerd Font speaker left bearings, in em:
        // low .112, source 0, off 0. Source and off share the same body origin.
        referenceOriginOffset: anchorToReferenceOrigin && !root.muted && !(root.volume > 0) ? -0.112 * fontSize : 0
        // Native bitmap snapping moves the body when its side bearing changes.
        renderType: anchorToReferenceOrigin ? Text.CurveRendering : Text.NativeRendering
        fontFamily: root.fontFamily
        // Local optical correction: Nerd Font source bars are shorter than the mic.
        fontSize: root.profile === "waybar" ? (root.microphone ? 17 : 19) : AudioIcons.fontSize(root.microphone, root.profile)
        hintingPreference: anchorToReferenceOrigin || root.fontFamily === "Material Symbols Rounded" ? Font.PreferNoHinting : Font.PreferFullHinting
        fontAxes: AudioIcons.axes(root.profile)
        color: root.color
    }
    SpeakerIcon {
        id: speakerArtwork
        objectName: "speakerVector"
        anchors.fill: parent
        visible: !root.heavy && root.ripple && !root.microphone
        volume: root.volume
        muted: root.muted
        color: root.color
    }
    CustomIcon {
        objectName: "microphoneVector"
        anchors.fill: parent
        visible: !root.heavy && root.ripple && root.microphone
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
