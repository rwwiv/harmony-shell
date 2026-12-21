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
    // Picker views include their margins in the scrollable extent.
    property bool includeMargins: false
    property real wheelStep: 48
    property string traceContext: ""
    property var tracedCoast: null
    readonly property int wheelAnimationDuration: 220
    property real wheelPosition: 0
    property real wheelTarget: 0
    property real wheelDirection: 0
    readonly property bool momentumActive: momentum.running
    readonly property real minimumY: flickable.originY - (includeMargins ? flickable.topMargin : 0)
    readonly property real maximumY: Math.max(minimumY, flickable.originY + flickable.contentHeight + (includeMargins ? flickable.bottomMargin : 0) - flickable.height)
    readonly property int sampleWindow: 100
    // Release physics are shared; consumers only tune gesture travel.
    readonly property real releaseDeadZone: 500
    readonly property real releaseFullSpeed: 1500
    readonly property real friction: 0.872
    readonly property real fastReleaseFriction: 0.905
    readonly property real releaseRampStart: 2500
    readonly property real releaseRampEnd: 12000
    property real coastFriction: friction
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
        if (traceContext && wheelAnimation.running)
            trace("wheel-interrupted", {position: flickable.contentY, target: wheelTarget});
        wheelAnimation.stop();
        wheelDirection = 0;
    }

    signal scrollInput

    function trace(kind, fields) {
        console.warn("harmony-scroll " + JSON.stringify(Object.assign({
            boundary: "controller", view: traceContext, event: kind, timeMs: Date.now()
        }, fields)));
    }

    function traceInput(event, route, before, appliedDelta) {
        if (!traceContext)
            return;
        trace("input", {route: route, phase: event.phase, deviceType: event.device.type,
            pixelY: event.pixelDelta.y, angleY: event.angleDelta.y, gain: speed,
            requestedDelta: appliedDelta, before: before, after: flickable.contentY,
            minimum: minimumY, maximum: maximumY});
    }

    function finishTracedCoast(reason) {
        if (!tracedCoast)
            return;
        if (traceContext)
            trace("coast-end", {reason: reason, durationMs: Date.now() - tracedCoast.time,
                travel: flickable.contentY - tracedCoast.position, exitVelocity: velocity});
        tracedCoast = null;
    }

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
        if (traceContext)
            trace("wheel-glide", {from: current, target: wheelTarget, delta: delta, durationMs: wheelAnimationDuration});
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
        onFinished: if (root.traceContext)
            root.trace("wheel-end", {position: root.flickable.contentY, target: root.wheelTarget})
    }

    function stopMomentum() {
        finishTracedCoast("interrupted");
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
            velocity = distance * 1000 / elapsed;
        }
    }

    function release() {
        if (!pixelSession)
            return;
        // Unphased devices release through WheelHandler's inactivity timeout.
        const allowedAge = phased ? sampleWindow : sampleWindow + activeTimeout * 1000;
        const fresh = samples.length > 1 && Date.now() - samples[samples.length - 1].time <= allowedAge;
        const sampledVelocity = velocity;
        const launchVelocity = velocityForRelease(sampledVelocity);
        const launch = !platformMomentum && fresh && Math.abs(launchVelocity) > stopVelocity;
        if (launch) {
            velocity = launchVelocity;
            coastFriction = frictionForRelease(velocity);
        }
        if (traceContext) {
            trace("release", {reason: platformMomentum ? "platform-momentum" : !fresh ? "stale-or-insufficient"
                : launch ? "coast" : "dead-zone",
                phased: phased, sampleCount: samples.length,
                sampleAgeMs: samples.length ? Date.now() - samples[samples.length - 1].time : null,
                rawVelocity: sampledVelocity, sampledVelocity: sampledVelocity, velocity: launch ? velocity : 0,
                speedCap: null, friction: launch ? coastFriction : friction});
            if (launch)
                tracedCoast = {time: Date.now(), position: flickable.contentY};
        }
        samples = [];
        pixelSession = false;
        platformMomentum = false;
        phased = false;
        momentum.running = launch;
        if (!launch)
            velocity = 0;
    }

    function velocityForRelease(sampledVelocity) {
        if (releaseFullSpeed <= releaseDeadZone)
            return sampledVelocity;
        const speed = Math.abs(sampledVelocity);
        const t = Math.max(0, Math.min(1, (speed - releaseDeadZone) / (releaseFullSpeed - releaseDeadZone)));
        // Ease through the threshold at both ends instead of jumping from
        // no coast to the full sampled velocity.
        return sampledVelocity * t * t * (3 - 2 * t);
    }

    function frictionForRelease(releaseVelocity) {
        if (fastReleaseFriction === friction || releaseRampStart <= 0 || releaseRampEnd <= releaseRampStart)
            return friction;
        // Choose decay once at release. Log speed gives equal weight to
        // proportional increases without further changing the initial velocity.
        const speed = Math.max(releaseRampStart, Math.min(releaseRampEnd, Math.abs(releaseVelocity)));
        const fraction = Math.log(speed / releaseRampStart) / Math.log(releaseRampEnd / releaseRampStart);
        return friction + (fastReleaseFriction - friction) * fraction;
    }

    onWheel: event => {
        scrollInput();
        const before = traceContext ? flickable.contentY : 0;
        if (isWheelStep(event)) {
            if (wheelStep > 0)
                stepWheel(event.angleDelta.y / 120 * wheelStep);
            else
                stopMomentum();
            event.accepted = wheelStep > 0;
            traceInput(event, wheelStep > 0 ? "wheel-glide" : "native-wheel", before, wheelStep > 0 ? event.angleDelta.y / 120 * wheelStep : 0);
            return;
        }
        if (verticalOnly && !consumeWheel) {
            event.accepted = false;
            traceInput(event, "pass-through", before, 0);
            return;
        }
        stopWheel();
        if (event.device.type === PointerDevice.Mouse) {
            event.accepted = false;
            traceInput(event, "native-wheel", before, 0);
            return;
        }
        if (event.phase === Qt.ScrollBegin)
            stop();
        if (event.phase === Qt.ScrollEnd) {
            traceInput(event, "touchpad-end", before, 0);
            release();
            event.accepted = true;
            return;
        }
        if (event.phase === Qt.ScrollMomentum) {
            finishTracedCoast("platform-momentum");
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
            traceInput(event, "no-pixel-delta", before, 0);
            return;
        }

        finishTracedCoast("new-input");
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
        traceInput(event, event.phase === Qt.ScrollMomentum ? "platform-momentum" : "touchpad-pixels", before, delta);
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
                root.finishTracedCoast("list-limit");
                root.stop();
                return;
            }
            root.velocity *= Math.pow(root.coastFriction, dt / 0.016);
            if (Math.abs(root.velocity) < root.stopVelocity) {
                root.finishTracedCoast("decayed");
                root.stop();
            }
        }
    }
}
