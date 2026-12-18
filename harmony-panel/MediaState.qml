pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// The MPRIS player Harmony shows: the last one to start playing, unless the
// user picked another in the switcher (until some player starts playing).
Scope {
    id: root
    readonly property var players: Mpris.players.values
    property var lastActive: null
    property var pinned: null
    readonly property var player: {
        const list = players;
        if (pinned && list.includes(pinned))
            return pinned;
        if (lastActive && list.includes(lastActive))
            return lastActive;
        return list.find(p => p.isPlaying) ?? list[0] ?? null;
    }
    readonly property bool anyPlaying: players.some(p => p.isPlaying)

    function select(player) {
        if (players.includes(player))
            pinned = player;
    }
    function started(player) {
        if (player.isPlaying) {
            lastActive = player;
            pinned = null;
        }
    }
    function label(player) {
        return player ? player.identity || player.desktopEntry || player.dbusName : "";
    }

    Instantiator {
        model: Mpris.players
        delegate: Connections {
            required property var modelData
            target: modelData
            function onIsPlayingChanged() {
                root.started(modelData);
            }
            Component.onCompleted: root.started(modelData)
        }
    }
}
