pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Hyprland
import "FocusHandoffPolicy.js" as Policy

Scope {
    id: root
    property bool focusFollowsPointer: false
    property bool opened: false
    property bool ready: opened
    property var windows: []
    property var targetWindow: null
    property var requestedWindow: null
    property var state: Policy.begin(false)
    property var pressedWindows: []
    property var outsideSurfaces: []
    property var outsideInnerLayers: []
    property string outsideRole: "panel"
    property bool outsideAdmitBars: true
    property int openingRevision: 0
    // Never intercept a bootstrap press before the compositor observer can
    // classify it. Layout/menu revisions temporarily release that grab too.
    readonly property bool outsideReady: !focusFollowsPointer || !outsideSurfaces.length || outsideObserver.armed
    readonly property bool bootstrap: focusFollowsPointer && opened && state.bootstrap
    readonly property bool active: grab.active
    readonly property alias nativeGrab: grab
    signal dismissed

    function beginOpening(keyboard, target = null) {
        openingRevision++;
        state = Policy.begin(keyboard);
        pressedWindows = [];
        requestedWindow = target;
    }

    function requestFocus(target, explicitRequest = true) {
        if (explicitRequest)
            beginOpening(true, target);
        else if (target)
            requestedWindow = target;
        const window = requestedWindow || targetWindow;
        if (!opened || !ready || !outsideReady || !window || focusFollowsPointer && !state.bootstrap)
            return;
        // Both commits are synchronous: choose keyboard focus, then admit all
        // pointer targets without changing it. Never defer half a transaction.
        grab.windows = [window];
        // A first-frame callback can precede the active binding's update.
        // Evaluate it synchronously while only the requested target is admitted,
        // and retain the binding so movement/close still releases ownership.
        grab.active = Qt.binding(() => root.opened && root.ready && root.outsideReady && (!root.focusFollowsPointer || root.state.bootstrap));
        grab.windows = Qt.binding(() => root.windows);
    }

    function sample(point) {
        state = Policy.sample(state, point, pressedWindows.length > 0);
    }

    function press(window, active) {
        pressedWindows = active ? pressedWindows.filter(candidate => candidate !== window).concat([window]) : pressedWindows.filter(candidate => candidate !== window);
        if (!pressedWindows.length)
            state = Policy.release(state);
    }

    onOpenedChanged: if (!opened) {
        state = Policy.begin(false);
        pressedWindows = [];
    }
    onReadyChanged: if (ready)
        requestFocus(targetWindow, false)
    onFocusFollowsPointerChanged: {
        // Enabling live must release an existing legacy grab, not acquire one.
        state = Policy.begin(false);
        pressedWindows = [];
        if (!focusFollowsPointer)
            requestFocus(requestedWindow || targetWindow, false);
    }
    HyprlandFocusGrab {
        id: grab
        windows: root.windows
        active: root.opened && root.ready && root.outsideReady && (!root.focusFollowsPointer || root.state.bootstrap)
        onCleared: {
            if (root.focusFollowsPointer) {
                root.state = Policy.begin(false);
                root.pressedWindows = [];
            } else {
                root.dismissed();
            }
        }
    }
    OutsidePressBroker {
        id: outsideObserver
        objectName: "outsidePressBroker"
        enabled: root.focusFollowsPointer && root.opened && root.ready && root.outsideSurfaces.length > 0
        opening: root.openingRevision
        surfaces: root.outsideSurfaces
        innerLayers: root.outsideInnerLayers
        role: root.outsideRole
        admitBars: root.outsideAdmitBars
        onAcknowledged: root.requestFocus(root.requestedWindow || root.targetWindow, false)
        onObservedPress: {
            // Release before dismissing a menu. A delayed native clear for this
            // same press must not subsequently dismiss its parent as well.
            root.state = Policy.begin(false);
            root.pressedWindows = [];
        }
        onDismissed: root.dismissed()
    }
    Instantiator {
        model: root.bootstrap ? root.windows : []
        delegate: Item {
            id: observer
            required property var modelData
            parent: modelData ? modelData.contentItem : null
            // PointerHandler.parent is QObject ownership, unlike Item.parent.
            // Reclaim the reparented guard before its delegate is destroyed.
            Component.onDestruction: {
                root.press(observer.modelData, false);
                pressGuard.parent = observer;
            }
            // No native input region changes. The grab forwards outside motion
            // to a window; legacy hover, unlike PointerHandler, accepts it.
            MouseArea {
                parent: observer.parent
                x: -16777216
                y: -16777216
                width: 33554432
                height: 33554432
                z: -1000000
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
                onPositionChanged: mouse => root.sample(mapToGlobal(mouse.x, mouse.y))
            }
            PointHandler {
                id: pressGuard
                parent: observer.parent
                acceptedButtons: Qt.AllButtons
                onActiveChanged: root.press(observer.modelData, active)
            }
        }
    }
}
