import QtQuick

// Opt-in diagnostics only. WheelEvent exposes device/phase/deltas, not the
// native QWheelEvent source. Never log query text, keys, or result identities.
WheelHandler {
    id: root
    required property string boundary
    property Flickable flickable: null
    property int sequence: 0

    enabled: false
    target: null
    acceptedDevices: PointerDevice.AllDevices
    blocking: false

    function snapshot() {
        return flickable ? {
            contentY: flickable.contentY,
            originY: flickable.originY,
            contentHeight: flickable.contentHeight,
            viewportHeight: flickable.height,
            atYBeginning: flickable.atYBeginning,
            atYEnd: flickable.atYEnd,
            moving: flickable.moving,
            flicking: flickable.flicking,
            interactive: flickable.interactive,
            visible: flickable.visible,
            enabled: flickable.enabled
        } : {};
    }

    function trace(event) {
        const serial = ++sequence;
        console.warn("harmony-scroll " + JSON.stringify({
            boundary: boundary,
            sequence: serial,
            timeMs: Date.now(),
            phase: event.phase,
            deviceType: event.device.type,
            pointerType: event.device.pointerType,
            angleX: event.angleDelta.x,
            angleY: event.angleDelta.y,
            pixelX: event.pixelDelta.x,
            pixelY: event.pixelDelta.y,
            inverted: event.inverted,
            x: event.x,
            y: event.y,
            before: snapshot()
        }));
        // blocking:false controls pointer-point acceptance. The QML wrapper's
        // accepted property is separate; don't claim it reports native delivery.
        event.accepted = false;
        afterDispatch.restart();
    }

    onWheel: event => trace(event)
    onEnabledChanged: if (!enabled)
        afterDispatch.stop()

    property Timer afterDispatch: Timer {
        interval: 120
        onTriggered: console.warn("harmony-scroll " + JSON.stringify({
            boundary: root.boundary,
            sequence: root.sequence,
            after: root.snapshot()
        }))
    }

    // Otherwise a horizontal-only wheel would look like missing input.
    property WheelHandler horizontal: WheelHandler {
        parent: root.parent
        enabled: root.enabled
        target: null
        acceptedDevices: PointerDevice.AllDevices
        orientation: Qt.Horizontal
        blocking: false
        onWheel: event => {
            if (event.angleDelta.y === 0 && event.pixelDelta.y === 0)
                root.trace(event);
            event.accepted = false;
        }
    }
}
