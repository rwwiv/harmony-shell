import QtQuick
import "PanelStyle.js" as Style

QtObject {
    id: root

    property bool pending: false
    property bool inFlight: pending
    property bool animationsEnabled: true
    readonly property bool marked: pending && inFlight && elapsed
    property bool elapsed: false

    onPendingChanged: if (!pending)
        elapsed = false
    onInFlightChanged: if (!inFlight)
        elapsed = false

    property Timer delay: Timer {
        interval: Style.pendingDelay
        running: root.pending && root.inFlight && !root.elapsed
        onTriggered: root.elapsed = true
    }
}
