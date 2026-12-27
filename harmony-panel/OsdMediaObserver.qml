pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models

// Playback observation selects the player, not when to acknowledge a command.
Item {
    id: root
    visible: false
    required property var controller
    property var players: []
    property var history: []
    property int revision: 0
    property int discovered: 0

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

    function dispatch(player, action) {
        switch (action) {
        case "play-pause": {
            const kind = player.isPlaying ? "media-pause" : "media";
            player.togglePlaying();
            return kind;
        }
        case "play":
            player.play();
            return "media";
        case "pause":
            player.pause();
            return "media-pause";
        case "stop":
            player.stop();
            return "media-stop";
        case "next":
            player.next();
            return "media-next";
        case "previous":
            player.previous();
            return "media-previous";
        }
    }

    function admit(action, monitor) {
        if (!["play-pause", "play", "pause", "stop", "next", "previous"].includes(action))
            return "invalid";
        observe();
        const player = selected();
        const screen = controller.screenFor(monitor);
        if (!screen || !capable(player, action)) {
            console.warn("harmony-osd: operation=media reason=unavailable action=" + action);
            return "rejected";
        }
        let kind;
        try {
            kind = dispatch(player, action);
        } catch (error) {
            console.warn("harmony-osd: operation=media reason=dispatch_failed action=" + action + " player=" + player.dbusName + " error=" + error);
            return "rejected";
        }
        if (controller.pending)
            controller.cancelAudio(controller.pending.serial);
        // Acknowledge dispatch, not whether the player acted on it.
        if (!controller.present(kind, -1, "", screen.name))
            console.warn("harmony-osd: operation=media reason=presentation_rejected action=" + action + " player=" + player.dbusName + " screen=" + screen.name);
        return "accepted";
    }

    onPlayersChanged: observe()
    Component.onCompleted: observe()
    Instantiator {
        model: root.players
        delegate: Connections {
            required property var modelData
            target: modelData
            function onIsPlayingChanged() {
                root.observe();
            }
        }
    }
}
