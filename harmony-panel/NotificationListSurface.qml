pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import QtQuick.Controls.Basic as Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "components"
import "components/PanelStyle.js" as Style
import "Notifications.js" as Rules
import "OsdPlacement.js" as Placement
import "NotificationFrame.js" as Frame

// Only Host owns platform objects. Content is also the offline fixture boundary.
Scope {
    id: root
    required property var services
    required property var coordinator
    property bool animationsEnabled: services.animationsEnabled !== false
    property var targetScreen: null
    property bool shown: false
    property bool fullScreenHost: false
    readonly property bool popupOwnsFocus: coordinator.owner !== null && coordinator.owner !== undefined
    readonly property var controller: services.notificationState
    readonly property var window: hosts.instances.find(host => host.screen === targetScreen) || null
    Component.onCompleted: coordinator.notificationList = root
    Component.onDestruction: {
        close(false);
        if (coordinator.notificationList === root)
            coordinator.notificationList = null;
    }

    function toggle(screen = null, keyboard = true) {
        if (shown) {
            close();
            return;
        }
        open(screen || Quickshell.screens.find(candidate => candidate.name === (Hyprland.focusedMonitor?.name || "")) || Quickshell.screens[0], keyboard);
    }
    function open(screen, keyboard = false) {
        if (!controller?.ready || !Quickshell.screens.includes(screen))
            return false;
        close(false);
        for (const surface of services.notificationSurfaces)
            surface.close();
        targetScreen = screen;
        if (window?.focusLease)
            window.focusLease.beginOpening(keyboard && !popupOwnsFocus, window);
        shown = true;
        controller.listOpen = true;
        window.viewContent.open(keyboard);
        return true;
    }
    function close(animate = true) {
        if (window)
            window.viewContent.close(animate);
        shown = false;
        if (controller)
            controller.listOpen = false;
        targetScreen = null;
    }
    Instantiator {
        model: root.services.notificationSurfaces
        delegate: Connections {
            required property var modelData
            target: modelData
            function onShownChanged() {
                if (modelData.shown)
                    root.close();
            }
        }
    }
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (!Quickshell.screens.includes(root.targetScreen))
                root.close(false);
        }
    }
    // Native mapping/focus is class C, never instantiated by the content tests.
    // qmllint disable uncreatable-type
    component Host: PanelWindow {
        id: host
        required property var modelData
        readonly property alias viewContent: content
        readonly property alias focusLease: historyFocus
        readonly property var panel: root.coordinator.hosts.find(candidate => candidate.screen === screen)
        readonly property bool popupAbove: !!panel && (panel.popup.visible || panel.childPopup.visible)
        readonly property real edgeInset: Style.panelEdgeInset + Style.notificationExtraInset
        readonly property real newsTop: (panel ? panel.popup.reservedHeight + panel.popup.edgeOffset : Style.panelEdgeInset) + Style.notificationExtraInset
        readonly property real surfaceTop: root.fullScreenHost ? 0 : Math.max(0, newsTop - Style.popupShadowPadding)
        readonly property real placementHeight: Math.max(1, (modelData ? modelData.height : 1) - surfaceTop)
        readonly property real fittedHeight: Math.ceil(Math.min(placementHeight, Math.max(content.y + content.presentationHeight + Style.popupShadowPadding, popupPlacementHost.maximumBottom + Style.popupShadowPadding)))
        property real retainedHeight: 0
        onFittedHeightChanged: if (visible)
            retainedHeight = Math.max(retainedHeight, fittedHeight)
        onVisibleChanged: retainedHeight = visible ? fittedHeight : 0
        screen: modelData
        visible: (root.shown && root.targetScreen === screen) || content.exiting
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: root.fullScreenHost ? (modelData ? modelData.width : 1) : Math.min(modelData ? modelData.width : 1, Math.ceil(content.width + edgeInset + Style.popupShadowPadding))
        implicitHeight: root.fullScreenHost ? (modelData ? modelData.height : 1) : Math.min(placementHeight, Math.max(fittedHeight, retainedHeight))
        margins.top: surfaceTop
        WlrLayershell.namespace: "harmony-notification-list"
        WlrLayershell.layer: popupAbove ? WlrLayer.Top : WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible && content.mapped && !content.exiting ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        anchors {
            top: true
            bottom: root.fullScreenHost
            right: true
        }
        mask: Region {
            // Region.item does not observe ancestor movement (including the entrance slide).
            x: Math.floor(content.x + content.inputRegion.x)
            y: Math.floor(content.y + content.inputRegion.y)
            width: content.shown && !content.exiting ? Math.ceil(content.inputRegion.width) : 0
            height: content.shown && !content.exiting ? Math.ceil(content.inputRegion.height) : 0
            Region {
                item: content.menuSurface
            }
        }
        PopupPlacementHost {
            id: popupPlacementHost
            availableHeight: host.placementHeight
        }
        Content {
            id: content
            parent: popupPlacementHost
            enabled: !exiting
            controller: root.controller
            animationsEnabled: root.animationsEnabled
            sizeBoost: Placement.sizeBoost(host.devicePixelRatio, Style.osdReferenceScale, Style.osdMaxSizeBoost)
            frameDevicePixelRatio: host.devicePixelRatio
            swipeRunway: Math.max(0, host.width - x - width - frameClearance)
            focusFollowsPointer: root.services.settings?.snapshot?.interaction?.focusFollowsPointer === true
            groupSources: root.services.settings?.snapshot?.appearance?.notificationGrouping !== false
            // The edge-fade texture must not acquire a second fractional translation.
            x: Frame.pixelPosition(host.width - width - Style.panelEdgeInset - Style.notificationExtraInset + (1 - slideAmount) * (width + Style.panelEdgeInset + Style.notificationExtraInset + frameClearance), host.devicePixelRatio)
            y: Frame.pixelPosition(host.newsTop - host.surfaceTop, host.devicePixelRatio)
            height: Math.max(1, host.placementHeight - y - 8)
            popupHost: popupPlacementHost
            resolveSourceName: value => {
                for (const candidate of [value.desktopEntry, value.appName]) {
                    const id = String(candidate || "").trim().replace(/\.desktop$/, "");
                    if (!id)
                        continue;
                    const desktop = DesktopEntries.byId(id);
                    const name = String(desktop?.name || "").trim();
                    if (name)
                        return Rules.sourceName(value, name);
                }
                return Rules.sourceName(value);
            }
            resolveIcon: (name, desktopEntry) => {
                if (name.startsWith("/") || name.includes(":"))
                    return name;
                const icon = name ? Quickshell.iconPath(name, true) : "";
                const desktop = desktopEntry ? DesktopEntries.byId(desktopEntry.replace(/\.desktop$/, "")) : null;
                return icon || (desktop?.icon ? Quickshell.iconPath(desktop.icon, true) : "");
            }
            onCloseRequested: root.close()
        }
        Connections {
            target: host.contentItem.Window.window
            function onFrameSwapped() {
                content.frameSubmitted(host.visible);
            }
        }
        NativeFocusHandoff {
            id: historyFocus
            windows: [host].concat(root.coordinator.bars)
            targetWindow: host
            opened: host.visible && content.shown && !content.exiting && !root.popupOwnsFocus
            ready: host.visible && content.mapped && !content.exiting && !root.popupOwnsFocus
            focusFollowsPointer: content.focusFollowsPointer
            outsideRole: "history"
            outsideSurfaces: [
                {
                    window: host,
                    namespace: "harmony-notification-list",
                    items: [content.inputRegion, content.menuSurface]
                }
            ]
            outsideInnerLayers: content.menuSurface ? [
                {
                    surface: historyFocus.outsideSurfaces[0],
                    item: content.menuSurface,
                    dismiss: () => content.slots.find(slot => slot.card?.menuOpen)?.card.closeDropdown()
                }
            ] : []
            onDismissed: if (!root.popupOwnsFocus)
                root.close()
        }
    }
    // qmllint enable uncreatable-type
    Variants {
        id: hosts
        model: Quickshell.screens
        delegate: Host {}
    }

    component Content: FocusScope {
        id: view
        required property var controller
        property bool animationsEnabled: true
        property real sizeBoost: 1
        property real frameDevicePixelRatio: 0
        property real swipeRunway: 0
        readonly property real frameClearance: frameDevicePixelRatio > 0 ? 1 / frameDevicePixelRatio : 0
        readonly property bool frameAlignmentMoving: slideEntrance.running || slideExit.running || list.moving || scrollController.active || scrollController.momentumActive || scrollController.wheelAnimation.running || groups.some(group => group.animating) || slots.some(slot => slot.card?.bodyAnimating)
        property Item popupHost: view
        property var resolveIcon: name => name
        property var resolveSourceName: value => Rules.sourceName(value)
        property bool shown: false
        property bool mapped: false
        property bool keyboardInput: false
        property bool keyboardNavigated: false
        property bool surfaceActive: Window.window?.active ?? false
        property bool focusFollowsPointer: false
        property bool groupSources: true
        property var groups: []
        property string clearSourceKey: ""
        property Item clearOrigin: null
        readonly property var clearEntries: controller ? controller.entries.filter(value => !clearSourceKey || Rules.sourceKey(value) === clearSourceKey) : []
        property bool confirming: false
        property bool clearing: false
        property real clearAmount: 1
        readonly property real clearSlideDistance: width + swipeRunway + 2 * frameClearance
        readonly property int clearEntryDuration: 320
        readonly property int clearEntryDelay: 55
        property var clearTargets: []
        readonly property int clearDuration: clearEntryDuration + Math.max(0, clearTargets.length - 1) * clearEntryDelay
        property var clearKeys: []
        property var clearPendingKeys: []
        property bool clearSubmitted: false
        property bool clearDispatching: false
        readonly property bool groupClearArmed: clearSourceKey !== "" && !confirming
        readonly property string bellArtwork: "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><g fill="none" stroke="' + PopupStyle.foreground + '" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="M10.268 21a2 2 0 0 0 3.464 0"/><path d="M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8c0 4.499-1.411 5.956-2.738 7.326"/></g></svg>')
        property var slots: []
        property var missedKeys: []
        property var initialKeys: []
        property var failedImages: []
        property var focusedKey: null
        property int focusRevision: 0
        property var pendingFocusReturn: null
        property Item pointerPressTarget: null
        property var now: new Date()
        property bool refreshing: false
        property real entranceAmount: 1
        // Independent of card entrances so incoming notifications never slide the tray again.
        property real slideAmount: 1
        property bool exiting: false
        readonly property real s: sizeBoost
        readonly property bool frozen: clearing || (inputPress.active && !!pointerPressTarget) || groups.some(group => group.animating || (surfaceActive && group.hovered) || group.pressing) || slots.some(slot => slot.card && ((surfaceActive && slot.card.hovered) || slot.card.pressing || slot.card.swipingAway || slot.card.menuOpen || slot.card.bodyAnimating || slot.bodyAnimating))
        readonly property var focusedCard: slots.find(slot => slot.key === focusedKey)?.card || null
        readonly property var menuSurface: slots.find(slot => slot.card?.menuOpen)?.card.dropdownSurface || null
        readonly property alias listView: list
        readonly property alias edgeFade: fade
        readonly property alias scroll: scrollController
        readonly property alias footerCommand: clearTrigger
        readonly property alias inputRegion: inputRegion
        readonly property real groupSpacing: Style.popupTaskSpacing * s
        readonly property real footerSpacing: (groupSources ? Style.spaceGroup : Style.spaceRelated) * s
        readonly property real entriesHeight: groupSources ? Math.max(0, groups.reduce((sum, group) => sum + group.height + groupSpacing, -groupSpacing)) : slots.reduce((sum, slot) => sum + slot.height + 8 * s, -8 * s)
        readonly property real normalHeight: slots.length ? list.height + footerSpacing + clearTrigger.height : empty.height
        // Reserve disclosure targets once, rather than resizing native buffers
        // on every body/stack animation frame.
        readonly property real presentationHeight: {
            if (!slots.length)
                return normalHeight;
            let entries = 0;
            if (groupSources) {
                for (const group of groups) {
                    let target = group.height;
                    if (group.expanded) {
                        target = group.contentTop + group.slots.reduce((sum, slot) => sum + targetCardHeight(slot) + Style.spaceRelated * s, -Style.spaceRelated * s);
                        if (group.hasStack)
                            target += Style.spaceRelated * s + group.toggleControl.height;
                    } else if (group.slots.length) {
                        target += targetCardHeight(group.slots[0]) - group.slots[0].height;
                    }
                    entries += target + groupSpacing;
                }
                entries = Math.max(0, entries - groupSpacing);
            } else {
                entries = slots.reduce((sum, slot) => sum + targetCardHeight(slot) + Style.spaceRelated * s, -Style.spaceRelated * s);
            }
            return Math.min(height, entries + footerSpacing + clearTrigger.height);
        }
        function targetCardHeight(slot) {
            const card = slot.card;
            return slot.height + (card?.bodyExpanded ? Math.max(0, card.bodyViewport.expandedHeight - card.bodyViewport.height) : 0);
        }
        signal closeRequested
        width: 300 * s
        visible: shown
        enabled: shown && !clearing
        onFrozenChanged: if (shown && !frozen)
            thaw.start()
        onGroupSourcesChanged: if (shown) {
            scrollController.stop();
            clearGroups();
            refresh();
        }

        function visibleSlots() {
            return slots.filter(slot => slot.card && (!groupSources || !slot.group || slot.group.expanded || slot.group.slots[0] === slot));
        }
        function retireSlot(slot) {
            if (slot.card) {
                slot.card.closeDropdown();
                slot.card.visible = false;
                slot.card.destroy();
                slot.card = null;
            }
            if (slot.cardClip) {
                slot.cardClip.destroy();
                slot.cardClip = null;
            }
        }
        function clearGroups() {
            for (const slot of slots) {
                if (slot.card) {
                    slot.card.parent = list.contentItem;
                    slot.card.x = 0;
                    slot.card.y = slot.y;
                    slot.card.listY = slot.y;
                    slot.card.visible = true;
                    slot.card.enabled = true;
                    slot.card.z = 0;
                }
                if (slot.cardClip) {
                    slot.cardClip.destroy();
                    slot.cardClip = null;
                }
                slot.group = null;
            }
            for (const group of groups) {
                group.visible = false;
                group.destroy();
            }
            groups = [];
        }
        function arrangeGroups() {
            let y = 0;
            for (const group of groups) {
                group.y = y;
                let localY = 0;
                let coveredBottom = 0;
                for (let index = 0; index < group.slots.length; ++index) {
                    const slot = group.slots[index];
                    const position = localY * group.reveal;
                    const covered = Math.max(0, coveredBottom - position);
                    slot.y = y + group.contentTop + position;
                    if (slot.card && slot.cardClip) {
                        // Translucent material must not expose covered text.
                        // Move the whole card, clipping only what remains below
                        // the preceding card rather than fading its contents.
                        slot.cardClip.y = position + covered;
                        slot.cardClip.height = Math.max(0, slot.height - covered) + 2 * frameClearance;
                        slot.cardClip.z = group.slots.length - index;
                        slot.cardClip.visible = covered < slot.height && (index === 0 || group.expanded || group.animating);
                        slot.card.x = frameClearance;
                        slot.card.y = frameClearance - covered;
                        slot.card.listY = slot.y;
                        slot.card.visible = index === 0 || group.expanded || group.animating;
                        slot.card.enabled = index === 0 || (group.expanded && !group.animating);
                    }
                    coveredBottom = Math.max(coveredBottom, position + slot.height);
                    localY += slot.height + 8 * s;
                }
                y += group.height + groupSpacing;
            }
            const maximum = list.originY + Math.max(0, y - groupSpacing - list.height);
            list.contentY = Math.max(list.originY, Math.min(list.contentY, maximum));
        }
        function reconcileGroups(next, preserveOrder) {
            const definitions = Rules.sourceGroups(next.filter(slot => slot.card).map(slot => entry(slot.key)));
            const order = preserveOrder ? groups.map(group => group.sourceKey).concat(definitions.map(value => value.key).filter(key => !groups.some(group => group.sourceKey === key))) : definitions.map(value => value.key);
            const arranged = [];
            for (const key of order) {
                const definition = definitions.find(value => value.key === key);
                if (!definition)
                    continue;
                let group = groups.find(value => value.sourceKey === key);
                if (!group) {
                    group = sourceGroups.createObject(list.contentItem, {
                        sourceKey: key,
                        entering: animationsEnabled && !definition.entries[0].wasDrawn
                    });
                    if (!group) {
                        console.error("harmony-panel notifications: source group creation failed");
                        for (const value of definition.entries)
                            retireSlot(next.find(slot => slot.key === value.key));
                        continue;
                    }
                }
                group.sourceName = resolveSourceName(definition.entries[0]);
                const members = definition.entries.map(value => next.find(slot => slot.key === value.key));
                // Freeze retains the current stack's order, just as the flat list
                // keeps its reading anchor while a card or menu owns input.
                group.slots = preserveOrder ? group.slots.filter(slot => members.includes(slot)).concat(members.filter(slot => !group.slots.includes(slot))) : members;
                for (const slot of group.slots) {
                    slot.group = group;
                    if (!slot.cardClip) {
                        slot.cardClip = cardClips.createObject(group.body);
                        if (!slot.cardClip) {
                            console.error("harmony-panel notifications: source card clip creation failed key=" + slot.key);
                            retireSlot(slot);
                            continue;
                        }
                    }
                    slot.cardClip.parent = group.body;
                    slot.card.parent = slot.cardClip;
                }
                group.slots = group.slots.filter(slot => slot.card);
                if (!group.slots.length) {
                    group.destroy();
                    continue;
                }
                arranged.push(group);
            }
            for (const group of groups.filter(value => !arranged.includes(value))) {
                group.visible = false;
                group.destroy();
            }
            groups = arranged;
            arrangeGroups();
            return arranged.reduce((all, group) => all.concat(group.slots), []);
        }
        function toggleSource(key) {
            const group = groups.find(value => value.sourceKey === key);
            if (!group)
                return;
            cancelFocusReturn();
            scrollController.stop();
            for (const slot of group.slots)
                slot.card?.closeDropdown();
            if (!group.expanded && !group.slots.length)
                return;
            const target = !group.expanded;
            if (!target && group.slots.some(slot => slot.key === focusedKey))
                focusedKey = group.slots[0]?.key ?? null;
            group.setExpanded(target);
            arrangeGroups();
            focusEntry(group.slots[0]?.key ?? null, keyboardInput);
            controller.drawnIds = visibleSlots().map(slot => slot.key);
        }

        function open(keyboard = false) {
            close();
            now = new Date();
            keyboardInput = keyboard;
            keyboardNavigated = false;
            missedKeys = controller.entries.filter(entry => entry.missed && !entry.transient).map(entry => entry.key);
            initialKeys = controller.entries.map(entry => entry.key);
            entranceAmount = animationsEnabled ? 0 : 1;
            slideAmount = animationsEnabled ? 0 : 1;
            shown = true;
            refresh();
            focusedKey = slots[0]?.key ?? null;
        }
        function close(animate = false) {
            if (clearing) {
                clearMotion.stop();
                finishClear();
                animate = false;
            }
            if (animate && animationsEnabled && shown && mapped) {
                if (exiting)
                    return;
                for (const slot of slots)
                    slot.card?.closeDropdown();
                cancelFocusReturn();
                scrollController.stop();
                slideEntrance.stop();
                exiting = true;
                slideExit.start();
                return;
            }
            slideExit.stop();
            exiting = false;
            cancelFocusReturn();
            pointerRelease.stop();
            pointerPressTarget = null;
            thaw.stop();
            layout.stop();
            shown = false;
            resetClear();
            mapped = false;
            confirming = false;
            scrollController.stop();
            clearGroups();
            for (const slot of slots)
                retireSlot(slot);
            slots = [];
            list.contentY = list.originY;
            focusedKey = null;
            missedKeys = [];
            initialKeys = [];
            failedImages = [];
            clearSourceKey = "";
            clearOrigin = null;
            focus = false;
            entrance.stop();
            entranceAmount = 1;
            slideEntrance.stop();
            slideAmount = 1;
        }
        function frameSubmitted(visible) {
            if (!shown || !visible || mapped)
                return;
            mapped = true;
            controller.listMapped();
            focusEntry(focusedKey, keyboardInput);
            if (animationsEnabled) {
                entranceAmount = 0;
                entrance.start();
                slideEntrance.start();
            }
        }
        function entry(key) {
            return controller.entries.find(value => value.key === key);
        }
        function refresh(measureExpansion = false) {
            if (!shown || refreshing)
                return;
            const focusTarget = view.Window.window?.activeFocusItem;
            const focusCard = focusedCard;
            refreshing = true;
            const old = slots.slice();
            const anchor = visibleSlots().find(slot => slot.y + slot.height > list.contentY - list.originY);
            const anchorOffset = anchor ? anchor.y - (list.contentY - list.originY) : 0;
            const away = list.contentY > list.originY + 0.5;
            let next = old.slice();
            for (const slot of next) {
                const value = entry(slot.key);
                if (!value && slot.card) {
                    retireSlot(slot);
                } else if (value && slot.card) {
                    slot.card.entry = cardValue(value);
                    if (measureExpansion) {
                        // Wait for the Column's final polish before releasing the
                        // disclosure hold; unrelated frozen resizes still wait.
                        const disclosurePending = slot.card.bodyAnimating || slot.bodyAnimating || slot.expanded !== slot.card.bodyExpanded;
                        const disclosureHeight = Math.max(44 * slot.card.sizeBoost, slot.card.nonBodyHeight() + slot.card.bodyViewport.height);
                        const disclosureMeasured = !slot.card.body || Math.abs(slot.card.naturalHeight - disclosureHeight) < 0.01;
                        if (disclosurePending && (slot.card.bodyAnimating || disclosureMeasured)) {
                            slot.height = slot.card.naturalHeight;
                            slot.expanded = slot.card.bodyExpanded;
                            slot.bodyAnimating = slot.card.bodyAnimating;
                        }
                        slot.naturalHeight = slot.card.naturalHeight;
                    }
                    if (!frozen)
                        slot.height = slot.card.naturalHeight;
                }
            }
            if (!frozen) {
                next = next.filter(slot => slot.card);
                for (const value of controller.entries) {
                    if (!next.some(slot => slot.key === value.key)) {
                        const card = cards.createObject(list.contentItem, {
                            entry: cardValue(value),
                            listOwner: view,
                            entering: animationsEnabled && !value.wasDrawn
                        }) as NotificationCard;
                        if (!card) {
                            console.error("harmony-panel notifications: list card creation failed", value.key);
                            continue;
                        }
                        next.push({
                            key: value.key,
                            card: card,
                            height: card.naturalHeight,
                            naturalHeight: card.naturalHeight,
                            expanded: card.bodyExpanded,
                            bodyAnimating: card.bodyAnimating,
                            y: 0
                        });
                    }
                }
                next.sort((a, b) => entry(b.key).received - entry(a.key).received || Number(b.key) - Number(a.key));
            }
            let y = 0;
            for (const slot of next) {
                slot.y = y;
                if (slot.card) {
                    slot.card.y = y;
                    slot.card.listY = y;
                    slot.card.heldHeight = slot.height;
                }
                y += slot.height + 8 * s;
            }
            if (groupSources)
                next = reconcileGroups(next, frozen);
            const previousIndex = old.findIndex(slot => slot.key === focusedKey);
            slots = next;
            list.forceLayout();
            if (away && anchor && next.some(slot => slot.key === anchor.key))
                list.contentY = list.originY + next.find(slot => slot.key === anchor.key).y - anchorOffset;
            else
                list.contentY = Math.max(list.originY, Math.min(list.contentY, list.originY + Math.max(0, list.contentHeight - list.height)));
            if (!visibleSlots().some(slot => slot.key === focusedKey)) {
                const live = visibleSlots();
                focusedKey = live[Math.max(0, Math.min(previousIndex, live.length - 1))]?.key ?? null;
                if (mapped && !confirming && !groupClearArmed)
                    focusEntry(focusedKey, keyboardInput);
            }
            // Waiting for a layout freeze is not DND/fullscreen suppression.
            if (mapped) {
                for (const value of controller.entries) {
                    if (!initialKeys.includes(value.key))
                        value.missed = false;
                }
                controller.drawnIds = visibleSlots().map(slot => slot.key);
                if (next.some(slot => !old.some(previous => previous.key === slot.key)) && animationsEnabled && !entrance.running) {
                    entranceAmount = 0;
                    entrance.start();
                }
            }
            refreshing = false;
            if ((confirming || groupClearArmed) && (!clearOrigin || !clearOrigin.visible))
                cancelClear(false);
            if ((confirming || groupClearArmed) && clearOrigin && focusTarget === clearOrigin && clearOrigin.visible && view.Window.window?.activeFocusItem === list.currentItem)
                clearOrigin.forceActiveFocus(keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason);
            // ListView's sizing delegates are not keyboard stops. Rebuilding its
            // model must not replace the focus of a surviving card or command.
            if (mapped && shown && !confirming && focusCard && focusedKey === focusCard.entry.key && slots.some(slot => slot.card === focusCard) && !focusCard.menuOpen && ownsFocus(focusCard, focusTarget) && focusTarget.visible && focusTarget.enabled && view.Window.window?.activeFocusItem === list.currentItem)
                focusTarget.forceActiveFocus(keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason);
        }
        function scheduleLayout() {
            layout.start();
        }
        function ownsFocus(card, item) {
            for (let candidate = item; candidate; candidate = candidate.parent) {
                if (candidate === card)
                    return true;
            }
            return false;
        }
        function pointerContains(item, position) {
            if (!item || !item.visible || !item.enabled)
                return false;
            const local = item.mapFromItem(view, position.x, position.y);
            return item.contains(local);
        }
        function pointerTakeover() {
            cancelFocusReturn();
            keyboardInput = false;
            keyboardNavigated = false;
            const focused = view.Window.window?.activeFocusItem;
            if (focused && ownsFocus(view, focused) && "focusReason" in focused)
                focused.focusReason = Qt.MouseFocusReason;
        }
        function pointerTarget(position) {
            if (confirming)
                return pointerContains(clearTrigger, position) ? clearTrigger : null;
            if (pointerContains(clearTrigger, position))
                return clearTrigger;
            if (!pointerContains(viewport, position))
                return null;
            for (const group of groups) {
                for (const control of [group.toggleControl, group.clearControl]) {
                    if (pointerContains(control, position))
                        return control;
                }
            }
            for (const slot of visibleSlots()) {
                const card = slot.card;
                if (!card || !pointerContains(card.paintedItem, position))
                    continue;
                const commands = [card.dismissControl, card.expandControl].concat(card.actionRow.children);
                return commands.find(item => item.opacity > 0 && pointerContains(item, position)) || card;
            }
            return null;
        }
        function followPointer(position) {
            if (!focusFollowsPointer || !shown || !mapped || !surfaceActive || menuSurface || confirming || groupClearArmed || inputPress.active)
                return false;
            const target = pointerTarget(position);
            if (!target)
                return false;
            cancelFocusReturn();
            keyboardInput = false;
            const slot = slots.find(value => value.card && ownsFocus(value.card, target));
            if (slot)
                focusedKey = slot.key;
            // Pointer takeover must not stop/reveal a scrolling list like key navigation.
            target.forceActiveFocus(Qt.MouseFocusReason);
            return true;
        }
        function cancelFocusReturn() {
            focusRevision++;
            pendingFocusReturn = null;
            focusReturn.stop();
        }
        function requestFocusReturn(card) {
            if (!shown || !mapped)
                return;
            pendingFocusReturn = {
                key: card.entry.key,
                card: card,
                revision: focusRevision
            };
            focusReturn.restart();
        }
        function canReturnFocus(request) {
            if (!request || !request.card || pendingFocusReturn !== request || request.revision !== focusRevision || !shown || !mapped || confirming || focusedKey !== request.key || !entry(request.key) || !slots.some(slot => slot.card === request.card) || request.card.menuOpen)
                return false;
            const focused = view.Window.window?.activeFocusItem;
            return focused === request.card || focused === request.card.overflowControl || focused === list.currentItem;
        }
        function returnEntryFocus() {
            const request = pendingFocusReturn;
            if (canReturnFocus(request)) {
                // Both shared popup close handlers have returned. Finish any
                // queued thaw before restoring the originating entry once.
                thaw.stop();
                refresh();
                if (canReturnFocus(request)) {
                    focusEntry(request.key);
                    return;
                }
            }
            cancelFocusReturn();
        }
        function cardValue(value) {
            // A paint copy never retains native action objects; activation resolves fresh.
            return Object.assign({}, value, {
                members: value.members.length ? [true] : [],
                actions: value.members.length ? value.actions : [],
                hints: value.members.length ? value.hints : {},
                image: !failedImages.includes(value.image) && (value.members.length || String(value.image || "").startsWith("file:")) ? value.image : ""
            });
        }
        function focusEntry(key, keyboard = true) {
            cancelFocusReturn();
            keyboardInput = keyboard;
            focusedKey = key;
            const slot = visibleSlots().find(slot => slot.key === key);
            const card = slot?.card;
            if (!card) {
                empty.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
                return;
            }
            scrollController.stop();
            card.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
            const inset = fade.revealInset;
            const start = list.contentY - list.originY;
            const top = slot.group?.slots[0] === slot ? slot.group.y : slot.y;
            if (top < start + inset)
                list.contentY = list.originY + Math.max(0, top - inset);
            else if (slot.y + card.height > start + list.height - inset)
                list.contentY = list.originY + Math.min(Math.max(0, list.contentHeight - list.height), slot.y + card.height - list.height + inset);
        }
        function dismiss(key) {
            controller.dismissEntry(entry(key), true);
            refresh();
        }
        function invoke(key, identifier = "default") {
            const value = entry(key);
            if (!value)
                return;
            if (identifier === "default" && !(value.members.length && value.actions.some(action => action.identifier === "default"))) {
                if (!controller.retainActions)
                    dismiss(key);
                return;
            }
            if (controller.invokeEntry(value, identifier) && identifier === "default")
                closeRequested();
        }
        function beginClear(sourceKey = "") {
            cancelFocusReturn();
            clearSourceKey = sourceKey;
            const group = groups.find(value => value.sourceKey === sourceKey);
            clearOrigin = group?.clearControl || clearTrigger;
            for (const slot of slots)
                slot.card?.closeDropdown();
            scrollController.stop();
            confirming = !group;
            clearOrigin.forceActiveFocus(keyboardInput ? Qt.TabFocusReason : Qt.MouseFocusReason);
        }
        function cancelClear(restoreFocus = true) {
            if (clearing)
                return;
            confirming = false;
            const target = clearOrigin?.visible ? clearOrigin : clearTrigger.visible ? clearTrigger : empty;
            clearOrigin = null;
            clearSourceKey = "";
            if (restoreFocus)
                target.forceActiveFocus(keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason);
        }
        function visibleClearTargets() {
            const targets = [];
            for (const slot of visibleSlots()) {
                if (!clearKeys.includes(slot.key))
                    continue;
                const target = slot.group && !slot.group.expanded ? slot.group : slot.card;
                if (!target || !target.visible || targets.includes(target))
                    continue;
                const top = target.mapToItem(list, 0, 0).y;
                if (top + target.height > 0 && top < list.height)
                    targets.push(target);
            }
            // Follow the bottom clear action upward through the visible entries.
            return targets.sort((a, b) => b.mapToItem(list, 0, 0).y - a.mapToItem(list, 0, 0).y);
        }
        function clearOffsetFor(target) {
            const index = clearTargets.indexOf(target);
            if (index < 0)
                return 0;
            const elapsed = (1 - clearAmount) * clearDuration - index * clearEntryDelay;
            const progress = Math.max(0, Math.min(1, elapsed / clearEntryDuration));
            // Each entry gets the same easing, independently of its start delay.
            const eased = progress < 0.5 ? 4 * progress * progress * progress : 1 - Math.pow(2 - 2 * progress, 3) / 2;
            return eased * clearSlideDistance;
        }
        function clearAll() {
            if (clearing)
                return;
            clearKeys = clearEntries.map(value => value.key);
            clearTargets = visibleClearTargets();
            clearing = true;
            scrollController.stop();
            if (animationsEnabled && clearTargets.length)
                clearMotion.start();
            else {
                clearAmount = 0;
                finishClear();
            }
        }
        function finishClear() {
            if (!clearing || clearSubmitted)
                return;
            clearSubmitted = true;
            clearDispatching = true;
            clearPendingKeys = clearKeys.slice();
            for (const key of clearKeys) {
                const value = entry(key);
                if (value && !controller.dismissEntry(value, true)) {
                    console.warn("harmony-panel notifications: clear failed key=" + key);
                    clearPendingKeys = clearPendingKeys.filter(pending => pending !== key);
                }
            }
            clearDispatching = false;
            reconcileClear();
            if (clearing)
                clearAck.start();
        }
        function reconcileClear() {
            if (!clearing || !clearSubmitted || clearDispatching)
                return;
            clearPendingKeys = clearPendingKeys.filter(key => !!entry(key));
            if (!clearPendingKeys.length)
                completeClear();
        }
        function resetClear() {
            clearAck.stop();
            clearKeys = [];
            clearTargets = [];
            clearPendingKeys = [];
            clearSubmitted = false;
            clearDispatching = false;
            confirming = false;
            clearOrigin = null;
            clearSourceKey = "";
            clearAmount = 1;
            clearing = false;
        }
        function completeClear() {
            // Retire old cards/groups offscreen before resetting their position.
            clearing = false;
            refresh();
            resetClear();
            focusEntry(visibleSlots()[0]?.key ?? null);
        }
        function commands() {
            if (!focusedCard)
                return [];
            const actions = focusedCard.readOnly ? [] : focusedCard.actionRow.children;
            return [focusedCard.expandControl].concat(actions).filter(item => item.visible && item.enabled && (item.objectName === "notificationExpand" || item.objectName === "notificationAction" || item.objectName === "notificationOverflow"));
        }
        function tab(backwards) {
            const group = slots.find(slot => slot.key === focusedKey)?.group;
            const stops = [focusedCard || empty].concat(commands(), group ? [group.toggleControl, group.clearControl] : [], slots.some(slot => slot.card) ? [clearTrigger] : []).filter(item => item.visible && item.enabled);
            const index = stops.findIndex(item => item.activeFocus);
            stops[(index + (backwards ? -1 : 1) + stops.length) % stops.length].forceActiveFocus(Qt.TabFocusReason);
        }
        function handleKey(event) {
            cancelFocusReturn();
            keyboardInput = true;
            keyboardNavigated = true;
            event.accepted = true;
            if (event.key === Qt.Key_Escape) {
                if (menuSurface) {
                    focusedCard?.closeDropdown();
                } else if (confirming || groupClearArmed)
                    cancelClear();
                else
                    closeRequested();
                return;
            }
            if (confirming || groupClearArmed) {
                if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                    event.accepted = event.isAutoRepeat;
                    return;
                }
                cancelClear(false);
                if ([Qt.Key_Delete, Qt.Key_Backspace].includes(event.key))
                    return;
            }
            if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                tab(event.key === Qt.Key_Backtab || !!(event.modifiers & Qt.ShiftModifier));
                return;
            }
            const group = slots.find(slot => slot.key === focusedKey)?.group;
            if (group && [Qt.Key_Left, Qt.Key_Right].includes(event.key)) {
                const expand = event.key === Qt.Key_Right;
                if (group.expanded !== expand && !event.isAutoRepeat)
                    toggleSource(group.sourceKey);
                return;
            }
            if (!focusedCard?.activeFocus && !group?.toggleControl.activeFocus && !group?.clearControl.activeFocus && !(focusFollowsPointer && focusedCard?.focusWithin)) {
                event.accepted = false;
                return;
            }
            const live = visibleSlots();
            let index = live.findIndex(slot => slot.key === focusedKey);
            if (event.key === Qt.Key_Up)
                index--;
            else if (event.key === Qt.Key_Down)
                index++;
            else if (event.key === Qt.Key_Home)
                index = 0;
            else if (event.key === Qt.Key_End)
                index = live.length - 1;
            else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
                const direction = event.key === Qt.Key_PageUp ? -1 : 1;
                const destination = (slots.find(slot => slot.key === focusedKey)?.y || 0) + direction * list.height;
                while (index + direction >= 0 && index + direction < live.length && (direction > 0 ? live[index].y < destination : live[index].y > destination))
                    index += direction;
            } else if ([Qt.Key_Delete, Qt.Key_Backspace].includes(event.key)) {
                if (!event.isAutoRepeat)
                    dismiss(focusedKey);
                return;
            } else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                if (!focusedCard.activeFocus) {
                    event.accepted = false;
                    return;
                }
                if (!event.isAutoRepeat) {
                    if (focusedCard.disclosureOnClick)
                        toggleSource(group.sourceKey);
                    else
                        invoke(focusedKey);
                }
                return;
            } else if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
                if (!event.isAutoRepeat && focusedCard.actions.length > 2 && !focusedCard.readOnly) {
                    focusedCard.menuFromEntry = true;
                    focusedCard.overflowControl.keyboardOpen = true;
                    focusedCard.overflowControl.clicked();
                }
                return;
            } else {
                event.accepted = false;
                return;
            }
            focusEntry(live[Math.max(0, Math.min(live.length - 1, index))]?.key ?? null);
        }
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => handleKey(event)
        Item {
            id: pointerInputObserver
            // Visit this passive observer before a child control accepts the
            // press. It never accepts the event or changes the clicked target.
            z: 1
            x: inputRegion.x
            y: inputRegion.y
            width: inputRegion.width
            height: inputRegion.height
            PointHandler {
                id: inputPress
                target: null
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onActiveChanged: {
                    if (active) {
                        pointerRelease.stop();
                        // Keep a keyboard-only dismiss target painted until the
                        // release has dispatched, even as keyboard feedback ends.
                        view.pointerPressTarget = view.pointerTarget(pointerInputObserver.mapToItem(view, point.position.x, point.position.y));
                        view.pointerTakeover();
                    } else if (view.shown) {
                        pointerRelease.start();
                    } else {
                        view.pointerPressTarget = null;
                    }
                }
            }
        }
        PointerFocus {
            scope: view
            enabled: view.focusFollowsPointer && view.shown && view.mapped
            suspended: !view.surfaceActive || !!view.menuSurface || inputPress.active
            resolveTarget: point => null
            onMoved: position => view.followPointer(view.mapFromGlobal(position.x, position.y))
        }
        MouseArea {
            // The first press elsewhere cancels only, never dismisses a card
            // or invokes an action underneath the inline confirmation.
            z: 2
            x: inputRegion.x
            y: inputRegion.y
            width: inputRegion.width
            height: inputRegion.height
            enabled: view.confirming || view.groupClearArmed
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                view.pointerTakeover();
                const point = mapToItem(view, mouse.x, mouse.y);
                if (view.pointerContains(view.clearOrigin, point))
                    mouse.accepted = false;
                else
                    view.cancelClear(false);
            }
        }
        Instantiator {
            model: view.commands().concat([clearTrigger])
            delegate: QtObject {
                required property Item modelData
                Component.onCompleted: modelData.Keys.forwardTo = [view]
            }
        }
        Connections {
            target: view.controller
            function onEntriesChanged() {
                view.refresh();
                view.reconcileClear();
            }
        }
        Timer {
            id: thaw
            objectName: "notificationListThaw"
            interval: 0
            onTriggered: view.refresh()
        }
        Timer {
            id: layout
            interval: 0
            onTriggered: view.refresh(true)
        }
        Timer {
            id: focusReturn
            objectName: "notificationListFocusReturn"
            interval: 0
            onTriggered: view.returnEntryFocus()
        }
        Timer {
            id: pointerRelease
            interval: 0
            onTriggered: view.pointerPressTarget = null
        }
        NumberAnimation {
            id: entrance
            target: view
            property: "entranceAmount"
            to: 1
            duration: Style.popupMotionDuration
            easing.type: Easing.OutCubic
            onFinished: {
                for (const group of view.groups)
                    group.entering = false;
                for (const slot of view.slots) {
                    if (slot.card)
                        slot.card.entering = false;
                }
            }
        }
        NumberAnimation {
            id: slideEntrance
            target: view
            property: "slideAmount"
            to: 1
            duration: Style.notificationEnterDuration
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            id: slideExit
            target: view
            property: "slideAmount"
            to: 0
            duration: Style.notificationExitDuration
            easing.type: Easing.OutCubic
            onFinished: view.close()
        }
        Timer {
            id: clearAck
            interval: 2000
            onTriggered: {
                console.warn("harmony-panel notifications: clear acknowledgement timed out keys=" + view.clearPendingKeys.join(","));
                view.completeClear();
            }
        }
        NumberAnimation {
            id: clearMotion
            target: view
            property: "clearAmount"
            from: 1
            to: 0
            duration: view.clearDuration
            easing.type: Easing.Linear
            onFinished: view.finishClear()
        }
        onAnimationsEnabledChanged: if (!animationsEnabled) {
            if (clearing) {
                clearMotion.stop();
                clearAmount = 0;
                finishClear();
            }
            if (exiting)
                close();
            entrance.stop();
            entranceAmount = 1;
            slideEntrance.stop();
            slideAmount = 1;
        }
        Item {
            id: inputRegion
            x: (empty.visible ? empty.x : 0) - view.frameClearance
            y: -view.frameClearance
            width: (empty.visible ? empty.width : view.width) + 2 * view.frameClearance
            height: view.normalHeight + 2 * view.frameClearance
        }
        Item {
            id: viewport
            readonly property real sizeBoost: view.s
            // Keep vertical clipping/fades, but let swipes paint to the screen edge.
            x: -view.frameClearance
            y: -view.frameClearance
            width: Frame.pixelExtent(view.width + 2 * view.frameClearance + view.swipeRunway, view.frameDevicePixelRatio)
            height: Frame.pixelExtent(list.height + 2 * view.frameClearance, view.frameDevicePixelRatio)
            layer.textureSize: view.frameDevicePixelRatio > 0 ? Qt.size(Math.round(width * view.frameDevicePixelRatio), Math.round(height * view.frameDevicePixelRatio)) : Qt.size(0, 0)
            clip: true
            visible: view.slots.length > 0
            opacity: replacement.amount
            ListView {
                id: list
                x: view.frameClearance
                y: view.frameClearance
                model: view.groupSources ? view.groups : view.slots
                spacing: view.groupSources ? view.groupSpacing : Style.spaceRelated * view.s
                delegate: Item {
                    required property var modelData
                    width: list.width
                    height: modelData.height
                }
                width: view.width
                height: Math.max(0, Math.min(view.entriesHeight, view.height - clearTrigger.height - view.footerSpacing))
                contentHeight: Math.max(0, view.entriesHeight)
                clip: false
                boundsBehavior: Flickable.StopAtBounds
                interactive: view.shown
                PopupEdgeFade {
                    id: fade
                    view: list
                    effectTarget: viewport
                    fadeSize: Style.scrollEdgeFadeSize * viewport.sizeBoost
                }
                Controls.ScrollBar.vertical: PopupScrollIndicator {
                    view: list
                    parent: list.parent.parent
                    anchors.top: parent.top
                    anchors.bottom: undefined
                    x: list.width + (Style.panelEdgeInset - width) / 2
                    height: list.height
                }
                TouchpadScrollController {
                    id: scrollController
                    flickable: list
                    wheelStep: 240
                    verticalOnly: true
                }
            }
        }
        NotificationClearButton {
            id: clearTrigger
            objectName: "notificationClearTrigger"
            x: (view.width - width) / 2
            y: list.height + view.footerSpacing
            width: Math.min(view.width, Math.ceil(implicitWidth))
            visible: view.slots.some(slot => slot.card)
            opacity: view.entranceAmount * replacement.amount * (view.clearSourceKey === "" ? view.clearAmount : 1)
            armed: view.confirming
            restText: qsTr("Clear all")
            name: armed ? qsTr("Confirm clearing all notifications") : restText
            flat: true
            tier: "quiet"
            font.pixelSize: Style.quietSize
            leftPadding: Style.spaceGroup
            rightPadding: leftPadding
            label.wrapMode: Text.NoWrap
            label.elide: Text.ElideRight
            animationsEnabled: view.animationsEnabled
            background.objectName: "notificationClearSurface"
            onTriggered: {
                if (armed)
                    view.clearAll();
                else
                    view.beginClear();
            }
        }
        TextMetrics {
            id: emptyTitleMetrics
            font: empty.messageFont
            text: empty.summary
        }
        NotificationCard {
            id: empty
            objectName: "notificationListEmpty"
            x: (view.width - width) / 2
            width: Math.min(view.width, Math.ceil(readingLeft + emptyTitleMetrics.advanceWidth + readingRight))
            visible: !view.clearing && !view.slots.some(slot => slot.card)
            sizeBoost: view.s
            frameDevicePixelRatio: view.frameDevicePixelRatio
            frameOrigin: Qt.point(view.x + x, view.y + y)
            interactive: false
            opacity: view.entranceAmount * replacement.amount * emptyEntrance.amount
            trailingLaneWidth: 0
            entry: ({
                    summary: qsTr("No notifications"),
                    members: [],
                    actions: [],
                    appIcon: view.bellArtwork
                })
        }
        ContentEntrance {
            id: replacement
            animationsEnabled: view.animationsEnabled
            active: view.shown
        }
        ContentEntrance {
            id: emptyEntrance
            animationsEnabled: view.animationsEnabled
            duration: 320
            easingType: Easing.InOutCubic
            active: view.shown && !view.clearing && !view.slots.some(slot => slot.card)
            revision: emptyEntrance.active
        }
        Component {
            id: cards
            ListedCard {}
        }
        Component {
            id: sourceGroups
            NotificationSourceGroup {
                id: sourceGroup
                width: view.width
                sizeBoost: view.s
                frameClearance: view.frameClearance
                swipeRunway: view.swipeRunway
                popupHost: view.popupHost
                animationsEnabled: view.animationsEnabled
                headingOpacity: entering ? view.entranceAmount : 1
                x: view.clearOffsetFor(sourceGroup)
                clearControlOffset: expanded ? view.clearOffsetFor(slots[slots.length - 1]?.card) : 0
                clearArmed: view.groupClearArmed && view.clearSourceKey === sourceKey
                onToggled: view.toggleSource(sourceKey)
                onClearRequested: {
                    if (clearArmed)
                        view.clearAll();
                    else
                        view.beginClear(sourceKey);
                }
                onClearCancelled: view.cancelClear(false)
                onFocused: control => {
                    if (slots.length)
                        view.focusedKey = slots[0].key;
                    if (view.keyboardInput) {
                        view.scroll.stop();
                        const top = control.mapToItem(view.listView.contentItem, 0, 0).y;
                        const inset = view.edgeFade.revealInset;
                        const start = view.listView.contentY;
                        if (top < start + inset)
                            view.listView.contentY = Math.max(view.listView.originY, top - inset);
                        else if (top + control.height > start + view.listView.height - inset)
                            view.listView.contentY = Math.min(view.scroll.maximumY, top + control.height - view.listView.height + inset);
                    }
                }
                onGeometryChanged: view.arrangeGroups()
                onAnimatingChanged: {
                    view.arrangeGroups();
                    if (!animating && view.shown)
                        thaw.start();
                }
                Component.onCompleted: {
                    toggleControl.Keys.forwardTo = [view];
                    clearControl.Keys.forwardTo = [view];
                }
            }
        }
        Component {
            id: cardClips
            Item {
                width: parent ? parent.width : 0
                clip: true
            }
        }
    }

    component ListedCard: NotificationCard {
        id: card
        property Content listOwner: null
        property bool entering: false
        property bool swipingAway: false
        property bool menuFromEntry: false
        property real listY: y
        readonly property var sourceGroup: listOwner?.slots.find(slot => slot.key === entry.key)?.group || null
        readonly property bool selected: listOwner?.focusedKey === entry.key
        readonly property bool focusWithin: activeFocus || dismissControl.activeFocus || expandControl.activeFocus || actionRow.children.some(item => item.activeFocus) || menuOpen
        readonly property bool keyboardFocused: selected && focusWithin && listOwner?.keyboardInput === true && listOwner?.surfaceActive === true
        readonly property bool keyboardDismissedVisible: focusWithin && listOwner?.keyboardInput === true && listOwner?.keyboardNavigated === true
        readonly property bool dismissPressed: listOwner?.pointerPressTarget === dismissControl
        readonly property bool stackDismissSuppressed: !!sourceGroup && sourceGroup.hasStack && (!sourceGroup.expanded || sourceGroup.animating) && sourceGroup.slots[0]?.card === card
        readonly property bool dismissedVisible: !stackDismissSuppressed && listOwner?.surfaceActive === true && (hovered || keyboardDismissedVisible || dismissPressed)
        readonly property real dismissAmount: stackDismissSuppressed || !listOwner?.surfaceActive ? 0 : keyboardDismissedVisible || dismissPressed ? 1 : pointerMotion.hoverAmount
        readonly property string timeLabel: Rules.receivedTime(new Date(entry.received), listOwner?.now || new Date())
        readonly property real reservedTimeWidth: Math.max(timeMetrics.advanceWidth, ...["88:88", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].concat(["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].map(month => "28 " + month)).map(text => laneMetrics.advanceWidth(text)))
        sizeBoost: listOwner?.s || 1
        frameDevicePixelRatio: listOwner?.frameDevicePixelRatio || 0
        frameOrigin: Qt.point(listOwner?.x || 0, (listOwner?.y || 0) + listY - (listOwner?.listView.contentY || 0))
        frameAlignmentMoving: listOwner?.frameAlignmentMoving || false
        animationsEnabled: listOwner?.animationsEnabled !== false
        interactive: !swipingAway
        transform: Translate {
            x: card.listOwner?.clearOffsetFor(card) || 0
        }
        disclosureOnClick: !!sourceGroup && !sourceGroup.expanded && sourceGroup.slots.length > 1
        popupHost: listOwner?.popupHost || card
        resolveIcon: listOwner?.resolveIcon || (name => name)
        electronApps: listOwner?.controller?.electronApps || []
        dismissOnClick: listOwner?.controller?.retainActions !== true
        frozen: listOwner?.frozen || false
        showDismiss: dismissedVisible || dismissAmount > 0
        trailingLaneWidth: Math.max(35.2 * sizeBoost, reservedTimeWidth)
        opacity: entering && listOwner ? listOwner.entranceAmount : 1
        Accessible.name: [entry.appName || "", summary].filter(Boolean).join(". ")
        Accessible.description: [body, "received " + timeLabel, listOwner?.missedKeys.includes(entry.key) ? "Missed" : "", disclosureOnClick ? "Enter to expand source" : hasDefault ? "Enter to open" : "Enter to dismiss"].filter(Boolean).join(". ")
        onDisclosureRequested: listOwner.toggleSource(sourceGroup.sourceKey)
        onSwipeCommitted: swipingAway = true
        onDismissed: {
            if (swipingAway && animationsEnabled) {
                exitSlide.to = Math.max(swipeOffset, width + (listOwner?.swipeRunway || 0) + (listOwner?.frameClearance || 0));
                exitSlide.start();
            } else {
                listOwner.dismiss(entry.key);
            }
        }
        NumberAnimation {
            id: exitSlide
            target: card
            property: "swipeOffset"
            duration: Style.notificationExitDuration
            easing.type: Easing.OutCubic
            onFinished: card.listOwner?.dismiss(card.entry.key)
        }
        onAnimationsEnabledChanged: if (!animationsEnabled && exitSlide.running) {
            exitSlide.stop();
            listOwner?.dismiss(entry.key);
        }
        onInvoked: identifier => listOwner.invoke(entry.key, identifier)
        onBodyExpandedChanged: listOwner?.scheduleLayout()
        onBodyAnimatingChanged: {
            if (bodyAnimating && (canExpandBody || bodyDisclosureActive) && listOwner) {
                const slot = listOwner.slots.find(value => value.card === card);
                if (slot)
                    slot.bodyAnimating = true;
            }
            listOwner?.scheduleLayout();
        }
        onNaturalHeightChanged: listOwner?.scheduleLayout()
        onActiveFocusChanged: if (activeFocus && listOwner)
            listOwner.focusedKey = entry.key
        Keys.forwardTo: listOwner ? [listOwner] : []
        onMenuOpenChanged: if (!menuOpen && menuFromEntry) {
            menuFromEntry = false;
            listOwner?.requestFocusReturn(card);
        }
        PointerMotion {
            id: pointerMotion
            hovered: card.hovered && card.listOwner?.surfaceActive === true
            interactive: card.listOwner?.surfaceActive || false
            animationsEnabled: card.animationsEnabled
        }
        Binding {
            target: card.dismissControl
            property: "opacity"
            value: card.dismissAmount
        }
        Binding {
            target: card.dismissControl
            property: "enabled"
            value: card.interactive && !card.stackDismissSuppressed
        }
        PopupFocusRing {
            parent: card.paintedItem
            targetRadius: 22 * card.sizeBoost
            inset: true
            active: card.keyboardFocused
        }
        Rectangle {
            parent: card.paintedItem
            x: (13.2 + 24.2) * card.sizeBoost - width / 2
            y: 9.9 * card.sizeBoost - height / 2
            width: 5 * card.sizeBoost
            height: width
            radius: width / 2
            color: PopupStyle.attention
            visible: card.listOwner?.missedKeys.includes(card.entry.key) || false
        }
        TextMetrics {
            id: timeMetrics
            font.family: card.messageFont.family
            font.pixelSize: Style.quietSize
            text: card.timeLabel
        }
        FontMetrics {
            id: laneMetrics
            font: timeMetrics.font
        }
        trailingComponent: Text {
            objectName: "notificationReceivedTime"
            text: card.timeLabel
            horizontalAlignment: Text.AlignRight
            width: card.trailingLaneWidth
            color: PopupStyle.secondary
            font: timeMetrics.font
            opacity: card.stackDismissSuppressed ? 0 : 1 - card.dismissAmount
        }
        Image {
            visible: false
            source: card.readOnly ? card.entry.image || "" : ""
            onStatusChanged: if (status === Image.Error && card.readOnly) {
                card.listOwner.failedImages = card.listOwner.failedImages.concat([card.entry.image]);
                card.entry = Object.assign({}, card.entry, {
                    image: ""
                });
            }
        }
    }
}
