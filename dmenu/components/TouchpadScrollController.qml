import QtQuick
import QtQuick.Controls.Basic as Controls

// Release momentum adapted from DankListView.qml, dank-qml-common
// 660b04470bb7937b970c862024bcadd7000e6a89. See ../dmenu/LICENSE.dank-scroll.
// Unlike upstream, finger movement has no extra acceleration. Platform momentum
// must never produce a second synthetic tail.
WheelHandler {
    id: root
    required property Flickable flickable
    property real speed: 3.5
    // Opt-in for surfaces whose children own horizontal gestures.
    property bool verticalOnly: false
    // Consumers tune travel, never gesture classification or motion physics.
    property real wheelStep: 48
    readonly property int wheelAnimationDuration: 220
    property real wheelPosition: 0
    property real wheelTarget: 0
    property real wheelDirection: 0
    readonly property bool momentumActive: momentum.running
    readonly property real minimumY: flickable.originY - flickable.topMargin
    readonly property real maximumY: Math.max(minimumY, flickable.originY + flickable.contentHeight + flickable.bottomMargin - flickable.height)
    readonly property int sampleWindow: 100
    readonly property real maximumVelocity: 2500
    readonly property real minimumVelocity: 50
    readonly property real friction: 0.96
    readonly property real stopVelocity: 5
    property var samples: []
    property real velocity: 0
    property bool platformMomentum: false
    property bool pixelSession: false
    property bool phased: false

    target: null
    // Phased mouse wheel sequences always remain native.
    acceptedDevices: PointerDevice.TouchPad | PointerDevice.Mouse
    // WheelHandler ignores WheelEvent.accepted in Qt 6.11. Decide whether to
    // block from this event's deltas/phases, not just its device classification.
    blocking: consumeWheel
    property bool consumeWheel: false

    property WheelHandler classifier: WheelHandler {
        // Later-registered handlers run first on the same item.
        parent: root.flickable
        target: null
        enabled: root.enabled
        acceptedDevices: root.acceptedDevices
        blocking: false
        onWheel: event => root.consumeWheel = root.claimsWheel(event)
    }

    function claimsWheel(event) {
        if (isWheelStep(event))
            return wheelStep > 0;
        if (event.device.type !== PointerDevice.TouchPad)
            return false;
        if (!verticalOnly)
            return event.pixelDelta.y !== 0 || event.phase !== Qt.NoScrollPhase;
        if (Math.abs(event.pixelDelta.x) > Math.abs(event.pixelDelta.y))
            return false;
        return event.pixelDelta.y !== 0 || event.phase === Qt.ScrollBegin || (pixelSession && event.phase !== Qt.NoScrollPhase);
    }

    function isWheelStep(event) {
        if (event.phase !== Qt.NoScrollPhase || event.pixelDelta.x !== 0 || event.angleDelta.y === 0)
            return false;
        if (event.pixelDelta.y === 0)
            return true;
        // Wayland can label a wheel as TouchPad/Finger and supply both units:
        // one captured notch is angle=120, pixel=15. Do not synthesize a flick.
        return event.angleDelta.x === 0 && event.angleDelta.y % 120 === 0 && event.pixelDelta.y === event.angleDelta.y / 8;
    }

    function stop() {
        stopWheel();
        stopMomentum();
        if (flickable)
            flickable.cancelFlick();
    }

    function stopWheel() {
        wheelAnimation.stop();
        wheelDirection = 0;
    }

    signal scrollInput

    function stepWheel(delta) {
        const current = flickable.contentY;
        // Same-direction notches accumulate even before the first frame. A
        // reversal discards pending travel and starts smoothly where we are.
        const base = wheelAnimation.running && wheelDirection * delta > 0 ? wheelTarget : current;
        stop();
        wheelTarget = Math.max(minimumY, Math.min(maximumY, base - delta));
        wheelDirection = delta;
        wheelPosition = current;
        wheelAnimation.from = current;
        wheelAnimation.to = wheelTarget;
        wheelAnimation.start();
    }

    // Only explicit wheel travel writes through this property. Keyboard,
    // model positioning and touchpad pixels never acquire an animation.
    onWheelPositionChanged: {
        if (wheelAnimation.running)
            flickable.contentY = Math.max(minimumY, Math.min(maximumY, wheelPosition));
    }
    onMinimumYChanged: stopWheel()
    // ListView refines content-height estimates as sectioned rows enter view.
    // A still-reachable destination must survive those ordinary layout updates.
    onMaximumYChanged: if (wheelTarget > maximumY)
        stopWheel()
    onWheelStepChanged: stopWheel()

    property Connections viewportChanges: Connections {
        target: root.flickable
        function onDraggingChanged() {
            if (root.flickable.dragging)
                root.stop();
        }
        function onWidthChanged() {
            root.stopWheel();
        }
        function onHeightChanged() {
            root.stopWheel();
        }
        function onVisibleChanged() {
            if (!root.flickable.visible)
                root.stopWheel();
        }
    }

    property Connections scrollbarChanges: Connections {
        target: root.flickable.Controls.ScrollBar.vertical
        function onPressedChanged() {
            if (root.flickable.Controls.ScrollBar.vertical.pressed)
                root.stop();
        }
    }

    property NumberAnimation wheelAnimation: NumberAnimation {
        target: root
        property: "wheelPosition"
        duration: root.wheelAnimationDuration
        easing.type: Easing.OutCubic
    }

    function stopMomentum() {
        momentum.running = false;
        velocity = 0;
        samples = [];
        pixelSession = false;
        platformMomentum = false;
        phased = false;
    }

    // Mouse input interrupts a touchpad tail without consuming native wheel
    // phases or cancelling the native gesture that has just begun.
    property WheelHandler mouseWheel: WheelHandler {
        parent: root.flickable
        target: null
        enabled: root.enabled
        acceptedDevices: PointerDevice.Mouse
        blocking: false
        onWheel: event => {
            root.stopMomentum();
            if (!root.isWheelStep(event))
                root.stopWheel();
        }
    }

    function move(delta) {
        const position = flickable.contentY - delta;
        flickable.contentY = Math.max(minimumY, Math.min(maximumY, position));
        return position > minimumY && position < maximumY;
    }

    function sample(delta, now) {
        // Samples represent intervals ending at their timestamp. Do not count
        // the oldest delta without also knowing when its interval began.
        if (samples.length && samples[samples.length - 1].delta * delta < 0)
            samples = [];
        samples = samples.filter(entry => now - entry.time < sampleWindow);
        samples.push({
            delta: delta,
            time: now
        });
        velocity = 0;
        if (samples.length < 2)
            return;
        const elapsed = now - samples[0].time;
        if (elapsed > 0) {
            const distance = samples.slice(1).reduce((sum, entry) => sum + entry.delta, 0);
            velocity = Math.max(-maximumVelocity, Math.min(maximumVelocity, distance * 1000 / elapsed));
        }
    }

    function release() {
        if (!pixelSession)
            return;
        // Unphased devices release through WheelHandler's inactivity timeout.
        const allowedAge = phased ? sampleWindow : sampleWindow + activeTimeout * 1000;
        const fresh = samples.length > 1 && Date.now() - samples[samples.length - 1].time <= allowedAge;
        const launch = !platformMomentum && fresh && Math.abs(velocity) >= minimumVelocity;
        samples = [];
        pixelSession = false;
        platformMomentum = false;
        phased = false;
        momentum.running = launch;
        if (!launch)
            velocity = 0;
    }

    onWheel: event => {
        scrollInput();
        if (isWheelStep(event)) {
            if (wheelStep > 0)
                stepWheel(event.angleDelta.y / 120 * wheelStep);
            else
                stopMomentum();
            event.accepted = wheelStep > 0;
            return;
        }
        if (verticalOnly && !consumeWheel) {
            event.accepted = false;
            return;
        }
        stopWheel();
        if (event.device.type === PointerDevice.Mouse) {
            event.accepted = false;
            return;
        }
        if (event.phase === Qt.ScrollBegin)
            stop();
        if (event.phase === Qt.ScrollEnd) {
            release();
            event.accepted = true;
            return;
        }
        if (event.phase === Qt.ScrollMomentum) {
            momentum.running = false;
            platformMomentum = true;
            samples = [];
            velocity = 0;
        }
        if (event.pixelDelta.y === 0) {
            if (event.phase === Qt.NoScrollPhase && event.angleDelta.y !== 0)
                stopMomentum();
            // Own the whole phased gesture, including its zero-delta begin.
            // Otherwise native Flickable sees a begin without its updates/end.
            event.accepted = event.phase !== Qt.NoScrollPhase;
            return;
        }

        momentum.running = false;
        flickable.cancelFlick();
        pixelSession = true;
        phased = event.phase !== Qt.NoScrollPhase;
        const delta = event.pixelDelta.y * speed;
        if (event.phase !== Qt.ScrollMomentum) {
            sample(delta, Date.now());
        }
        if (!move(delta)) {
            samples = [];
            velocity = 0;
        }
        event.accepted = true;
    }

    onActiveChanged: {
        if (!active)
            release();
    }
    onEnabledChanged: {
        if (!enabled)
            stop();
    }

    property FrameAnimation momentum: FrameAnimation {
        running: false
        onTriggered: {
            const dt = Math.min(frameTime, 0.05);
            if (!root.move(root.velocity * dt)) {
                root.stop();
                return;
            }
            root.velocity *= Math.pow(root.friction, dt / 0.016);
            if (Math.abs(root.velocity) < root.stopVelocity)
                root.stop();
        }
    }
}
