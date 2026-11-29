pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import Quickshell.Services.Mpris
import "components"
import "components/PanelStyle.js" as Style

// Compact art beside track text, full-width seek and transport, with a player switcher
// at the top right when more than one player is open.
Controls.Control {
    id: root
    property var media: null
    property bool animationsEnabled: true
    property bool preserveArtwork: Style.nowPlayingPreserveArtwork
    property real cornerScale: PopupStyle.cornerScale
    property Item popupHost: Controls.Overlay.overlay
    readonly property var player: media ? media.player : null
    readonly property var players: media ? media.players : []
    readonly property Item dropdownSurface: switcherDropdown.surface
    // Chromium publishes mpris:length INT64_MAX µs (its infinite duration) for
    // streams without a known length; anything past a day is treated as unknown.
    readonly property bool hasLength: player !== null && player.lengthSupported && player.length > 0 && player.length < 86400
    readonly property bool timingValid: readTiming(positionTick) !== null
    // Keep the timeline's slot, not its reading, while timing is unknown.
    // The slot lasts until the next opening or player switch.
    property var timeline: null
    property bool timelineReserved: false
    property bool changingTrack: false
    property bool awaitingPosition: false
    property int positionTick: 0
    property var layoutPlayer: null
    property bool artReserved: false
    property real artworkAspectRatio: 1
    onPlayerChanged: {
        if (player && player !== layoutPlayer) {
            layoutPlayer = player;
            artReserved = player.trackArtUrl.toString().length > 0;
            resetTimeline(true);
        } else {
            // A temporarily missing source has no mutation authority, but its
            // open layout stays put if the same player returns.
            changingTrack = false;
            awaitingPosition = true;
            updateTimeline();
        }
    }
    onHasLengthChanged: updateTimeline()
    onTimingValidChanged: {
        if (!timingValid && seek.pressed)
            seek.dragCancelled = true;
        updateTimeline();
    }
    Component.onCompleted: updateTimeline()
    implicitWidth: Style.nowPlayingWidth
    readonly property real popupWidth: implicitWidth + 2 * Style.outerInset
    implicitHeight: contents.implicitHeight
    padding: 0

    function reset() {
        closeDropdown();
        layoutPlayer = player;
        artReserved = player !== null && player.trackArtUrl.toString().length > 0 && art.status !== Image.Error;
        resetTimeline();
        root.forceActiveFocus();
    }
    function resetTimeline(playerChanged = false) {
        timeline = null;
        timelineReserved = false;
        if (playerChanged) {
            changingTrack = false;
            awaitingPosition = false;
        }
        updateTimeline();
    }
    function readTiming(_positionTick = 0) {
        // The tick dependency resamples the clock without emitting a service signal.
        // Read the source together: dependent bindings may still be notifying.
        const p = player;
        if (!p || changingTrack || awaitingPosition || !p.lengthSupported || !(p.length > 0 && p.length < 86400) || !p.positionSupported || !Number.isFinite(p.position) || !(p.position >= 0 && p.position <= p.length))
            return null;
        return {
            length: p.length,
            position: p.position
        };
    }
    function updateTimeline() {
        // Even a stream can be followed by a timed track in this same popup.
        if (player)
            timelineReserved = true;
        timeline = readTiming();
    }
    function closeDropdown() {
        switcherDropdown.close();
    }
    function handleEscape() {
        if (!switcherDropdown.visible)
            return false;
        switcherDropdown.close();
        return true;
    }
    function time(seconds) {
        if (!(seconds >= 0))
            return "--:--";
        const total = Math.floor(seconds);
        const minutes = Math.floor(total / 60);
        const rest = total % 60;
        return minutes >= 60 ? Math.floor(minutes / 60) + ":" + String(minutes % 60).padStart(2, "0") + ":" + String(rest).padStart(2, "0") : minutes + ":" + String(rest).padStart(2, "0");
    }

    // Quickshell extrapolates position; resample it once a second while shown.
    Timer {
        objectName: "nowPlayingPositionPoll"
        interval: 1000
        repeat: true
        running: root.visible && root.player !== null && root.player.isPlaying
        onTriggered: {
            // Do not emit positionChanged: only a service update clears the
            // track-change fence, not our clock (or another popup's clock).
            root.positionTick++;
            root.updateTimeline();
        }
    }
    Connections {
        target: root.player
        function onTrackChanged() {
            root.changingTrack = true;
            root.awaitingPosition = true;
        }
        function onPostTrackChanged() {
            root.changingTrack = false;
            root.updateTimeline();
        }
        function onPositionChanged() {
            root.awaitingPosition = false;
            root.updateTimeline();
        }
        function onLengthChanged() {
            root.updateTimeline();
        }
        function onTrackArtUrlChanged() {
            if (root.player.trackArtUrl.toString().length > 0)
                root.artReserved = true;
        }
    }

    FloatingDropdown {
        id: switcherDropdown
        trigger: switcher
        host: root.popupHost
        animationsEnabled: root.animationsEnabled
        horizontalPadding: Style.outerInset
        implicitWidth: Style.nowPlayingSwitcherWidth
        width: Math.min(implicitWidth, host ? Math.max(0, host.width - Style.popupShadowPadding * 2) : implicitWidth)
        onOpened: sourceOptions.itemAt(Math.max(0, root.players.indexOf(root.player)))?.forceActiveFocus(Qt.PopupFocusReason)
        contentItem: Column {
            Repeater {
                id: sourceOptions
                model: root.players
                delegate: PopupCommand {
                    required property var modelData
                    required property int index
                    objectName: "nowPlayingSourceOption" + index
                    width: switcherDropdown.availableWidth
                    text: root.media.label(modelData) + (modelData.isPlaying ? " · Playing" : "")
                    horizontalAlignment: Text.AlignLeft
                    flat: true
                    paintRadius: 0
                    ringInset: true
                    checked: modelData === root.player
                    animationsEnabled: root.animationsEnabled
                    onClicked: {
                        root.media.select(modelData);
                        switcherDropdown.close();
                    }
                }
            }
        }
    }

    contentItem: Column {
        id: contents
        spacing: timelineColumn.visible ? Style.spaceGroup - Style.spaceAttached : Style.spaceGroup
        Row {
            objectName: "nowPlayingHeader"
            width: parent.width
            height: Math.max(Style.nowPlayingArtSize, metadata.implicitHeight)
            spacing: Style.spaceGroup
            Item {
                id: artFrame
                // Reserve geometry through skips; paint only the current ready image.
                visible: root.artReserved
                width: root.preserveArtwork ? Math.min(Style.nowPlayingWidth - Style.spaceGroup - Style.barNowPlayingMinTitle, Math.round(height * root.artworkAspectRatio)) : height
                height: Style.nowPlayingArtSize
                clip: true
                Rectangle {
                    anchors.fill: parent
                    visible: art.status === Image.Ready
                    radius: Style.popupButtonRadius * root.cornerScale
                    color: PopupStyle.buttonFill
                }
                Image {
                    id: art
                    objectName: "nowPlayingArt"
                    anchors.fill: parent
                    visible: status === Image.Ready
                    onStatusChanged: {
                        if (status === Image.Ready) {
                            root.artReserved = true;
                            if (implicitHeight > 0)
                                root.artworkAspectRatio = implicitWidth / implicitHeight;
                        }
                    }
                    source: root.player ? root.player.trackArtUrl : ""
                    // Preserve height for ordinary album covers and video thumbnails.
                    fillMode: root.preserveArtwork ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                    sourceSize: Qt.size((root.preserveArtwork ? Style.nowPlayingWidth : Style.nowPlayingArtSize) * 2, Style.nowPlayingArtSize * 2)
                    asynchronous: true
                    smooth: true
                    mipmap: true
                }
            }
            Item {
                id: metadata
                width: parent.width - (artFrame.visible ? artFrame.width + Style.spaceGroup : 0)
                implicitHeight: Style.nowPlayingArtSize
                // Center the nominal cap bodies within the art, with attached
                // clearance for overshoot and descenders. Strings never set gaps.
                readonly property real bodyHeight: Style.nowPlayingArtSize - 2 * Style.spaceAttached
                readonly property real bodyGap: Math.max(0, (bodyHeight - title.capitalHeight - artist.capitalHeight - album.capitalHeight) / 2)
                Item {
                    id: titleRow
                    y: (metadata.height - metadata.bodyHeight) / 2 + title.capitalHeight - title.baselineOffset
                    width: parent.width
                    height: title.implicitHeight
                    z: 1
                    NowPlayingText {
                        id: title
                        objectName: "nowPlayingTitle"
                        width: parent.width - (switcher.visible ? switcher.width + Style.spaceRelated : 0)
                        text: root.player ? root.player.trackTitle || root.media.label(root.player) : "Nothing playing"
                        font.pixelSize: Style.popupTitleSize
                        font.bold: true
                        color: PopupStyle.foreground
                        animationsEnabled: root.animationsEnabled
                        popupHost: root.popupHost
                        suppressed: switcherDropdown.visible
                    }
                    PopupDisclosure {
                        id: switcher
                        objectName: "nowPlayingSwitcher"
                        anchors.right: parent.right
                        // Align text baselines; the full target may overhang the line.
                        // Keep that target above the artist's adjacent hover viewport.
                        y: title.baselineOffset - contentItem.y - label.y - label.baselineOffset
                        z: 1
                        visible: root.players.length > 1
                        // Leave at least half the title row for the track name.
                        width: Math.min(implicitWidth, (parent.width - Style.spaceRelated) / 2)
                        compact: true
                        font.pixelSize: Style.quietSize
                        label.wrapMode: Text.NoWrap
                        label.elide: Text.ElideRight
                        text: root.media ? root.media.label(root.player) : ""
                        expanded: switcherDropdown.visible
                        animationsEnabled: root.animationsEnabled
                        cornerScale: root.cornerScale
                        Accessible.name: "Player: " + text
                        onVisibleChanged: if (!visible)
                            switcherDropdown.close()
                        onClicked: switcherDropdown.visible ? switcherDropdown.close() : switcherDropdown.open()
                        PopupTooltip {
                            target: switcher
                            host: root.popupHost
                            text: switcher.text
                            textElided: switcher.label.truncated
                            suppressed: switcherDropdown.visible
                            animationsEnabled: root.animationsEnabled
                        }
                    }
                }
                NowPlayingText {
                    id: artist
                    y: titleRow.y + title.baselineOffset + metadata.bodyGap + capitalHeight - baselineOffset
                    objectName: "nowPlayingArtist"
                    width: parent.width
                    text: root.player ? root.player.trackArtist : ""
                    font.pixelSize: Style.primarySize
                    color: PopupStyle.foreground
                    animationsEnabled: root.animationsEnabled
                    popupHost: root.popupHost
                    suppressed: switcherDropdown.visible
                }
                NowPlayingText {
                    id: album
                    y: artist.y + artist.baselineOffset + metadata.bodyGap + capitalHeight - baselineOffset
                    objectName: "nowPlayingAlbum"
                    width: parent.width
                    text: root.player ? root.player.trackAlbum : ""
                    font.pixelSize: Style.secondarySize
                    color: PopupStyle.secondary
                    animationsEnabled: root.animationsEnabled
                    popupHost: root.popupHost
                    suppressed: switcherDropdown.visible
                }
            }
        }
        Column {
            id: timelineColumn
            width: parent.width
            visible: root.timelineReserved
            // Shift the timeline down an attached gap without moving transport.
            topPadding: 2 * Style.spaceAttached
            // Leave the seek focus ring clear of the timestamp labels.
            spacing: Style.spaceAttached
            VolumeSlider {
                id: seek
                objectName: "nowPlayingSeek"
                width: parent.width
                appearance: "rounded"
                animationsEnabled: root.animationsEnabled
                enabled: root.timingValid && root.player.canSeek
                known: root.timingValid && root.timeline !== null
                from: 0
                to: root.timeline ? root.timeline.length : 1
                stepSize: 0
                Accessible.name: "Position"
                property var dragPlayer: null
                property int dragTrack: -1
                property bool dragCancelled: false
                onPressedChanged: {
                    if (pressed) {
                        dragPlayer = root.player;
                        dragTrack = root.player ? root.player.uniqueId : -1;
                    }
                    dragCancelled = false;
                }
                // Follow playback except while the user drags.
                Binding on value {
                    when: !seek.pressed || !seek.enabled || seek.dragCancelled
                    value: root.timeline ? root.timeline.position : 0
                }
                onMoved: if (enabled && root.readTiming() !== null && root.player.canSeek && !dragCancelled && (!pressed || (dragPlayer === root.player && dragTrack === root.player.uniqueId)))
                    root.player.position = value
            }
            Item {
                x: seek.background.x + Style.spaceAttached / 2
                width: seek.background.width - Style.spaceAttached
                height: elapsed.implicitHeight
                Text {
                    id: elapsed
                    objectName: "nowPlayingElapsed"
                    text: root.time(root.timingValid ? seek.value : -1)
                    font.pixelSize: Style.quietSize
                    font.features: {
                        "tnum": 1
                    }
                    color: root.timingValid ? PopupStyle.secondary : PopupStyle.disabledText
                }
                Text {
                    objectName: "nowPlayingDuration"
                    anchors.right: parent.right
                    text: root.time(root.timingValid ? root.player.length : -1)
                    font.pixelSize: Style.quietSize
                    font.features: {
                        "tnum": 1
                    }
                    color: root.timingValid ? PopupStyle.secondary : PopupStyle.disabledText
                }
            }
        }
        Row {
            objectName: "nowPlayingTransport"
            width: parent.width
            // Bring controls toward the timeline, keeping the popup's reserved height.
            transform: Translate {
                y: -Style.spaceAttached
            }
            readonly property real slot: Style.nowPlayingTransportHeight
            // Equal gaps between all five buttons, flush with the text column.
            spacing: (width - 4 * slot - playButton.width) / 4
            TransportButton {
                width: parent.slot
                kind: "shuffle"
                name: "Shuffle"
                visible: true
                enabled: root.player !== null && root.player.shuffleSupported
                checked: root.player !== null && root.player.shuffle
                onClicked: root.player.shuffle = !root.player.shuffle
            }
            TransportButton {
                width: parent.slot
                kind: "previous"
                name: "Previous"
                enabled: root.player !== null && root.player.canGoPrevious
                onClicked: root.player.previous()
            }
            TransportButton {
                id: playButton
                width: 64
                kind: root.player && root.player.isPlaying ? "pause" : "play"
                name: root.player && root.player.isPlaying ? "Pause" : "Play"
                primary: true
                enabled: root.player !== null && root.player.canTogglePlaying
                onClicked: root.player.togglePlaying()
            }
            TransportButton {
                width: parent.slot
                kind: "next"
                name: "Next"
                enabled: root.player !== null && root.player.canGoNext
                onClicked: root.player.next()
            }
            TransportButton {
                width: parent.slot
                kind: root.player && root.player.loopState === MprisLoopState.Track ? "repeat-one" : "repeat"
                name: "Repeat"
                enabled: root.player !== null && root.player.loopSupported
                checked: root.player !== null && root.player.loopState !== MprisLoopState.None
                // None → Playlist → Track → None, as most players cycle.
                onClicked: root.player.loopState = root.player.loopState === MprisLoopState.None ? MprisLoopState.Playlist : root.player.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
            }
        }
    }

    component TransportButton: Controls.Button {
        id: button
        property string kind: "play"
        property string name: ""
        property bool primary: false
        // Material Design Icons from the bar's Nerd Font.
        readonly property var glyphs: ({
                "shuffle": 0xf049d,
                "previous": 0xf04ae,
                "play": 0xf040a,
                "pause": 0xf03e4,
                "next": 0xf04ad,
                "repeat": 0xf0456,
                "repeat-one": 0xf0458
            })
        // Unsupported controls recede well below the shared disabled text tone.
        readonly property color ink: !enabled ? Qt.rgba(PopupStyle.foreground.r, PopupStyle.foreground.g, PopupStyle.foreground.b, 0.28) : primary ? PopupStyle.activeForeground : checked ? PopupStyle.activeBackground : PopupStyle.foreground
        height: Style.nowPlayingTransportHeight
        hoverEnabled: true
        checkable: false
        Accessible.name: name
        Accessible.checkable: kind === "shuffle" || kind.startsWith("repeat")
        Accessible.checked: checked
        background: Item {
            Rectangle {
                anchors.centerIn: parent
                width: button.primary ? button.width : Style.nowPlayingTransportHeight
                height: Style.nowPlayingTransportHeight
                radius: Style.popupButtonRadius * root.cornerScale
                // Borderless secondary controls paint only on hover, press and focus.
                color: button.primary ? (button.down ? Qt.darker(PopupStyle.activeBackground, 1.12) : button.hovered ? PopupStyle.emphasize(PopupStyle.activeBackground, 1.08) : PopupStyle.activeBackground) : !button.enabled ? "transparent" : button.down ? PopupStyle.buttonPressed : button.visualFocus ? PopupStyle.buttonFocus : button.hovered ? PopupStyle.buttonHover : "transparent"
                PopupFocusRing {
                    active: button.visualFocus
                    targetRadius: parent.radius
                }
            }
        }
        contentItem: Text {
            text: String.fromCodePoint(button.glyphs[button.kind] || 0x3f)
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: button.primary ? 26 : 22
            color: button.ink
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
