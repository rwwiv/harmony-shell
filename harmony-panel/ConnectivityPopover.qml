import "PopupPlacement.js" as Placement
import QtQuick
import QtQuick.Controls.Basic as Controls
import Quickshell
import Quickshell.Wayland
import "components"
import "components/PanelStyle.js" as Style

// Separate native surface fitted independently of the parent panel.
// qmllint disable uncreatable-type unresolved-type unqualified
PanelWindow {
    id: root

    required property var parentPopup
    property Component contentComponent
    property Item origin: null
    property real anchorY: Style.popupShadowPadding
    // Resource/input ownership ends at close; only pixels outlive logical openness.
    property bool opened: false
    property bool mappingEnabled: true
    property bool animationsEnabled: true
    property bool focusFollowsPointer: false
    readonly property bool fullHeightHost: parentPopup.fullHeightHost
    readonly property real maximumHeight: parentPopup.maximumHeight
    readonly property real placementHeight: fullHeightHost ? height : maximumHeight
    readonly property real viewportTop: fullHeightHost ? 0 : Math.max(0, Math.min(popupFrame.y, popupPlacementHost.minimumTop) - Style.popupShadowPadding)
    readonly property real viewportBottom: fullHeightHost ? placementHeight : Math.min(maximumHeight, Math.max(popupFrame.y + popupFrame.height, popupPlacementHost.maximumBottom) + Style.popupShadowPadding)
    property bool retained: false
    property real presentationOpacity: 0
    readonly property real presentationOffset: animationsEnabled ? (parentPopup.placement === "top" ? -Style.popupMotionOffset : Style.popupMotionOffset) * (1 - presentationOpacity) : 0
    property bool openingFramePending: false
    property bool mappedFrameSubmitted: false
    property int generation: 0
    readonly property var menu: popupFrame.menu
    readonly property alias frame: popupFrame
    readonly property string outsideSide: Placement.childSide(screen ? screen.width : 1000, parentPopup.margins.right, parentPopup.width, margins.left)
    readonly property var outsideSurface: ({
            window: root,
            namespace: "harmony-panel-popover",
            side: root.outsideSide,
            items: [popupFrame, popupFrame.dropdownSurface, popupFrame.textMenuSurface, root.menu?.overflowSurface || null]
        })
    readonly property var outsideInnerLayers: popupFrame.outsideInnerLayers.map(layer => ({
                surface: root.outsideSurface,
                item: layer.item,
                dismiss: layer.dismiss
            }))

    signal dismissed
    signal openingFocusRequested(bool keyboard)
    signal keyboardFocusRequested(bool explicitRequest)

    function requestKeyboardFocus(explicitRequest = true) {
        if (opened && mappingEnabled && mappedFrameSubmitted)
            keyboardFocusRequested(explicitRequest);
    }

    function frameSubmitted() {
        if (!visible || !opened)
            return;
        if (!mappedFrameSubmitted) {
            mappedFrameSubmitted = true;
            requestKeyboardFocus(false);
        }
        if (openingFramePending)
            animateOpacity(1, Style.popupMotionDuration);
    }

    function open(component, trigger) {
        openingFocusRequested(trigger?.visualFocus === true || parentPopup.menu?.keyboardInput === true);
        fade.stop();
        const freshMapping = !retained;
        if (opened && animationsEnabled && mappingEnabled)
            presentationOpacity = 0;
        if (opened && menu && typeof menu.closed === "function")
            menu.closed();
        contentComponent = component;
        origin = trigger;
        anchorY = trigger ? trigger.mapToItem(parentPopup.placementHost, 0, 0).y : Style.popupShadowPadding;
        retained = true;
        opened = true;
        requestKeyboardFocus(false);
        if (freshMapping && animationsEnabled && mappingEnabled)
            openingFramePending = true;
        else
            animateOpacity(1, Style.popupMotionDuration);
        const currentGeneration = ++generation;
        Qt.callLater(() => {
            if (opened && generation === currentGeneration) {
                popupFrame.resetScroll();
                if (menu && typeof menu.reset === "function")
                    menu.reset();
            }
        });
    }

    function close(restoreFocus) {
        if (!opened)
            return;

        opened = false;
        generation++;
        if (menu && typeof menu.closed === "function")
            menu.closed();
        popupFrame.closeTextContextMenu();
        if (menu && typeof menu.closeDropdown === "function")
            menu.closeDropdown();
        animateOpacity(0, Style.popupMotionDuration);
        if (restoreFocus && origin) {
            parentPopup.requestKeyboardFocus();
            origin.forceActiveFocus(Qt.TabFocusReason);
        }

        dismissed();
    }

    function animateOpacity(value, duration) {
        openingFramePending = false;
        fade.stop();
        if (!animationsEnabled || !mappingEnabled) {
            presentationOpacity = value;
            retained = opened;
            return;
        }
        fade.to = value;
        fade.duration = duration;
        fade.start();
    }

    function cancelMapping() {
        close(false);
        fade.stop();
        openingFramePending = false;
        retained = false;
        presentationOpacity = 0;
    }

    onVisibleChanged: {
        if (!visible)
            mappedFrameSubmitted = false;
        if (!visible && opened && mappingEnabled)
            cancelMapping();
    }
    onMappingEnabledChanged: {
        if (!mappingEnabled)
            cancelMapping();
    }
    onAnimationsEnabledChanged: {
        if (!animationsEnabled) {
            fade.stop();
            openingFramePending = false;
            presentationOpacity = opened ? 1 : 0;
            retained = opened;
        }
    }

    Binding {
        // Item popups are reparented into Controls' overlay, outside the frame.
        target: popupFrame.Controls.Overlay.overlay
        property: "opacity"
        value: root.presentationOpacity
    }
    ShaderEffectSource {
        // Translate paint only; hideSource retains stationary source input.
        objectName: "framePresentation"
        sourceItem: visible ? popupFrame : null
        hideSource: visible
        visible: root.retained && root.presentationOpacity < 1
        opacity: root.presentationOpacity
        x: popupFrame.x - Style.popupShadowPadding
        y: popupFrame.y + popupPlacementHost.y - Style.popupShadowPadding
        width: popupFrame.width + 2 * Style.popupShadowPadding
        height: popupFrame.height + 2 * Style.popupShadowPadding
        sourceRect: Qt.rect(-Style.popupShadowPadding, -Style.popupShadowPadding, width, height)
        smooth: true
        transform: Translate {
            y: root.presentationOffset
        }
    }
    ShaderEffectSource {
        objectName: "overlayPresentation"
        readonly property Item overlay: popupFrame.Controls.Overlay.overlay
        sourceItem: visible ? overlay : null
        hideSource: visible
        visible: root.retained && root.presentationOpacity < 1
        opacity: root.presentationOpacity
        width: overlay ? overlay.width : 0
        height: overlay ? overlay.height : 0
        z: overlay ? overlay.z + 1 : 1
        smooth: true
        transform: Translate {
            y: root.presentationOffset
        }
    }
    Connections {
        target: popupFrame.Window.window
        function onFrameSwapped() {
            // Start only after the newly mapped transparent frame was submitted.
            root.frameSubmitted();
        }
    }
    Binding {
        target: root.contentItem
        property: "enabled"
        value: root.opened
    }
    NumberAnimation {
        id: fade
        target: root
        property: "presentationOpacity"
        easing.type: Easing.OutCubic
        onFinished: {
            if (!root.opened)
                root.retained = false;
        }
    }

    screen: parentPopup.screen
    implicitWidth: Math.min(Style.popupWidth + 2 * Style.popupShadowPadding, screen ? screen.width : 376)
    implicitHeight: fullHeightHost ? maximumHeight : Math.ceil(viewportBottom - viewportTop)
    visible: retained && mappingEnabled
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.namespace: "harmony-panel-popover"
    WlrLayershell.layer: WlrLayer.Overlay
    // Match the root's non-interactive mapping, including animation opt-out.
    WlrLayershell.keyboardFocus: opened && mappedFrameSubmitted ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    margins.top: parentPopup.margins.top + viewportTop
    margins.bottom: parentPopup.margins.bottom
    margins.left: Placement.childLeft(screen ? screen.width : 1000, (screen ? screen.width : 1000) - parentPopup.margins.right - parentPopup.width, parentPopup.width, width, Style.spacing - 2 * Style.popupShadowPadding)

    anchors {
        top: true
        bottom: root.fullHeightHost
        left: true
    }

    PopupPlacementHost {
        id: popupPlacementHost
        availableHeight: root.placementHeight
        y: -root.viewportTop
    }

    PanelPopupFrame {
        id: popupFrame
        parent: popupPlacementHost
        focusFollowsPointer: root.focusFollowsPointer && root.opened
        animationsEnabled: root.animationsEnabled
        contentMotionEnabled: root.opened && root.presentationOpacity === 1

        opacity: root.presentationOpacity
        x: Style.popupShadowPadding
        y: Math.max(Style.popupShadowPadding, Math.min(root.anchorY, root.placementHeight - height - Style.popupShadowPadding))
        width: Math.max(0, parent.width - 2 * Style.popupShadowPadding)
        height: Math.min(Math.max(0, root.placementHeight - 2 * Style.popupShadowPadding), implicitHeight)
        contentComponent: root.contentComponent
        popupHost: popupPlacementHost
        Keys.onEscapePressed: {
            if (!root.menu || typeof root.menu.handleEscape !== "function" || !root.menu.handleEscape())
                root.close(true);
        }
    }

    mask: Region {
        item: frame

        Region {
            item: frame.dropdownSurface
        }

        Region {
            item: frame.textMenuSurface
        }

        Region {
            width: root.opened ? root.width : 0
            height: root.opened ? root.height : 0
            intersection: Intersection.Intersect
        }
    }
}
