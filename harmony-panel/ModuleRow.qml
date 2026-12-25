pragma ComponentBehavior: Bound

import QtQuick
import "components/PanelStyle.js" as Style

Item {
    id: root
    required property var modules
    required property Item drawer
    required property var preference
    required property bool animationsEnabled
    property var disabledModules: []
    property real minimumX: -Infinity
    signal moduleHidden(Item control)
    property bool blocked: false
    signal dragStarted
    readonly property bool dragging: moving !== ""
    readonly property bool canReorder: !blocked && minimumX <= 0 && preference.enabled && preference.ready && !preference.saving
    readonly property var order: preference.order
    readonly property var shown: order.filter(key => modules[key].visible)
    readonly property Item hoveredModule: modules[shown.find(key => presented(key) && modules[key].hintHovered)] ?? null
    property string moving: ""
    property var preview: order
    Keys.onEscapePressed: cancelPress()
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    function presented(key) {
        for (let i = 0; i < entries.count; ++i) {
            const slot = entries.itemAt(i);
            if (slot?.key === key)
                return slot.fits && slot.control.visible;
        }
        return false;
    }

    function insertionTargets(held) {
        // Every destination is where the held artwork would land after placing
        // its own slot after this prefix of peers, regardless of their widths.
        let x = modules[held].iconCenterX + (held === "tray" ? drawer.width : 0);
        const targets = [x];
        for (const key of shown) {
            if (key === held)
                continue;
            x += modules[key].width + (key === "tray" ? drawer.width : 0);
            targets.push(x);
        }
        return targets;
    }

    // Move existing slots, not the controls: popup anchors, tab order and the
    // inline tray's live delegates travel with their owning module.
    function arrange(keys) {
        for (let i = 0; i < keys.length; ++i) {
            let from = i;
            while (slots.get(from).key !== keys[i])
                ++from;
            if (from !== i)
                slots.move(from, i, 1);
        }
    }

    function cancel() {
        pointer.pressedKey = "";
        pointer.armed = false;
        observed.stop();
        moving = "";
        preview = order;
        if (slots.count)
            arrange(order);
    }

    function cancelPress() {
        if (pointer.armed || observed.running)
            cancel();
    }

    // The Wayland press and compositor event arrive on different sockets.
    // Neither an event by itself nor a stale press may start a drag.
    Timer {
        id: observed
        interval: 150
        property real x
    }
    function observeControlPress(x) {
        if (!canReorder || x < -1 || x > width + 1)
            return;
        observed.x = x;
        observed.restart();
        if (pointer.active && pointer.pressedKey && Math.abs(pointer.origin - x) <= 2) {
            pointer.armed = true;
            pointer.move();
        }
    }

    onOrderChanged: cancel()
    onShownChanged: if (pointer.pressedKey) cancel()
    onCanReorderChanged: if (!canReorder && pointer.pressedKey) cancel()
    onVisibleChanged: if (!visible) cancel()
    Component.onCompleted: {
        for (const key of order)
            slots.append({key: key});
    }
    ListModel { id: slots }
    Row {
        id: row
        // Cancel the module's click once a real drag starts. The passive
        // handler lives outside this subtree and keeps tracking the press.
        enabled: !root.dragging
        Repeater {
            id: entries
            model: slots
            delegate: Item {
                id: slot
                required property string key
                readonly property Item control: root.modules[key]
                readonly property bool held: root.moving === key
                // Hide the parent so each control keeps its own availability binding.
                readonly property string settingKey: key === "microphone" || key === "volume" ? "audio" : key
                readonly property bool hiddenBySetting: root.disabledModules.includes(settingKey)
                // Keep the slot in layout so overflow never shifts the fitting peers.
                readonly property bool fits: x >= root.minimumX
                visible: !hiddenBySetting
                enabled: !hiddenBySetting
                onHiddenBySettingChanged: if (hiddenBySetting) root.moduleHidden(control)
                onFitsChanged: if (!fits) root.moduleHidden(control)
                width: control.visible ? group.implicitWidth : 0
                height: group.implicitHeight
                z: held ? 1 : 0
                Behavior on x {
                    enabled: root.dragging && !slot.held && root.animationsEnabled
                    NumberAnimation { duration: Style.stateMotionDuration; easing.type: Easing.OutCubic }
                }
                Row {
                    id: group
                    x: slot.held ? Math.max(root.minimumX - slot.x, pointer.point.position.x - pointer.grip - slot.x) : 0
                    opacity: !slot.fits ? 0 : slot.held ? 0.8 : 1
                    enabled: slot.fits
                    Component.onCompleted: {
                        if (slot.key === "tray")
                            root.drawer.parent = group;
                        slot.control.parent = group;
                    }
                }
            }
        }
    }
    // Observe before the module MouseAreas accept the press without consuming
    // clicks or requiring the bar to have keyboard focus at press time.
    Item {
        id: tracking
        anchors.fill: parent
        z: 2
    }
    PointHandler {
        id: pointer
        parent: tracking
        acceptedButtons: Qt.LeftButton
        enabled: root.canReorder
        property bool armed: false
        property string pressedKey: ""
        property real origin: 0
        property real grip: 0
        property real artworkOffset: 0
        property int previewIndex: -1
        property var targets: []
        readonly property var platformHints: Qt.styleHints
        onActiveChanged: {
            if (!active)
                return;
            origin = point.pressPosition.x;
            armed = point.modifiers === Qt.ControlModifier || (observed.running && Math.abs(observed.x - origin) <= 2);
            observed.stop();
            for (let i = 0; i < entries.count; ++i) {
                const slot = entries.itemAt(i);
                const key = slots.get(i).key;
                const control = root.modules[key];
                if (!control.visible)
                    continue;
                const left = slot.x + slot.width - control.width;
                if (origin >= left && origin < slot.x + slot.width) {
                    pressedKey = key;
                    grip = origin - slot.x;
                    artworkOffset = control.x + control.iconCenterX;
                    break;
                }
            }
        }
        onPointChanged: if (active) move()
        function move() {
            if (!armed || !pressedKey)
                return;
            if (!root.dragging) {
                if (Math.abs(point.position.x - origin) < platformHints.startDragDistance)
                    return;
                targets = root.insertionTargets(pressedKey);
                previewIndex = root.shown.indexOf(pressedKey);
                root.moving = pressedKey;
                root.dragStarted();
            }
            // Use final insertion positions. Tiny reversals at a boundary
            // shouldn't keep swapping the two previews.
            const x = point.position.x - grip + artworkOffset;
            let nearest = previewIndex;
            for (let i = 0; i < targets.length; ++i) {
                if (Math.abs(targets[i] - x) < Math.abs(targets[nearest] - x))
                    nearest = i;
            }
            // A 4px distance advantage puts the pointer 2px past the midpoint.
            if (nearest === previewIndex || Math.abs(targets[nearest] - x) + 4 >= Math.abs(targets[previewIndex] - x))
                return;
            previewIndex = nearest;
            const keys = root.shown.filter(key => key !== pressedKey);
            keys.splice(nearest, 0, pressedKey);
            // Hidden modules keep their original slots even across displays.
            root.preview = root.order.map(key => root.modules[key].visible ? keys.shift() : key);
            root.arrange(root.preview);
        }
        onGrabChanged: (transition, eventPoint) => {
            if (transition === PointerDevice.CancelGrabPassive) {
                root.cancel();
                return;
            }
            if (transition !== PointerDevice.UngrabPassive)
                return;
            const next = root.preview;
            const commit = root.dragging;
            pressedKey = "";
            armed = false;
            observed.stop();
            root.moving = "";
            if (commit && !root.preference.commit(next)) {
                console.warn("harmony-panel: module order change rejected");
                root.cancel();
            }
        }
    }
}
