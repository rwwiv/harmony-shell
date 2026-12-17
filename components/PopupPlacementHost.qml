import QtQuick

// Screen-sized coordinates for item popups, independent of native window size.
Item {
    id: root
    required property real availableHeight
    property var reservations: []
    readonly property real maximumBottom: {
        let bottom = 0;
        for (const reservation of reservations)
            bottom = Math.max(bottom, reservation.bounds.y + reservation.bounds.height);
        return bottom;
    }
    width: parent ? parent.width : 0
    height: availableHeight

    function registerPopup(reservation) {
        if (!reservations.includes(reservation))
            reservations = reservations.concat([reservation]);
    }
    function unregisterPopup(reservation) {
        reservations = reservations.filter(item => item !== reservation);
    }
}
