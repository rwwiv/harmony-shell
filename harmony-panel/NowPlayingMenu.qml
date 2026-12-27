pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import Quickshell
import Quickshell.Services.Mpris
import "components"
import "components/PanelStyle.js" as Style

// Compact art beside track text, full-width seek and transport, with a player switcher
// at the top right when more than one player is open.
Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property var adwaita: null
    readonly property int frameContentPadding: adwaita ? 18 : Style.outerInset
    readonly property color foreground: adwaita?.foreground ?? PopupStyle.foreground
    readonly property color secondary: adwaita?.secondary ?? PopupStyle.secondary
    readonly property color disabledInk: adwaita?.disabled ?? PopupStyle.disabledText
    property var media: null
    property bool animationsEnabled: true
    property bool preserveArtwork: Style.nowPlayingPreserveArtwork
    property real cornerScale: PopupStyle.cornerScale
    property Item popupHost: Controls.Overlay.overlay
    readonly property var player: media ? media.player : null
    readonly property bool canControl: player !== null && player.canControl
    readonly property var players: media ? media.players : []
    readonly property Item dropdownSurface: switcherDropdown.surface
    // Chromium publishes mpris:length INT64_MAX µs (its infinite duration) for
    // streams without a known length; anything past a day is treated as unknown.
    readonly property bool hasLength: player !== null && player.lengthSupported && player.length > 0 && player.length < 86400
    readonly property bool timingValid: readTiming(positionTick) !== null
    // Keep the timeline's slot, not its reading, while timing is unknown.
    // The slot lasts until the next opening or player switch.
    property var timeline: null
    onTimelineChanged: seek.followPlayback()
    property bool timelineReserved: false
    property bool changingTrack: false
    property bool awaitingPosition: false
    property int positionTick: 0
    property var layoutPlayer: null
    property bool artReserved: false
    property real artworkAspectRatio: 1
    readonly property real artworkDecodeScale: QsWindow.window?.devicePixelRatio ?? 2
    onPlayerChanged: {
        seek.cancelDrag();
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
    onTimingValidChanged: updateTimeline()
    Component.onCompleted: updateTimeline()
    implicitWidth: Style.nowPlayingWidth
    readonly property real popupWidth: implicitWidth + 2 * frameContentPadding
    implicitHeight: contents.implicitHeight
    padding: 0

    function reset() {
        seek.cancelDrag();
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
            seek.cancelDrag();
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
        adwaita: root.adwaita
        trigger: switcher
        host: root.popupHost
        animationsEnabled: root.animationsEnabled
        implicitWidth: Style.nowPlayingSwitcherWidth
        width: Math.min(implicitWidth, host ? Math.max(0, host.width - Style.popupShadowPadding * 2) : implicitWidth)
        property int openReason: Qt.MouseFocusReason
        entranceFadeEnabled: openReason === Qt.MouseFocusReason
        onOpened: {
            sourceOptions.itemAt(Math.max(0, root.players.indexOf(root.player)))?.forceActiveFocus(openReason);
            viewport.revealFocus();
        }
        onClosed: {
            scroll.stop();
            if (switcher.visible && switcher.enabled)
                switcher.forceActiveFocus(openReason);
        }
        contentItem: Flickable {
            id: viewport
            implicitHeight: sources.implicitHeight
            contentHeight: sources.implicitHeight
            contentWidth: width
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            Controls.ScrollBar.vertical: PopupScrollIndicator {
                adwaita: root.adwaita
                view: viewport
            }
            TouchpadScrollController {
                id: scroll
                flickable: viewport
                enabled: switcherDropdown.visible && viewport.contentHeight > viewport.height
                wheelStep: Style.popupCommandHeight
            }
            function revealFocus() {
                if (!switcherDropdown.visible || height <= 0)
                    return;
                const row = sources.children.find(item => item.activeFocus);
                if (!row)
                    return;
                scroll.stop();
                if (row.y < contentY || row.height > height)
                    contentY = row.y;
                else if (row.y + row.height > contentY + height)
                    contentY = row.y + row.height - height;
            }
            onHeightChanged: Qt.callLater(revealFocus)
            onContentHeightChanged: Qt.callLater(revealFocus)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Home)
                    sourceOptions.itemAt(0)?.forceActiveFocus(Qt.BacktabFocusReason);
                else if (event.key === Qt.Key_End)
                    sourceOptions.itemAt(sourceOptions.count - 1)?.forceActiveFocus(Qt.TabFocusReason);
                else
                    return;
                event.accepted = true;
                revealFocus();
            }
        }
        Column {
            id: sources
            parent: viewport.contentItem
            x: Style.outerInset
            width: Math.max(0, viewport.width - 2 * x)
            Repeater {
                id: sourceOptions
                model: root.players
                delegate: PopupCommand {
                    adwaita: root.adwaita
                    required property var modelData
                    required property int index
                    objectName: "nowPlayingSourceOption" + index
                    width: sources.width
                    onActiveFocusChanged: if (activeFocus)
                        viewport.revealFocus()
                    Keys.onUpPressed: sourceOptions.itemAt(index - 1)?.forceActiveFocus(Qt.BacktabFocusReason)
                    Keys.onDownPressed: sourceOptions.itemAt(index + 1)?.forceActiveFocus(Qt.TabFocusReason)
                    text: root.media.label(modelData) + (modelData.isPlaying ? " · Playing" : "")
                    horizontalAlignment: Text.AlignLeft
                    flat: true
                    paintRadius: root.adwaita?.controlRadius ?? 0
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
                readonly property real maximumWidth: root.preserveArtwork
                    ? Style.nowPlayingWidth - Style.spaceGroup - Style.barNowPlayingMinTitle : Style.nowPlayingArtSize
                // Reserve geometry through skips; paint only the current ready image.
                visible: root.artReserved
                width: root.preserveArtwork ? Math.min(maximumWidth, Math.round(height * root.artworkAspectRatio)) : height
                height: Style.nowPlayingArtSize
                clip: true
                Rectangle {
                    anchors.fill: parent
                    visible: art.status === Image.Ready
                    radius: Style.popupButtonRadius * root.cornerScale
                    color: root.adwaita?.button ?? PopupStyle.buttonFill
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
                    sourceSize: Qt.size(Math.min(Style.nowPlayingArtDecodeLimit, Math.ceil(artFrame.maximumWidth * root.artworkDecodeScale)),
                                        Math.min(Style.nowPlayingArtDecodeLimit, Math.ceil(Style.nowPlayingArtSize * root.artworkDecodeScale)))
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
                        color: root.foreground
                        animationsEnabled: root.animationsEnabled
                        popupHost: root.popupHost
                        suppressed: switcherDropdown.visible
                    }
                    PopupDisclosure {
                        id: switcher
                        adwaita: root.adwaita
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
                        onClicked: {
                            if (switcherDropdown.visible) {
                                switcherDropdown.close();
                                return;
                            }
                            switcherDropdown.openReason = visualFocus ? Qt.TabFocusReason : Qt.MouseFocusReason;
                            switcherDropdown.open();
                        }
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
                    color: root.foreground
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
                    color: root.secondary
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
                adwaita: root.adwaita
                objectName: "nowPlayingSeek"
                width: parent.width
                appearance: "rounded"
                animationsEnabled: root.animationsEnabled
                enabled: root.canControl && root.timingValid && root.player.canSeek
                known: root.timingValid && root.timeline !== null
                from: 0
                to: 1
                stepSize: 0
                // Native Slider previews position, changing value only on
                // pointer release or a keyboard step, never on grab loss.
                live: false
                Accessible.name: "Position"
                property var dragPlayer: null
                property double dragTrack: -1
                property real dragLength: 0
                readonly property bool dragging: dragPlayer !== null
                function cancelDrag() {
                    dragPlayer = null;
                }
                function followPlayback() {
                    if (pressed)
                        return;
                    // Set the range first so a returning position isn't clamped
                    // to the unknown-duration placeholder.
                    to = root.timeline ? root.timeline.length : 1;
                    value = root.timeline ? root.timeline.position : 0;
                }
                onEnabledChanged: if (!enabled)
                    cancelDrag()
                onVisibleChanged: if (!visible)
                    cancelDrag()
                onPressedChanged: {
                    if (pressed && enabled && visible) {
                        dragTrack = root.player.uniqueId;
                        dragLength = root.player.length;
                        dragPlayer = root.player;
                    } else {
                        cancelDrag();
                        // Grab loss leaves position at the preview. Reconcile
                        // it even when the playback value hasn't changed.
                        value = valueAt(position);
                        followPlayback();
                    }
                }
                onValueChanged: {
                    if (!pressed || !dragging || !enabled || !visible || dragPlayer !== root.player || dragTrack !== dragPlayer.uniqueId || dragLength !== dragPlayer.length || root.readTiming() === null)
                        return;
                    dragPlayer.position = value;
                }
            }
            Item {
                x: seek.background.x + Style.spaceAttached / 2
                width: seek.background.width - Style.spaceAttached
                height: elapsed.implicitHeight
                Text {
                    id: elapsed
                    font.family: root.font.family
                    objectName: "nowPlayingElapsed"
                    text: root.time(root.timingValid ? seek.valueAt(seek.position) : -1)
                    font.pixelSize: Style.quietSize
                    font.features: {
                        "tnum": 1
                    }
                    color: root.timingValid ? root.secondary : root.disabledInk
                }
                Text {
                    objectName: "nowPlayingDuration"
                    anchors.right: parent.right
                    text: root.time(root.timingValid ? root.player.length : -1)
                    font.family: root.font.family
                    font.pixelSize: Style.quietSize
                    font.features: {
                        "tnum": 1
                    }
                    color: root.timingValid ? root.secondary : root.disabledInk
                }
            }
        }
        Row {
            id: transport
            objectName: "nowPlayingTransport"
            width: parent.width
            // Bring controls toward the timeline, keeping the popup's reserved height.
            transform: Translate {
                y: -Style.spaceAttached
            }
            readonly property real slot: Style.nowPlayingTransportHeight
            readonly property real freeWidth: width - 4 * slot - playButton.width
            readonly property real sideSpacer: Math.max(0, (freeWidth - 6 * spacing) / 2)
            // Keep the primary transport together; shuffle and repeat stay at the edges.
            spacing: Math.min(6, Math.max(0, freeWidth / 6))
            TransportButton {
                width: parent.slot
                kind: "shuffle"
                name: "Shuffle"
                visible: true
                enabled: root.canControl && root.player.shuffleSupported
                checked: root.player !== null && root.player.shuffleSupported && root.player.shuffle
                onClicked: if (enabled)
                    root.player.shuffle = !root.player.shuffle
            }
            Item {
                visible: transport.sideSpacer > 0
                width: transport.sideSpacer
                height: 1
            }
            TransportButton {
                width: parent.slot
                kind: "previous"
                objectName: "nowPlayingPrevious"
                name: "Previous"
                enabled: root.canControl && root.player.canGoPrevious
                onClicked: if (enabled)
                    root.player.previous()
            }
            TransportButton {
                id: playButton
                objectName: "nowPlayingPlayPause"
                width: 64
                kind: root.player && root.player.isPlaying ? "pause" : "play"
                name: root.player && root.player.isPlaying ? "Pause" : "Play"
                primary: true
                enabled: root.canControl && root.player.canTogglePlaying
                onClicked: if (enabled)
                    root.player.togglePlaying()
            }
            TransportButton {
                width: parent.slot
                kind: "next"
                objectName: "nowPlayingNext"
                name: "Next"
                enabled: root.canControl && root.player.canGoNext
                onClicked: if (enabled)
                    root.player.next()
            }
            Item {
                visible: transport.sideSpacer > 0
                width: transport.sideSpacer
                height: 1
            }
            TransportButton {
                id: repeatButton
                width: parent.slot
                readonly property bool supported: root.player !== null && root.player.loopSupported
                readonly property int mode: supported ? root.player.loopState : MprisLoopState.None
                kind: mode === MprisLoopState.Track ? "repeat-one" : "repeat"
                name: !supported ? "Repeat unavailable" : mode === MprisLoopState.Track ? "Repeat track" : mode === MprisLoopState.Playlist ? "Repeat playlist" : "Repeat off"
                enabled: root.canControl && supported
                checked: mode !== MprisLoopState.None
                // None → Playlist → Track → None, as most players cycle.
                onClicked: if (enabled)
                    root.player.loopState = mode === MprisLoopState.None ? MprisLoopState.Playlist : mode === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
                PopupTooltip {
                    target: repeatButton
                    host: root.popupHost
                    text: repeatButton.name
                    suppressed: switcherDropdown.visible
                    animationsEnabled: root.animationsEnabled
                }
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
        readonly property color ink: root.adwaita ? (!enabled ? root.adwaita.ink(0.32) : primary ? "#fff" : checked ? root.adwaita.accent : root.foreground)
            : !enabled ? Qt.rgba(PopupStyle.foreground.r, PopupStyle.foreground.g, PopupStyle.foreground.b, 0.28) : primary ? PopupStyle.activeForeground : checked ? PopupStyle.accentInk : PopupStyle.foreground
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
                radius: root.adwaita?.controlRadius ?? (Style.popupButtonRadius * root.cornerScale)
                // Borderless secondary controls paint only on hover, press and focus.
                color: root.adwaita ? (!button.enabled ? "transparent"
                    : button.primary ? (button.down ? Qt.darker(root.adwaita.accent, 1.12) : button.hovered ? Qt.lighter(root.adwaita.accent, 1.08) : root.adwaita.accent)
                    : button.down ? root.adwaita.pressed : button.hovered || button.checked ? root.adwaita.hover : "transparent")
                    : button.primary ? (button.down ? Qt.darker(PopupStyle.activeBackground, 1.12) : button.hovered ? PopupStyle.emphasize(PopupStyle.activeBackground, 1.08) : PopupStyle.activeBackground) : !button.enabled ? "transparent" : button.down ? PopupStyle.buttonPressed : button.visualFocus ? PopupStyle.buttonFocus : button.hovered ? PopupStyle.buttonHover : "transparent"
                PopupFocusRing {
                    active: button.visualFocus
                    ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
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
