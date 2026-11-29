// qmllint enable uncreatable-type

import "PopupPlacement.js" as PopupPlacement
import QtQuick
import QtQuick.Controls.Basic as Controls
import Quickshell
import Quickshell.Wayland
import "components"
import "components/PanelStyle.js" as Style

// Quickshell substitutes the platform-specific panel at runtime.
// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable unresolved-type

    id: root

    readonly property alias openingProbe: diagnostic
    PopupOpeningProbe {
        id: diagnostic
    }

    property var panelWindow: null
    // Normal exclusion accounts for reservations, not a floating bar's height.
    property string placement: "bottom"
    // Match the trigger's left edge, center, or right edge before screen clamping.
    property string horizontalAlignment: "right"
    property Item triggerItem: null
    property real panelWidth: panelWindow ? panelWindow.width : 0
    property real panelHeight: panelWindow ? panelWindow.height : 0
    property real reservedHeight: panelWindow ? Math.max(0, panelWindow.exclusiveZone) : 0
    // Attached to the bar: the panel slides out of the bar's edge and joins it
    // seamlessly once settled (no top edge or upward shadow).
    property int panelGap: Style.popupBarGap
    property int contentPadding: menu && "frameContentPadding" in menu ? menu.frameContentPadding : Style.outerInset
    readonly property int shadowPadding: Style.popupShadowPadding
    readonly property real edgeOffset: PopupPlacement.unreservedOffset(panelHeight, reservedHeight) + panelGap + (panelWindow ? (placement === "top" ? panelWindow.margins.top : panelWindow.margins.bottom) : 0)
    // Placement and scrolling use screen space, not the fitted native height.
    readonly property real maximumHeight: screen ? Math.max(1, screen.height - reservedHeight - edgeOffset - 8 + shadowPadding * 2) : 640
    // Set true to restore the working full-height hosts, including children.
    property bool fullHeightHost: false
    readonly property real placementHeight: fullHeightHost ? height : maximumHeight
    readonly property alias placementHost: popupPlacementHost
    property Component contentComponent
    property var childPopup: null
    property bool animationsEnabled: true
    property bool mappingEnabled: true
    // Resource/input ownership ends at close; only pixels outlive logical openness.
    property bool opened: false
    property bool keyboardOpening: false
    property bool focusFollowsPointer: false
    property bool contentResetPending: false
    property bool retained: false
    // Do not resize the native window inward during popup focus restoration.
    property real retainedHeight: 0
    readonly property real fittedHeight: Math.ceil(Math.min(maximumHeight, Math.max(frame.height + shadowPadding * 2, placement === "top" ? popupPlacementHost.maximumBottom + shadowPadding : maximumHeight - popupPlacementHost.minimumTop + shadowPadding)))
    onFittedHeightChanged: if (retained)
        retainedHeight = Math.max(retainedHeight, fittedHeight)
    onRetainedChanged: retainedHeight = retained ? fittedHeight : 0
    property real presentationOpacity: 0
    // presentationOpacity is the presentation's progress (0 hidden, 1 shown). The
    // panel slides its full height out from behind the bar, clipped at the bar's
    // edge, and becomes opaque over the first part of the slide.
    readonly property real presentationOffset: animationsEnabled ? (placement === "top" ? -1 : 1) * (frame.height + shadowPadding) * (1 - presentationOpacity) : 0
    readonly property real visualOpacity: animationsEnabled ? Math.min(1, presentationOpacity * Style.popupSlideFadeRate) : presentationOpacity
    property bool openingFramePending: false
    property bool mappedFrameSubmitted: false
    readonly property Item loadedContent: frame.loadedContent
    // Different menu components provide an optional reset() hook.
    readonly property var menu: frame.menu
    readonly property var outsideSurface: ({
            window: root,
            namespace: "harmony-panel-popover",
            side: root.childPopup?.visible ? (root.childPopup.outsideSide === "left" ? "right" : "left") : "only",
            items: [frame, frame.dropdownSurface, frame.textMenuSurface, root.menu?.overflowSurface || null]
        })
    readonly property var outsideInnerLayers: frame.outsideInnerLayers.map(layer => ({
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
            animateOpacity(1, Style.popupSlideInDuration);
    }

    function updatePosition() {
        if (!panelWindow || !screen)
            return;

        const right = triggerItem ? triggerItem.mapToItem(panelWindow.contentItem, triggerItem.width, 0).x : panelWidth / 2;
        const left = triggerItem ? triggerItem.mapToItem(panelWindow.contentItem, 0, 0).x : right;
        const placement = root.placement === "top" ? PopupPlacement.belowTopBar(screen.width, panelWidth, panelWindow.margins.right, right, root.surfaceWidth, panelHeight, reservedHeight, panelGap, right - left, horizontalAlignment) : PopupPlacement.aboveBottomBar(screen.width, screen.height, panelWidth, panelHeight, panelWindow.margins.left, panelWindow.margins.right, panelWindow.margins.bottom, panelWindow.anchors.left, panelWindow.anchors.right, right, root.surfaceWidth, implicitHeight - shadowPadding * 2, panelGap, right - left, horizontalAlignment);
        // The exported qmltypes omit this value type; the hidden Wayland test
        // verifies these assignments against the actual panel implementation.
        // qmllint disable unresolved-type
        margins.right = placement.right - shadowPadding;
        margins.top = (root.placement === "top" ? root.edgeOffset : 8) - shadowPadding;
        margins.bottom = (root.placement === "top" ? 8 : root.edgeOffset) - shadowPadding;
    }

    function open() {
        openingProbe.mark("openStart");
        openingFocusRequested(keyboardOpening);
        contentResetPending = true;
        updatePosition();
        fade.stop();
        const freshMapping = !retained;
        // An already-open host is reused when switching modules. Its old
        // opacity is 1, so animating to 1 alone cannot reveal the new menu.
        if (opened && animationsEnabled && mappingEnabled)
            presentationOpacity = 0;
        retained = true;
        opened = true;
        requestKeyboardFocus(false);
        if (freshMapping && animationsEnabled && mappingEnabled)
            openingFramePending = true;
        else
            animateOpacity(1, Style.popupSlideInDuration);
        Qt.callLater(resetVisibleContent);
        openingProbe.mark("openEnd");
    }

    function animateOpacity(value, duration) {
        if (value === 1)
            openingProbe.mark("animationStart");
        openingFramePending = false;
        fade.stop();
        if (!animationsEnabled || !mappingEnabled) {
            presentationOpacity = value;
            retained = opened;
            openingProbe.finish("animationDisabled");
            return;
        }
        fade.to = value;
        fade.duration = duration;
        // Decelerate in, accelerate back under the bar.
        fade.easing.type = value > presentationOpacity ? Easing.OutCubic : Easing.InCubic;
        fade.start();
    }

    function cancelMapping() {
        // Screen transfer and bar disappearance cannot retain a fading surface.
        close();
        if (childPopup)
            childPopup.cancelMapping();
        fade.stop();
        openingFramePending = false;
        retained = false;
        presentationOpacity = 0;
    }

    function close() {
        openingProbe.finish("closedBeforeFinish");
        keyboardOpening = false;
        contentResetPending = false;
        const wasOpened = opened;
        opened = false;
        if (childPopup)
            childPopup.close(false);

        frame.closeTextContextMenu();
        if (menu && typeof menu.closeDropdown === "function")
            menu.closeDropdown();

        if (!wasOpened)
            return;
        if (menu && typeof menu.closed === "function")
            menu.closed();
        animateOpacity(0, Style.popupSlideOutDuration);
        dismissed();
    }

    function resetVisibleContent() {
        // Opening defers reset so the root's active power-profile binding settles.
        // A retired popup must not refresh a menu after ownership transfers.
        if (!opened || !contentResetPending)
            return;

        resetContent();
    }

    function resetContent() {
        openingProbe.mark("resetStart");
        contentResetPending = false;
        frame.resetScroll();
        if (menu && typeof menu.reset === "function")
            menu.reset(keyboardOpening);
        keyboardOpening = false;
        openingProbe.mark("resetEnd");
    }

    // A menu may declare its own frame width (popupWidth); others use the shared 360px.
    readonly property real surfaceWidth: menu && menu.popupWidth !== undefined ? menu.popupWidth : Style.popupWidth
    implicitWidth: surfaceWidth + shadowPadding * 2
    implicitHeight: fullHeightHost ? maximumHeight : Math.min(maximumHeight, Math.max(fittedHeight, retainedHeight))
    color: "transparent"
    visible: retained && mappingEnabled
    screen: panelWindow ? panelWindow.screen : null
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.namespace: "harmony-panel-popover"
    WlrLayershell.layer: WlrLayer.Overlay
    // Hyprland 0.56 maps interactive layers with pointer focus even outside
    // their input region. Enable keyboard input only after the mapping commit.
    WlrLayershell.keyboardFocus: opened && mappedFrameSubmitted ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    onImplicitHeightChanged: updatePosition()
    onSurfaceWidthChanged: updatePosition()
    onScreenChanged: updatePosition()
    onPanelWidthChanged: updatePosition()
    onPanelHeightChanged: updatePosition()
    onReservedHeightChanged: updatePosition()
    onTriggerItemChanged: updatePosition()
    onPlacementChanged: updatePosition()
    onHorizontalAlignmentChanged: updatePosition()
    onEdgeOffsetChanged: updatePosition()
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
        target: root.menu
        property: "maximumHeight"
        when: !!root.menu && "maximumHeight" in root.menu
        value: Math.max(0, root.placementHeight - 2 * (root.shadowPadding + root.contentPadding))
        restoreMode: Binding.RestoreBindingOrValue
    }
    Binding {
        // Item popups are reparented into Controls' overlay, outside the frame.
        target: frame.Controls.Overlay.overlay
        property: "opacity"
        value: root.visualOpacity
    }
    // Clips the sliding texture at the bar's edge; the window itself reaches a few
    // pixels behind the bar to hold the frame's shadow.
    Item {
        id: slideClip
        clip: true
        readonly property real edge: root.placement === "top" ? Math.max(0, frame.y - root.panelGap) : 0
        y: edge
        width: root.width
        height: root.placement === "top" ? root.height - edge : Math.min(root.height, frame.y + frame.height + root.panelGap)
    ShaderEffectSource {
        // hideSource preserves input and mapToItem coordinates. Only this
        // texture moves; Regions and dropdown anchors still use the real items.
        objectName: "framePresentation"
        sourceItem: visible ? frame : null
        hideSource: visible
        visible: root.retained && root.presentationOpacity < 1
        opacity: root.visualOpacity
        x: frame.x - root.shadowPadding
        y: frame.y + popupPlacementHost.y - root.shadowPadding - slideClip.y
        width: frame.width + 2 * root.shadowPadding
        height: frame.height + 2 * root.shadowPadding
        sourceRect: Qt.rect(-root.shadowPadding, -root.shadowPadding, width, height)
        smooth: true
        transform: Translate {
            y: root.presentationOffset
        }
    }
    ShaderEffectSource {
        objectName: "overlayPresentation"
        readonly property Item overlay: frame.Controls.Overlay.overlay
        sourceItem: visible ? overlay : null
        hideSource: visible
        visible: root.retained && root.presentationOpacity < 1
        opacity: root.visualOpacity
        y: -slideClip.y
        width: overlay ? overlay.width : 0
        height: overlay ? overlay.height : 0
        z: overlay ? overlay.z + 1 : 1
        smooth: true
        transform: Translate {
            y: root.presentationOffset
        }
    }
    }
    Connections {
        target: frame.Window.window
        function onFrameSwapped() {
            root.openingProbe.frame(frame.height, root.height, root.presentationOpacity);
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
            root.openingProbe.finish(root.opened ? "complete" : "closedBeforeFinish");
            if (!root.opened)
                root.retained = false;
        }
    }

    anchors {
        top: fullHeightHost || placement === "top"
        bottom: fullHeightHost || placement !== "top"
        right: true
    }

    PopupPlacementHost {
        id: popupPlacementHost
        availableHeight: root.placementHeight
        bottomAnchored: root.placement !== "top"
    }

    PanelPopupFrame {
        id: frame
        parent: popupPlacementHost
        focusFollowsPointer: root.focusFollowsPointer && root.opened
        animationsEnabled: root.animationsEnabled
        contentMotionEnabled: root.opened && root.presentationOpacity === 1
        attachedTop: root.placement === "top" && root.panelGap <= 0

        opacity: root.visualOpacity
        x: root.shadowPadding + (root.horizontalAlignment === "right" ? parent.width - root.shadowPadding * 2 - width : root.horizontalAlignment === "center" ? (parent.width - root.shadowPadding * 2 - width) / 2 : 0)
        width: frame.variant === "osd" ? Math.min(implicitWidth, parent.width - root.shadowPadding * 2) : parent.width - root.shadowPadding * 2
        height: Math.min(Math.max(0, root.placementHeight - root.shadowPadding * 2), implicitHeight)
        y: root.placement === "top" ? root.shadowPadding : root.placementHeight - height - root.shadowPadding
        contentPadding: frame.variant === "osd" ? 0 : root.contentPadding
        contentComponent: root.contentComponent
        popupHost: popupPlacementHost
        onContentLoaded: {
            root.openingProbe.mark("contentLoaded");
            if (root.opened)
                Qt.callLater(root.resetVisibleContent);
        }
        Keys.onEscapePressed: {
            if (root.childPopup && root.childPopup.opened) {
                const childMenu = root.childPopup.menu;
                if (!childMenu || typeof childMenu.handleEscape !== "function" || !childMenu.handleEscape())
                    root.childPopup.close(true);
            } else if (!root.menu || typeof root.menu.handleEscape !== "function" || !root.menu.handleEscape())
                root.close();
        }
    }

    Item {
        // Observe presses before buttons or the Controls overlay consume them.
        // A passive grab leaves the original target's action and focus intact.
        anchors.fill: parent
        z: frame.Controls.Overlay.overlay ? frame.Controls.Overlay.overlay.z + 2 : 2
        PointHandler {
            acceptedButtons: Qt.AllButtons
            onActiveChanged: {
                if (active && root.childPopup)
                    root.childPopup.close(false);
            }
        }
    }

    Connections {
        function onNavigationChanged() {
            frame.resetScroll();
        }

        target: root.menu
        ignoreUnknownSignals: true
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
