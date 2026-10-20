pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Templates as T
import QtQml.Models
import "PanelStyle.js" as Style

// Pure visual frame, exercised offscreen without a layer-shell window.
PopupSurface {
    id: root
    property int contentPadding: variant === "osd" ? 0 : Style.outerInset
    property Component contentComponent
    // Native hosts supply a boolean. Independent menus retain their own setting.
    property var animationsEnabled: null
    // Native entrance already animates the whole frame. Only replay task paint
    // once that host is fully presented; never multiply two entrance fades.
    property bool contentMotionEnabled: true
    property Item popupHost: parent
    property bool focusFollowsPointer: false
    PointerFocus {
        scope: root.popupHost || root
        focusRoot: root
        enabled: root.focusFollowsPointer && root.visible && root.enabled
        // Menus live under Controls.Overlay, not necessarily in this frame's
        // childAt tree. Their own focus/navigation owns the entire disclosure.
        suspended: root.dropdownSurface !== null || root.textMenuSurface !== null || (root.menu && "overflowSurface" in root.menu && root.menu.overflowSurface !== null)
    }
    readonly property Item dropdownSurface: menu && "dropdownSurface" in menu ? menu.dropdownSurface : null
    readonly property Item textMenuSurface: textMenu.surface
    // Explicit item-popup ownership for native outside-press adapters. Do not
    // synthesize Escape: menu handlers can also navigate or cancel a task.
    readonly property var outsideInnerLayers: textMenuSurface ? [
        {
            item: textMenuSurface,
            dismiss: () => root.closeTextContextMenu()
        }
    ] : menu && "overflowSurface" in menu && menu.overflowSurface ? [
        {
            item: menu.overflowSurface,
            dismiss: () => menu.closeDropdown()
        }
    ] : dropdownSurface ? [
        {
            item: dropdownSurface,
            dismiss: () => menu.closeDropdown()
        }
    ] : []
    readonly property Item loadedContent: content.item as Item
    readonly property var menu: content.item
    readonly property real feedbackGutter: menu && "frameFeedbackGutter" in menu ? Math.min(Style.popupQuietFeedbackOutset, Math.max(0, contentPadding - Style.popupFeedbackClearance)) : 0
    variant: menu && "frameVariant" in menu ? menu.frameVariant : "popup"
    radius: variant === "osd" ? 0 : menu && "popupRadius" in menu ? menu.popupRadius : Style.popupOuterRadius * PopupStyle.cornerScale
    signal contentLoaded
    implicitWidth: variant === "osd" && loadedContent ? loadedContent.implicitWidth : Style.popupWidth
    implicitHeight: (loadedContent ? loadedContent.implicitHeight : 0) + contentPadding * 2

    // Follow actual focus transfers, as Network does, without acquiring focus.
    readonly property Item focusedItem: Window.window ? Window.window.activeFocusItem : null
    property var focusPath: []

    function updateFocusPath() {
        const path = [];
        let item = focusedItem;
        while (item && item !== viewport) {
            path.push(item);
            item = item.parent;
        }
        focusPath = item === viewport ? path : [];
        if (focusPath.length) {
            for (const ancestor of focusPath) {
                if (ancestor instanceof Flickable)
                    stopScroll(ancestor);
            }
            touchpad.stop();
            Qt.callLater(revealFocus);
        }
    }

    function stopScroll(view) {
        view.cancelFlick();
        // Flickable reparents declared handlers into contentItem. Reuse their
        // stop helper for both wheel travel and momentum, including ScrollView.
        const resources = [...view.resources, ...view.contentItem.resources];
        for (const resource of resources) {
            if (resource instanceof TouchpadScrollController)
                resource.stop();
        }
    }

    function queueFocusReveal() {
        // Mouse focus gets one reveal on transfer, never a layout-follow loop.
        const control = focusedItem as T.Control;
        if (focusedItem && (!control || control.focusReason !== Qt.MouseFocusReason))
            Qt.callLater(revealFocus);
    }

    function revealFocus() {
        if (!visible || !enabled || !focusedItem || !focusedItem.visible || !focusPath.length)
            return;
        let item = focusedItem;
        let bounds = Qt.rect(0, 0, item.width, item.height);
        while (item && item !== viewport) {
            const parentItem = item.parent;
            if (!parentItem)
                return;
            bounds = item.mapToItem(parentItem, bounds);
            const view = parentItem as Flickable;
            if (view) {
                const top = bounds.y;
                const bottom = top + bounds.height;
                let delta = 0;
                const inset = view === viewport ? viewportFade.revealInset : 0;
                if (top < inset || bounds.height > view.height - 2 * inset)
                    delta = top - inset;
                else if (bottom > view.height - inset)
                    delta = bottom - (view.height - inset);
                const minimum = view.originY - view.topMargin;
                const maximum = Math.max(minimum, view.originY + view.contentHeight - view.height + view.bottomMargin);
                const position = Math.max(minimum, Math.min(maximum, view.contentY + delta));
                const moved = position - view.contentY;
                if (moved !== 0) {
                    stopScroll(view);
                    view.contentY = position;
                    bounds.y -= moved;
                }
            }
            // Only the visible part of an inner viewport needs revealing in its
            // outer scroll host. Never scroll twice by the inner content offset.
            if (parentItem.clip) {
                const bottom = Math.min(parentItem.height, bounds.y + bounds.height);
                bounds.y = Math.max(0, bounds.y);
                bounds.height = Math.max(0, bottom - bounds.y);
            }
            item = parentItem;
        }
    }

    onFocusedItemChanged: updateFocusPath()

    Instantiator {
        model: root.focusPath
        delegate: Connections {
            required property var modelData
            target: modelData
            ignoreUnknownSignals: true
            function onYChanged() {
                // contentItem.y is scrolling, not a layout change. Following it
                // would fight mouse wheels and touchpad gestures.
                const owner = modelData.parent as Flickable;
                if (!owner || owner.contentItem !== modelData)
                    root.queueFocusReveal();
            }
            function onHeightChanged() {
                root.queueFocusReveal();
            }
            function onWidthChanged() {
                root.queueFocusReveal();
            }
            function onScaleChanged() {
                root.queueFocusReveal();
            }
            function onRotationChanged() {
                root.queueFocusReveal();
            }
            function onParentChanged() {
                root.updateFocusPath();
            }
        }
    }

    function resetScroll() {
        touchpad.stop();
        closeTextContextMenu();
        viewport.contentY = viewport.originY - viewport.topMargin;
    }

    function clampScroll() {
        const start = viewport.originY - viewport.topMargin;
        const end = Math.max(start, viewport.originY + viewport.contentHeight - viewport.height + viewport.bottomMargin);
        const position = Math.max(start, Math.min(end, viewport.contentY));
        if (viewport.contentY !== position) {
            touchpad.stop();
            viewport.contentY = position;
        }
        queueFocusReveal();
    }

    function openTextContextMenu(label, position) {
        if (menu && typeof menu.closeDropdown === "function")
            menu.closeDropdown();
        textMenu.openFor(label, position, popupHost);
    }

    function closeTextContextMenu() {
        textMenu.close();
    }

    onContentComponentChanged: closeTextContextMenu()

    Connections {
        target: root.menu
        ignoreUnknownSignals: true
        function onViewChanged() {
            root.resetScroll();
        }
    }

    ContentEntrance {
        id: taskEntrance
        objectName: "taskEntrance"
        animationsEnabled: root.animationsEnabled !== false
        active: root.visible && root.enabled && root.contentMotionEnabled
        direction: root.menu && "contentTransitionDirection" in root.menu ? root.menu.contentTransitionDirection : "replace"
        revision: root.menu && "contentTransitionKey" in root.menu ? root.menu.contentTransitionKey : null
    }

    TextContextMenu {
        id: textMenu
        animationsEnabled: root.animationsEnabled !== false
        objectName: "textContextMenu"
    }

    Flickable {
        id: viewport
        objectName: "popupViewport"
        anchors.fill: parent
        anchors.margins: root.contentPadding
        // Clip vertical scrolling, but allow feedback and scrollbar paint into
        // both margins, retaining a two-pixel surface-edge clearance.
        anchors.leftMargin: Math.min(root.contentPadding, Style.popupFeedbackClearance)
        anchors.rightMargin: Math.min(root.contentPadding, Style.popupFeedbackClearance)
        contentWidth: width
        contentHeight: root.loadedContent ? root.loadedContent.implicitHeight : 0
        // Let positioners and Flickable's own geometry update settle first.
        onContentHeightChanged: Qt.callLater(root.clampScroll)
        onHeightChanged: Qt.callLater(root.clampScroll)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        PopupEdgeFade {
            id: viewportFade
            objectName: "viewportFade"
            view: viewport
        }
        // Unlike ListView, a plain Flickable has no angle-wheel handling.
        // Pixel gestures remain owned by the shared touchpad controller.
        WheelHandler {
            target: null
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                if (event.pixelDelta.y !== 0 || event.phase !== Qt.NoScrollPhase || event.angleDelta.y === 0) {
                    event.accepted = false;
                    return;
                }
                touchpad.stop();
                touchpad.move(event.angleDelta.y / 120 * 48);
                event.accepted = true;
            }
        }
        TouchpadScrollController {
            id: touchpad
            objectName: "popupTouchpadScrollController"
            flickable: viewport
            speed: 3.5
            enabled: root.visible && viewport.contentHeight > viewport.height
        }
        onContentYChanged: {
            root.closeTextContextMenu();
            if (root.menu && typeof root.menu.closeDropdown === "function")
                root.menu.closeDropdown();
        }
        // Keep the clipped viewport and its action labels unobstructed.
        ScrollBar.vertical: PopupScrollIndicator {
            id: scrollBar
            objectName: "popupScrollBar"
            view: viewport
            anchors.top: viewport.top
            x: root.width - root.contentPadding
            anchors.bottom: viewport.bottom
        }
        Loader {
            id: content
            opacity: taskEntrance.amount
            transform: Translate {
                x: taskEntrance.offsetX
            }
            x: root.contentPadding - viewport.x - root.feedbackGutter
            width: Math.max(0, root.width - 2 * root.contentPadding + 2 * root.feedbackGutter)
            sourceComponent: root.contentComponent
            onLoaded: {
                taskEntrance.settle();
                if (root.menu && "popupHost" in root.menu)
                    root.menu.popupHost = Qt.binding(() => root.popupHost);
                if (root.menu && "frameFeedbackGutter" in root.menu)
                    root.menu.frameFeedbackGutter = Qt.binding(() => root.feedbackGutter);
                root.contentLoaded();
            }
        }
    }
    Binding {
        target: root.menu
        property: "animationsEnabled"
        when: root.animationsEnabled !== null && !!root.menu && "animationsEnabled" in root.menu
        value: root.animationsEnabled !== false
        restoreMode: Binding.RestoreBindingOrValue
    }
}
