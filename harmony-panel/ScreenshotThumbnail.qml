pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import "components"
import "components/PanelStyle.js" as Style
import "ScreenshotSwipe.js" as Swipe

Rectangle {
    id: root
    property url source
    property real sizeScale: 1
    property bool interactive: true
    property bool animationsEnabled: true
    property real swipeOffset: 0
    property real catchOffset: 0
    property real releaseVelocity: 0
    property bool wheelSwiping: false
    property real wheelLastTime: 0
    property double lastMotionTime: 0
    readonly property int imageStatus: photo.status
    readonly property bool hovered: hover.hovered
    readonly property bool pressing: pressPoint.active || drag.active || wheelSwiping
    // Keep the image entirely beyond the outer corner's curved band.
    readonly property real padding: 8 * sizeScale
    readonly property real maximumWidth: 200 * sizeScale
    readonly property real maximumHeight: 140 * sizeScale
    readonly property real aspect: photo.implicitWidth > 0 && photo.implicitHeight > 0 ? photo.implicitWidth / photo.implicitHeight : 16 / 9
    signal activated
    signal dismissed
    signal swipeCommitted

    implicitWidth: Math.max(64 * sizeScale, Math.min(maximumWidth, maximumHeight * aspect)) + 2 * padding
    implicitHeight: Math.max(48 * sizeScale, Math.min(maximumHeight, maximumWidth / aspect)) + 2 * padding
    width: implicitWidth
    height: implicitHeight
    radius: PopupStyle.roundedCorners ? 8 * sizeScale : 0
    color: PopupStyle.osdSolid
    border.width: Style.osdBorderWidth
    border.color: PopupStyle.osdEdge
    Accessible.role: Accessible.Button
    Accessible.name: "Annotate screenshot"
    Accessible.description: "Open in Satty. Right-click or swipe right to dismiss."
    Accessible.onPressAction: if (root.interactive)
        root.activated()

    function beginSwipe() {
        settle.stop();
        catchOffset = swipeOffset;
        releaseVelocity = 0;
        wheelLastTime = 0;
        lastMotionTime = Date.now();
    }
    function swipeWheel(event, now = Date.now()) {
        if (Math.abs(event.pixelDelta.x) <= Math.abs(event.pixelDelta.y) && (event.phase !== Qt.ScrollEnd || !wheelSwiping)) {
            event.accepted = false;
            return;
        }
        if (event.phase === Qt.ScrollBegin || (!wheelSwiping && event.phase !== Qt.ScrollEnd))
            beginSwipe();
        if (event.phase !== Qt.ScrollEnd) {
            wheelSwiping = true;
            releaseVelocity = wheelLastTime > 0 ? event.pixelDelta.x * 1000 / Math.max(1, now - wheelLastTime) : 0;
            wheelLastTime = now;
        }
        swipeOffset = Math.max(0, swipeOffset + event.pixelDelta.x);
        if (event.phase === Qt.ScrollEnd) {
            const swiping = wheelSwiping;
            wheelSwiping = false;
            wheelLastTime = 0;
            if (swiping)
                releaseSwipe(releaseVelocity);
        }
    }
    function releaseSwipe(velocity) {
        if (Swipe.shouldDismiss(swipeOffset, velocity, width)) {
            swipeCommitted();
            dismissed();
            return true;
        }
        settle.stop();
        if (animationsEnabled) {
            settle.from = swipeOffset;
            settle.to = 0;
            settle.start();
        } else {
            swipeOffset = 0;
        }
        return false;
    }
    function stopSwipe() {
        settle.stop();
        wheelSwiping = false;
        wheelLastTime = 0;
    }
    function resetSwipe() {
        stopSwipe();
        swipeOffset = 0;
        catchOffset = 0;
        releaseVelocity = 0;
    }
    onInteractiveChanged: if (!interactive)
        stopSwipe()
    onAnimationsEnabledChanged: if (!animationsEnabled)
        resetSwipe()
    NumberAnimation {
        id: settle
        objectName: "screenshotPreviewSettle"
        target: root
        property: "swipeOffset"
        duration: Style.settleMotionDuration
        easing.type: Easing.OutCubic
    }

    FloatShadow {
        z: -1
        anchors.fill: parent
        radius: root.radius
    }
    Image {
        id: photo
        anchors.fill: parent
        anchors.margins: root.padding
        source: root.source
        // Keep decoding independent of window visibility/DPR and frame sizing.
        sourceSize: Qt.size(1024, 1024)
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectFit
        layer.enabled: root.radius > 0
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: ShaderEffectSource {
                sourceItem: Rectangle {
                    width: photo.width
                    height: photo.height
                    radius: Math.max(0, root.radius - root.padding)
                }
                hideSource: true
            }
        }
    }
    HoverHandler {
        id: hover
        enabled: root.interactive
        cursorShape: Qt.PointingHandCursor
    }
    PointHandler {
        id: pressPoint
        enabled: root.interactive
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onActiveChanged: if (active)
            root.beginSwipe()
    }
    MouseArea {
        anchors.fill: parent
        z: 100
        enabled: root.interactive
        acceptedButtons: Qt.RightButton
        onClicked: root.dismissed()
    }
    MouseArea {
        anchors.fill: parent
        z: -0.5
        enabled: root.interactive
        acceptedButtons: Qt.LeftButton
        onClicked: root.activated()
    }
    DragHandler {
        id: drag
        enabled: root.interactive
        target: null
        acceptedButtons: Qt.LeftButton
        yAxis.enabled: false
        grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
        onActiveChanged: {
            if (active) {
                root.beginSwipe();
                root.swipeOffset = Math.max(0, root.catchOffset + activeTranslation.x);
            } else if (root.interactive) {
                root.releaseSwipe(Swipe.recentVelocity(root.releaseVelocity, root.lastMotionTime, Date.now()));
            }
        }
        onActiveTranslationChanged: if (active) {
            root.swipeOffset = Math.max(0, root.catchOffset + activeTranslation.x);
            root.releaseVelocity = centroid.velocity.x;
            root.lastMotionTime = Date.now();
        }
    }
    WheelHandler {
        id: cardWheel
        property bool consumeWheel: false
        enabled: root.interactive
        target: null
        acceptedDevices: PointerDevice.TouchPad
        orientation: Qt.Horizontal
        blocking: consumeWheel
        onWheel: event => root.swipeWheel(event)
        onActiveChanged: if (!active && root.interactive && root.wheelSwiping) {
            root.wheelSwiping = false;
            root.wheelLastTime = 0;
            root.releaseSwipe(root.releaseVelocity);
        }
    }
    WheelHandler {
        // Match NotificationCard's Qt 6.11+ horizontal-gesture classifier.
        enabled: root.interactive
        target: null
        acceptedDevices: PointerDevice.TouchPad
        orientation: Qt.Horizontal
        blocking: false
        onWheel: event => cardWheel.consumeWheel = Math.abs(event.pixelDelta.x) > Math.abs(event.pixelDelta.y) || (event.phase === Qt.ScrollEnd && root.wheelSwiping)
    }
}
