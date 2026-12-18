pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models

// MPRIS methods request changes; only observed state owns feedback.
Item {
    id: root
    visible: false
    required property var controller
    required property var playbackStates
    property var players: []
    property var history: []
    property int revision: 0
    property int discovered: 0
    property var pending: null
    property int confirmationTimeout: 650

    function observe() {
        const next = [];
        for (const player of players) {
            const old = history.find(entry => entry.player === player);
            const playing = player.isPlaying;
            next.push({
                player: player,
                playing: playing,
                order: old ? old.order : ++discovered,
                recent: playing && (!old || !old.playing) ? ++revision : old ? old.recent : 0
            });
        }
        history = next;
        confirm();
    }

    function selected() {
        let best = null;
        for (const entry of history) {
            if (!best || (entry.playing && !best.playing) || (entry.playing === best.playing && (entry.recent > best.recent || (entry.recent === best.recent && entry.order < best.order))))
                best = entry;
        }
        return best ? best.player : null;
    }

    function capable(player, action) {
        if (!player || !player.canControl)
            return false;
        switch (action) {
        case "play-pause":
            return player.canTogglePlaying;
        case "play":
            return player.canPlay;
        case "pause":
            return player.canPause;
        case "next":
            return player.canGoNext;
        case "previous":
            return player.canGoPrevious;
        case "stop":
            return true;
        }
        return false;
    }

    function trackId(player) {
        const id = player.metadata?.["mpris:trackid"];
        return typeof id === "string" && id.startsWith("/") && id !== "/org/mpris/MediaPlayer2/TrackList/NoTrack" ? id : "";
    }

    function changedTrack(request) {
        // Compare the same identity source on the same player. A transient
        // metadata gap or a corrected title isn't evidence of a skip.
        if (request.trackId) {
            const current = trackId(request.player);
            return current !== "" && current !== request.trackId;
        }
        return Number.isInteger(request.uniqueId) && Number.isInteger(request.player.uniqueId)
            && request.player.uniqueId !== request.uniqueId;
    }

    function admit(action, monitor) {
        if (!["play-pause", "play", "pause", "stop", "next", "previous"].includes(action))
            return "invalid";
        observe();
        if (pending)
            return "busy";
        const player = selected();
        const screen = controller.screenFor(monitor);
        if (!screen || !capable(player, action)) {
            console.warn("harmony-osd: operation=media reason=unavailable action=" + action);
            return "rejected";
        }
        const expected = action === "play" || (action === "play-pause" && !player.isPlaying) ? playbackStates.playing : action === "stop" ? playbackStates.stopped : playbackStates.paused;
        // Share the presentation generation so later audio/display requests win.
        if (controller.pending)
            controller.cancelAudio(controller.pending.serial);
        controller.sequence++;
        pending = {
            player: player,
            name: player.dbusName,
            action: action,
            screen: screen,
            serial: controller.sequence,
            trackId: trackId(player),
            uniqueId: player.uniqueId,
            expected: expected
        };
        deadline.restart();
        try {
            switch (action) {
            case "play-pause":
                player.togglePlaying();
                break;
            case "play":
                player.play();
                break;
            case "pause":
                player.pause();
                break;
            case "stop":
                player.stop();
                break;
            case "next":
                player.next();
                break;
            case "previous":
                player.previous();
                break;
            }
        } catch (error) {
            fail("dispatch_failed");
        }
        // Also handle an already satisfied explicit play/pause/stop request.
        Qt.callLater(confirm);
        return "accepted";
    }

    function fail(reason) {
        if (!pending)
            return;
        console.warn("harmony-osd: operation=media reason=" + reason + " action=" + pending.action + " player=" + pending.name + " ticket=" + pending.serial);
        pending = null;
        deadline.stop();
    }

    function confirm() {
        const request = pending;
        if (!request)
            return;
        if (!players.includes(request.player)) {
            fail("player_disappeared");
            return;
        }
        if (!controller.screens.includes(request.screen) || controller.sequence !== request.serial) {
            fail("superseded");
            return;
        }
        const skip = request.action === "next" || request.action === "previous";
        if (skip ? !changedTrack(request) : request.player.playbackState !== request.expected)
            return;
        const kind = skip ? "media-" + request.action : request.expected === playbackStates.playing ? "media" : request.expected === playbackStates.paused ? "media-pause" : "media-stop";
        pending = null;
        deadline.stop();
        // Media remains icon-only. The screen is pinned at admission.
        if (!controller.present(kind, -1, "", request.screen.name))
            console.warn("harmony-osd: operation=media reason=presentation_rejected ticket=" + request.serial);
    }

    onPlayersChanged: observe()
    Connections {
        target: root.controller
        function onScreensChanged() {
            if (root.pending && !root.controller.screens.includes(root.pending.screen))
                root.fail("screen_disappeared");
        }
    }
    Component.onCompleted: observe()
    Instantiator {
        model: root.players
        delegate: Connections {
            required property var modelData
            target: modelData
            function onPlaybackStateChanged() {
                root.observe();
            }
            function onIsPlayingChanged() {
                root.observe();
            }
            function onUniqueIdChanged() {
                root.confirm();
            }
            function onMetadataChanged() {
                root.confirm();
            }
        }
    }
    Timer {
        id: deadline
        interval: root.confirmationTimeout
        onTriggered: root.fail("confirmation_timeout")
    }
}
