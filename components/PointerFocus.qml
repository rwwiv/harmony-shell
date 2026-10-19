pragma ComponentBehavior: Bound
import QtQuick

// Service-free focus transfer; never activates a command or acquires a seat.
Item {
    id: root
    property Item scope: parent
    property Item focusRoot: scope
    property var resolveTarget: point => defaultTarget(point)
    property var lastPosition: null
    property bool suspended: false
    readonly property bool windowActive: scope && scope.Window.window ? scope.Window.window.active : false
    signal moved(point position)
    signal focused(Item target)

    function reset() {
        lastPosition = null;
    }

    function defaultTarget(point) {
        if (!focusRoot || !focusRoot.visible || !focusRoot.enabled)
            return null;
        let item = focusRoot;
        let local = focusRoot.mapFromGlobal(point.x, point.y);
        if (!item.contains(local))
            return null;
        for (let depth = 0; depth < 128; ++depth) {
            const child = item.childAt(local.x, local.y);
            if (!child)
                break;
            if (!child.visible || !child.enabled)
                return null;
            local = child.mapFromItem(item, local.x, local.y);
            if (child.clip && !child.contains(local))
                return null;
            item = child;
        }
        while (item) {
            if (item.visible && item.enabled && (item.activeFocusOnTab || ("focusPolicy" in item && item.focusPolicy !== Qt.NoFocus)))
                return item;
            if (item === focusRoot)
                break;
            item = item.parent;
        }
        return null;
    }

    function sample(point) {
        const previous = lastPosition;
        lastPosition = {
            x: point.x,
            y: point.y
        };
        if (!enabled || !windowActive || suspended || press.active || !previous || previous.x === point.x && previous.y === point.y)
            return;
        moved(point);
        const target = resolveTarget(point);
        if (target && target.visible && target.enabled && !target.activeFocus) {
            target.forceActiveFocus(Qt.MouseFocusReason);
            focused(target);
        }
    }

    onEnabledChanged: reset()
    onScopeChanged: reset()
    Component.onDestruction: {
        // Reparenting a PointerHandler also changes its QObject owner.
        hover.parent = root;
        press.parent = root;
    }
    HoverHandler {
        id: hover
        parent: root.scope
        enabled: root.enabled
        blocking: false
        onHoveredChanged: if (!hovered)
            root.reset()
        onPointChanged: if (hovered && root.scope)
            root.sample(root.scope.mapToGlobal(hover.point.position.x, hover.point.position.y))
    }
    PointHandler {
        id: press
        parent: root.scope
        enabled: root.enabled
        acceptedButtons: Qt.AllButtons
    }
}
