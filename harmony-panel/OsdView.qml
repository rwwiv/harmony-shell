pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "components" as Shared
import "components/PanelStyle.js" as Style

Rectangle {
    id: root

    property var snapshot: ({
            "kind": "output",
            "level": -1,
            "muted": false,
            "text": ""
        })
    property color foreground: Shared.PopupStyle.foreground
    property real sizeScale: Style.osdSizeScale
    property bool animationsEnabled: true
    property bool presented: true
    property real cornerRadius: height / 2
    readonly property real contentScale: Style.osdScale * sizeScale
    readonly property bool audio: snapshot.kind === "output" || snapshot.kind === "input"
    readonly property bool media: ["media", "media-pause", "media-stop", "media-next", "media-previous"].includes(snapshot.kind)
    readonly property bool hasLevel: Number.isFinite(snapshot.level) && snapshot.level >= 0
    readonly property int keyboardSteps: snapshot.kind === "keyboard" && Number.isInteger(snapshot.maximum)
        && snapshot.maximum > 0 && Number.isInteger(snapshot.current)
        && snapshot.current >= 0 && snapshot.current <= snapshot.maximum ? snapshot.maximum : 0
    // Dense ranges retain the continuous level rather than painting subpixel ticks.
    readonly property bool segmented: keyboardSteps > 0
        && keyboardSteps * 6 * contentScale <= track.width
    property real muteAmount: 0
    property bool initialized: false
    property string previousKind: ""
    property bool previousMuted: false
    property bool wasPresented: false
    // The host keeps this view alive while hidden. Remember only displayed
    // presentation targets, never hidden snapshot updates or observed history.
    property string lastPresentedKind: ""
    property bool lastPresentedMuted: false

    function syncShape(allowMotion) {
        const isAudio = snapshot.kind === "output" || snapshot.kind === "input";
        const isMuted = isAudio && snapshot.muted === true;
        const target = isMuted || media ? 1 : 0;
        const changed = previousKind === snapshot.kind && previousMuted !== isMuted;
        // Repeated level readings must not restart a running mute transition.
        if (!allowMotion || !initialized || !presented || !animationsEnabled || !isAudio || (isMuted && !hasLevel)) {
            morph.stop();
            muteAmount = target;
        } else if (isMuted && (!wasPresented || previousKind !== snapshot.kind)) {
            morph.stop();
            // Paint the current retained level, never invent a prior mute state.
            muteAmount = 0;
            morph.from = muteAmount;
            morph.to = target;
            morph.start();
        } else if (!wasPresented && !isMuted && lastPresentedKind === snapshot.kind && lastPresentedMuted) {
            morph.stop();
            // Reopen from the last displayed pill without delaying unmute.
            muteAmount = 1;
            morph.from = muteAmount;
            morph.to = target;
            morph.start();
        } else if (wasPresented && changed) {
            morph.stop();
            morph.from = muteAmount;
            morph.to = target;
            if (muteAmount !== target)
                morph.start();
        } else if (!wasPresented || previousKind !== snapshot.kind || changed) {
            morph.stop();
            muteAmount = target;
        }
        wasPresented = presented;
        previousKind = snapshot.kind;
        previousMuted = isMuted;
        if (presented) {
            lastPresentedKind = snapshot.kind;
            lastPresentedMuted = isMuted;
        }
    }

    // Snapshot and presentation change together on a fresh show. Coalesce their
    // bindings before consuming the event, independent of notification order.
    // Schedule the bound method, not a wrapper whose context can outlive the
    // view when its host is replaced.
    onSnapshotChanged: Qt.callLater(root.syncShape, true)
    onPresentedChanged: {
        if (!presented)
            syncShape(false);
        else
            Qt.callLater(root.syncShape, true);
    }
    onAnimationsEnabledChanged: syncShape(false)
    Component.onCompleted: {
        wasPresented = false;
        initialized = true;
        syncShape(true);
    }

    NumberAnimation {
        id: morph
        target: root
        property: "muteAmount"
        duration: Style.osdMorphDuration
        easing.type: Easing.InOutCubic
    }

    width: (Style.osdWidth + (Style.osdMutedWidth - Style.osdWidth) * muteAmount) * sizeScale
    height: (Style.osdHeight + (Style.osdMutedHeight - Style.osdHeight) * muteAmount) * sizeScale
    radius: cornerRadius
    color: Shared.PopupStyle.osdSurface
    border.width: Style.osdBorderWidth
    border.color: Shared.PopupStyle.osdEdge

    Shared.FloatShadow {
        // Below the frame's own fill.
        z: -1
        anchors.fill: parent
        radius: root.radius
    }

    Item {
        objectName: "osdControls"
        anchors.fill: parent

        AudioIcon {
            objectName: "osdAudioIcon"
            readonly property real stripX: 12 * root.contentScale + 11 * (root.contentScale - 1)
            x: stripX + ((parent.width - width) / 2 - stripX) * root.muteAmount
            y: (parent.height - height) / 2 - (microphone && !heavy && ripple ? Style.osdMicrophoneOpticalLift * scale : 0)
            width: 22
            height: 22
            scale: root.contentScale * (1 + (Style.osdMutedIconScale - 1) * root.muteAmount)
            visible: root.audio
            microphone: root.snapshot.kind === "input"
            muted: root.snapshot.muted === true
            volume: Math.max(0, root.snapshot.level)
            color: root.foreground
        }

        Shape {
            objectName: "osdStatusIcon"
            x: root.media ? (parent.width - width) / 2 : 12 * root.contentScale + 11 * (root.contentScale - 1)
            y: (parent.height - height) / 2
            width: 22
            height: 22
            scale: root.contentScale * (root.media ? Style.osdMutedIconScale : 1)
            visible: !root.audio
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: root.foreground
                strokeWidth: 1.5
                fillColor: root.media ? root.foreground : "transparent"

                PathSvg {
                    path: root.snapshot.kind === "brightness" ? "M11 6 A5 5 0 1 1 10.99 6 M11 1 V3 M11 19 V21 M1 11 H3 M19 11 H21 M4 4 L5.5 5.5 M16.5 16.5 L18 18 M4 18 L5.5 16.5 M16.5 5.5 L18 4" : root.snapshot.kind === "keyboard" ? "M5 16.25 L6.5 12.25 H15.5 L17 16.25 Z M11 8.45 V5.05 M13.54 8.18 L15.35 5.3 M8.46 8.18 L6.65 5.3 M16.39 9.62 L19.45 8.13 M5.61 9.62 L2.55 8.13" : root.snapshot.kind === "media" ? "M7 4 L18 11 L7 18 Z" : root.snapshot.kind === "media-pause" ? "M6 4 H9.5 V18 H6 Z M12.5 4 H16 V18 H12.5 Z" : root.snapshot.kind === "media-stop" ? "M5 5 H17 V17 H5 Z" : root.snapshot.kind === "media-next" ? "M4 4 L13 11 L4 18 Z M17 4 V18" : root.snapshot.kind === "media-previous" ? "M18 4 L9 11 L18 18 Z M5 4 V18" : root.snapshot.kind === "touchpad" ? "M3 3 H19 V19 H3 Z M3 14 H19 M11 14 V19" : root.snapshot.kind === "touchscreen" ? "M4 2 H18 V20 H4 Z M9 17 H13" : "M11 2 A9 9 0 1 1 10.99 2 M11 6 V12 M11 15 V17"
                }
            }
        }

        Rectangle {
            id: track

            objectName: "osdTrack"
            x: 46 * root.contentScale
            y: (parent.height - height) / 2
            // Match the speaker's left ink clearance, including its 3.5px bearing.
            width: Math.max(0, root.width - x - 15.5 * root.contentScale)
            height: 4 * root.contentScale
            radius: height / 2
            visible: root.hasLevel && !root.media
            opacity: 1 - root.muteAmount
            color: root.segmented ? "transparent" : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.2)

            Rectangle {
                objectName: "osdFill"
                visible: !root.segmented
                width: parent.width * Math.max(0, Math.min(1, root.snapshot.level)) * (1 - root.muteAmount)
                height: parent.height
                radius: height / 2
                color: root.foreground
            }

            Row {
                anchors.fill: parent
                spacing: 3 * root.contentScale
                visible: root.segmented
                Repeater {
                    model: root.segmented ? root.keyboardSteps : 0
                    Rectangle {
                        required property int index
                        objectName: "osdKeyboardStep" + index
                        width: (track.width - (root.keyboardSteps - 1) * 3 * root.contentScale) / root.keyboardSteps
                        height: track.height
                        radius: height / 2
                        color: index < root.snapshot.current ? root.foreground
                            : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.2)
                    }
                }
            }
        }

        Text {
            objectName: "osdMessage"
            x: track.x
            width: track.width
            height: parent.height
            visible: !root.hasLevel && !root.media
            opacity: 1 - root.muteAmount
            text: root.hasLevel || root.media ? "" : root.snapshot.text || "—"
            color: root.foreground
            font.pixelSize: Math.max(1, Math.round(Style.primarySize * root.contentScale))
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignLeft
            elide: Text.ElideRight
        }
    }
}
