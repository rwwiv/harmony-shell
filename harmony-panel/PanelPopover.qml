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
    readonly property alias placementHost: popupPlacementHost
    property Component contentComponent
    property bool animationsEnabled: true
    property real destinationRight: 0
    property real previousRight: 0
    property real previousHeight: 0
    property real switchProgress: 1
    readonly property real shownRight: PopupPlacement.interpolateRight(previousRight, destinationRight, switchProgress)
    property bool mappingEnabled: true
    property bool screenshotBusy: false
    property bool keyboardSuspended: false
    readonly property bool confirmationOccluded: menu?.confirmationOccluded === true
    readonly property bool modalGrab: Quickshell.env("HARMONY_PANEL_RETAIN_POPUP_FOCUS") !== "0"
    // Resource/input ownership ends at close; only pixels outlive logical openness.
    property bool opened: false
    property bool keyboardOpening: false
    property bool contentResetPending: false
    property bool retained: false
    property real presentationOpacity: 0
    // presentationOpacity is the presentation's progress (0 hidden, 1 shown). The
    // panel slides its full height out from behind the bar, clipped at the bar's
    // edge, and becomes opaque over the first part of the slide.
    readonly property real presentationOffset: animationsEnabled ? (placement === "top" ? -1 : 1) * (frame.height + shadowPadding) * (1 - presentationOpacity) : 0
    readonly property real visualOpacity: confirmationOccluded ? 0
        : animationsEnabled ? Math.min(1, presentationOpacity * Style.popupSlideFadeRate) : presentationOpacity
    property bool openingFramePending: false
    property bool mappedFrameSubmitted: false
    readonly property Item loadedContent: frame.loadedContent
    // Different menu components provide an optional reset() hook.
    readonly property var menu: frame.menu
    readonly property var outsideSurface: ({
            window: root,
            namespace: "harmony-panel-popover",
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
        destinationRight = placement.right;
        margins.top = (root.placement === "top" ? root.edgeOffset : 8) - shadowPadding;
        margins.bottom = (root.placement === "top" ? 8 : root.edgeOffset) - shadowPadding;
    }

    // Capture before the coordinator swaps the trigger and its Loader. Never
    // retain outgoing content or delay the new control's input ownership.
    function switchOrigin() {
        if (!animationsEnabled || !opened || !mappedFrameSubmitted || presentationOpacity !== 1)
            return null;
        return {right: shownRight, height: frame.height, width: surfaceWidth};
    }

    function settleSwitch() {
        travel.stop();
        switchProgress = 1;
    }

    function open(previous) {
        openingProbe.mark("openStart");
        openingFocusRequested(keyboardOpening);
        contentResetPending = true;
        updatePosition();
        fade.stop();
        const freshMapping = !retained;
        settleSwitch();
        // Different-width menus and distant jumps use the ordinary entrance
        // rather than sweeping a native window across unrelated controls.
        if (previous && mappingEnabled && previous.width === surfaceWidth
                && PopupPlacement.nearby(previous.right, destinationRight, Style.popupWidth)) {
            previousRight = previous.right;
            previousHeight = previous.height;
            switchProgress = 0;
            travel.start();
        } else if (opened && animationsEnabled && mappingEnabled) {
            presentationOpacity = 0;
        }
        retained = true;
        opened = true;
        requestKeyboardFocus(false);
        if (freshMapping && animationsEnabled && mappingEnabled)
            openingFramePending = true;
        else if (!travel.running)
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
        const wasOccluded = confirmationOccluded;
        opened = false;
        travel.stop();

        frame.closeTextContextMenu();
        if (menu && typeof menu.closeDropdown === "function")
            menu.closeDropdown();

        if (!wasOpened)
            return;
        if (menu && typeof menu.closed === "function")
            menu.closed();
        if (wasOccluded) {
            // This source is already hidden. Do not let its normal closing
            // fade paint it again after the confirmation releases ownership.
            fade.stop();
            openingFramePending = false;
            presentationOpacity = 0;
            retained = false;
        } else {
            animateOpacity(0, Style.popupSlideOutDuration);
        }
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
        if (modalGrab)
            frame.forceActiveFocus(Qt.OtherFocusReason);
        if (menu && typeof menu.reset === "function")
            menu.reset(keyboardOpening);
        keyboardOpening = false;
        openingProbe.mark("resetEnd");
        // A reused, non-animated menu can finish resetting without dirtying
        // its visuals. Submit a frame so the probe can observe that endpoint.
        if (openingProbe.sample && mappedFrameSubmitted && presentationOpacity === 1 && switchProgress === 1)
            frame.Window.window?.update();
    }

    // A menu may declare its own frame width (popupWidth); others use the shared 360px.
    readonly property real surfaceWidth: menu && menu.popupWidth !== undefined ? menu.popupWidth : Style.popupWidth
    implicitWidth: surfaceWidth + shadowPadding * 2
    // qmllint disable missing-property
    margins.right: Math.round(shownRight - shadowPadding)
    // qmllint enable missing-property
    // Fallback before the compositor resolves the opposing anchors.
    implicitHeight: screen ? Math.max(1, screen.height - reservedHeight - edgeOffset - 8 + shadowPadding * 2) : 640
    color: "transparent"
    visible: retained && mappingEnabled
    screen: panelWindow ? panelWindow.screen : null
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.namespace: "harmony-panel-popover"
    WlrLayershell.layer: WlrLayer.Overlay
    // Enable keyboard input only after the first mapping commit; the native
    // grab in PanelInstance admits this surface and the bars.
    WlrLayershell.keyboardFocus: opened && mappedFrameSubmitted && !screenshotBusy && !keyboardSuspended ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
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
            settleSwitch();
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
        value: Math.max(0, root.height - 2 * root.shadowPadding - frame.topInset - frame.bottomInset)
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
            if (root.opened && root.visible && root.openingProbe.sample) {
                const progress = root.presentationOpacity * root.switchProgress;
                const hasContent = !!root.loadedContent && frame.height > 0;
                const contentState = hasContent && !root.contentResetPending
                    ? root.menu?.openingContentState ?? "ready" : "loading";
                root.openingProbe.frame(frame.height, root.height, progress,
                    hasContent && progress > 0 && root.visualOpacity > 0,
                    progress === 1, contentState);
            }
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
        id: travel
        target: root
        property: "switchProgress"
        to: 1
        duration: Style.disclosureMotionDuration
        easing.type: Easing.OutCubic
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

    anchors {
        // Disclosures grow inside the window; only the input mask follows the frame.
        top: true
        bottom: true
        right: true
    }

    PopupPlacementHost {
        id: popupPlacementHost
        availableHeight: root.height
    }

    PanelPopupFrame {
        id: frame
        parent: popupPlacementHost
        focusFollowsPointer: root.opened && !root.screenshotBusy && !root.confirmationOccluded
        animationsEnabled: root.animationsEnabled
        contentMotionEnabled: root.opened && root.presentationOpacity === 1
        attachedTop: !frame.adwaita && root.placement === "top" && root.panelGap <= 0

        opacity: root.visualOpacity
        x: root.shadowPadding + (root.horizontalAlignment === "right" ? parent.width - root.shadowPadding * 2 - width : root.horizontalAlignment === "center" ? (parent.width - root.shadowPadding * 2 - width) / 2 : 0)
        width: frame.variant === "osd" ? Math.min(implicitWidth, parent.width - root.shadowPadding * 2) : parent.width - root.shadowPadding * 2
        height: Math.min(Math.max(0, root.height - root.shadowPadding * 2),
                         implicitHeight + (root.previousHeight - implicitHeight) * (1 - root.switchProgress))
        incomingOpacity: root.switchProgress
        y: root.placement === "top" ? root.shadowPadding : root.height - height - root.shadowPadding
        contentPadding: frame.variant === "osd" ? 0 : root.contentPadding
        contentComponent: root.contentComponent
        popupHost: popupPlacementHost
        onContentLoaded: {
            root.openingProbe.mark("contentLoaded");
            if (root.opened)
                Qt.callLater(root.resetVisibleContent);
        }
        Keys.onEscapePressed: if (!root.menu || typeof root.menu.handleEscape !== "function" || !root.menu.handleEscape())
            root.close()
    }

    // The native grab admits the whole popover window. Within that window,
    // shield the parent while an item popup in Qt's overlay is open.
    MouseArea {
        parent: popupPlacementHost
        anchors.fill: frame
        enabled: root.opened && !root.confirmationOccluded && root.modalGrab && root.outsideInnerLayers.length > 0
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: root.outsideInnerLayers[0]?.dismiss()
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
            width: root.opened && !root.confirmationOccluded ? root.width : 0
            height: root.opened && !root.confirmationOccluded ? root.height : 0
            intersection: Intersection.Intersect
        }
    }
}
