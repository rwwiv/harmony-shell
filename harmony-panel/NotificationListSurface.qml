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
    readonly property bool popupOwnsFocus: coordinator.owner !== null && coordinator.owner !== undefined
    readonly property var controller: services.notificationState
    readonly property var window: hosts.instances.find(host => host.screen === targetScreen) || null
    Component.onCompleted: coordinator.notificationList = root
    Component.onDestruction: {
        close();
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
        close();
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
    function close() {
        if (window)
            window.viewContent.close();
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
                root.close();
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
        screen: modelData
        visible: root.shown && root.targetScreen === screen
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: modelData ? modelData.width : 1
        implicitHeight: modelData ? modelData.height : 1
        WlrLayershell.namespace: "harmony-notification-list"
        WlrLayershell.layer: popupAbove ? WlrLayer.Top : WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible && content.mapped ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        anchors {
            top: true
            bottom: true
            right: true
        }
        mask: Region {
            item: content.shown ? content.inputRegion : null
            Region {
                item: content.menuSurface
            }
        }
        Content {
            id: content
            controller: root.controller
            animationsEnabled: root.animationsEnabled
            sizeBoost: Placement.sizeBoost(host.devicePixelRatio, Style.osdReferenceScale, Style.osdMaxSizeBoost)
            frameDevicePixelRatio: host.devicePixelRatio
            focusFollowsPointer: root.services.settings?.snapshot?.interaction?.focusFollowsPointer === true
            groupSources: root.services.settings?.snapshot?.appearance?.notificationGrouping !== false
            // The edge-fade texture must not acquire a second fractional translation.
            x: Frame.pixelPosition(host.width - width - Style.panelEdgeInset - Style.notificationExtraInset, host.devicePixelRatio)
            y: Frame.pixelPosition((host.panel ? host.panel.popup.reservedHeight + host.panel.popup.edgeOffset : Style.panelEdgeInset) + Style.notificationExtraInset, host.devicePixelRatio)
            height: Math.max(1, host.height - y - 8)
            popupHost: host.contentItem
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
            opened: host.visible && content.shown && !root.popupOwnsFocus
            ready: host.visible && content.mapped && !root.popupOwnsFocus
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
        readonly property real frameClearance: frameDevicePixelRatio > 0 ? 1 / frameDevicePixelRatio : 0
        readonly property bool frameAlignmentMoving: list.moving || scrollController.active || scrollController.momentumActive || scrollController.wheelAnimation.running || groups.some(group => group.animating) || slots.some(slot => slot.card?.bodyAnimating)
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
        property string clearSourceName: ""
        property Item clearOrigin: null
        readonly property var clearEntries: controller ? controller.entries.filter(value => !clearSourceKey || Rules.sourceKey(value) === clearSourceKey) : []
        property bool confirming: false
        property real keptHeight: 0
        property real confirmationPairY: 0
        property real confirmationPairX: 0
        readonly property string bellArtwork: "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><g fill="none" stroke="' + Style.foreground + '" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="M10.268 21a2 2 0 0 0 3.464 0"/><path d="M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8c0 4.499-1.411 5.956-2.738 7.326"/></g></svg>')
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
        readonly property real s: sizeBoost
        readonly property bool frozen: (inputPress.active && !!pointerPressTarget) || groups.some(group => group.animating || (surfaceActive && group.hovered) || group.pressing) || slots.some(slot => slot.card && ((surfaceActive && slot.card.hovered) || slot.card.pressing || slot.card.menuOpen || slot.card.bodyAnimating || slot.bodyAnimating))
        readonly property var focusedCard: slots.find(slot => slot.key === focusedKey)?.card || null
        readonly property var menuSurface: slots.find(slot => slot.card?.menuOpen)?.card.dropdownSurface || null
        readonly property alias listView: list
        readonly property alias edgeFade: fade
        readonly property alias scroll: scrollController
        readonly property alias footerCommand: clearTrigger
        readonly property alias cancelCommand: cancel
        readonly property alias confirmCommand: confirm
        readonly property alias inputRegion: inputRegion
        readonly property real groupSpacing: Style.popupTaskSpacing * s
        readonly property real footerSpacing: (groupSources ? Style.spaceGroup : Style.spaceRelated) * s
        readonly property real entriesHeight: groupSources ? Math.max(0, groups.reduce((sum, group) => sum + group.height + groupSpacing, -groupSpacing)) : slots.reduce((sum, slot) => sum + slot.height + 8 * s, -8 * s)
        readonly property real normalHeight: slots.length ? list.height + footerSpacing + clearTrigger.height : empty.height
        signal closeRequested
        width: 300 * s
        visible: shown
        enabled: shown
        onFrozenChanged: if (shown && !frozen)
            thaw.start()
        onConfirmingChanged: {
            replacement.restart();
            if (controller && mapped)
                controller.drawnIds = confirming ? [] : visibleSlots().map(slot => slot.key);
        }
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
            for (const group of groups)
                group.destroy();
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
                        slot.cardClip.width = group.body.width;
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
            for (const group of groups.filter(value => !arranged.includes(value)))
                group.destroy();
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
            controller.drawnIds = confirming ? [] : visibleSlots().map(slot => slot.key);
        }

        function open(keyboard = false) {
            close();
            now = new Date();
            keyboardInput = keyboard;
            keyboardNavigated = false;
            missedKeys = controller.entries.filter(entry => entry.missed && !entry.transient).map(entry => entry.key);
            initialKeys = controller.entries.map(entry => entry.key);
            entranceAmount = animationsEnabled ? 0 : 1;
            shown = true;
            refresh();
            focusedKey = slots[0]?.key ?? null;
        }
        function close() {
            cancelFocusReturn();
            pointerRelease.stop();
            pointerPressTarget = null;
            thaw.stop();
            layout.stop();
            shown = false;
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
            clearSourceName = "";
            clearOrigin = null;
            focus = false;
            entrance.stop();
            entranceAmount = 1;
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
                if (mapped && !confirming)
                    focusEntry(focusedKey, keyboardInput);
            }
            // Waiting for a layout freeze is not DND/fullscreen suppression.
            if (mapped) {
                for (const value of controller.entries) {
                    if (!initialKeys.includes(value.key))
                        value.missed = false;
                }
                controller.drawnIds = confirming ? [] : visibleSlots().map(slot => slot.key);
                if (next.some(slot => !old.some(previous => previous.key === slot.key)) && animationsEnabled && !entrance.running) {
                    entranceAmount = 0;
                    entrance.start();
                }
            }
            refreshing = false;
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
        function pointerTarget(position) {
            if (confirming)
                return [cancel, confirm].find(item => pointerContains(item, position)) || null;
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
            if (!focusFollowsPointer || !shown || !mapped || !surfaceActive || menuSurface || inputPress.active)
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
                dismiss(key);
                return;
            }
            if (controller.invokeEntry(value, identifier) && identifier === "default")
                closeRequested();
        }
        function beginClear(sourceKey = "") {
            clearSourceKey = sourceKey;
            const group = groups.find(value => value.sourceKey === sourceKey);
            clearSourceName = group?.sourceName || "";
            clearOrigin = group?.clearControl || clearTrigger;
            keptHeight = normalHeight;
            const oldTrigger = clearOrigin.mapToItem(view, 0, 0);
            const oldWidth = clearOrigin.width;
            const oldHeight = clearOrigin.height;
            for (const slot of slots)
                slot.card?.closeDropdown();
            scrollController.stop();
            confirming = true;
            confirmationPairY = 0;
            confirmationPairX = confirmation.readingLeft - Style.popupQuietFeedbackOutset;
            const verb = confirm.mapToItem(view, 0, 0);
            if (verb.x < oldTrigger.x + oldWidth && verb.x + confirm.width > oldTrigger.x && verb.y < oldTrigger.y + oldHeight && verb.y + confirm.height > oldTrigger.y) {
                // Prefer a small horizontal move over a tall empty confirmation.
                const left = oldTrigger.x - pair.width - 8 * s;
                if (left >= 8 * s)
                    confirmationPairX = Math.min(confirmationPairX, left);
                else
                    confirmationPairY = oldTrigger.y + oldHeight + 8 * s;
            }
            cancel.forceActiveFocus(keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason);
        }
        function cancelClear() {
            confirming = false;
            const target = clearOrigin?.visible ? clearOrigin : clearTrigger.visible ? clearTrigger : empty;
            target.forceActiveFocus(keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason);
            clearOrigin = null;
            clearSourceKey = "";
            clearSourceName = "";
        }
        function clearAll() {
            for (const value of clearEntries.slice()) {
                if (!controller.dismissEntry(value, true))
                    console.warn("harmony-panel notifications: clear failed key=" + value.key);
            }
            confirming = false;
            clearOrigin = null;
            clearSourceKey = "";
            clearSourceName = "";
            refresh();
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
                } else if (confirming)
                    cancelClear();
                else
                    closeRequested();
                return;
            }
            if (confirming) {
                if ([Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key))
                    (cancel.activeFocus ? confirm : cancel).forceActiveFocus(Qt.TabFocusReason);
                else
                    event.accepted = false;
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
                        view.cancelFocusReturn();
                        view.keyboardInput = false;
                        view.keyboardNavigated = false;
                        const focused = view.Window.window?.activeFocusItem;
                        if (focused && view.ownsFocus(view, focused) && "focusReason" in focused)
                            focused.focusReason = Qt.MouseFocusReason;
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
        Instantiator {
            model: view.commands().concat([clearTrigger, cancel, confirm])
            delegate: QtObject {
                required property Item modelData
                Component.onCompleted: modelData.Keys.forwardTo = [view]
            }
        }
        Connections {
            target: view.controller
            function onEntriesChanged() {
                view.refresh();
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
        onAnimationsEnabledChanged: if (!animationsEnabled) {
            entrance.stop();
            entranceAmount = 1;
        }
        Item {
            id: inputRegion
            x: (empty.visible ? empty.x : 0) - view.frameClearance
            y: -view.frameClearance
            width: (empty.visible ? empty.width : view.width) + 2 * view.frameClearance
            height: (view.confirming ? Math.max(view.keptHeight, confirmation.height) : view.normalHeight) + 2 * view.frameClearance
            MouseArea {
                anchors.fill: parent
                // The vacated entries/footer cannot click through a confirmation.
                enabled: view.confirming
            }
        }
        Item {
            id: viewport
            readonly property real sizeBoost: view.s
            // Leave one device pixel around the frame; the scrollbar stays outside.
            x: -view.frameClearance
            y: -view.frameClearance
            width: Frame.pixelExtent(view.width + 2 * view.frameClearance, view.frameDevicePixelRatio)
            height: Frame.pixelExtent(list.height + 2 * view.frameClearance, view.frameDevicePixelRatio)
            layer.textureSize: view.frameDevicePixelRatio > 0 ? Qt.size(Math.round(width * view.frameDevicePixelRatio), Math.round(height * view.frameDevicePixelRatio)) : Qt.size(0, 0)
            clip: true
            visible: !view.confirming && view.slots.length > 0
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
                interactive: view.shown && !view.confirming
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
                    speed: 3.5
                    wheelStep: 240
                    wheelAnimationDuration: 220
                    verticalOnly: true
                }
            }
        }
        PopupDetailCommand {
            id: clearTrigger
            objectName: "notificationClearTrigger"
            x: (view.width - width) / 2
            y: list.height + view.footerSpacing
            width: Math.min(view.width, Math.ceil(implicitWidth))
            visible: !view.confirming && view.slots.some(slot => slot.card)
            opacity: view.entranceAmount * replacement.amount
            text: qsTr("Clear all")
            flat: true
            tier: "quiet"
            font.pixelSize: Style.quietSize
            leftPadding: Style.spaceGroup
            rightPadding: leftPadding
            label.wrapMode: Text.NoWrap
            label.elide: Text.ElideRight
            animationsEnabled: view.animationsEnabled
            background: Rectangle {
                objectName: "notificationClearSurface"
                radius: height / 2
                color: clearTrigger.pointerMotion.mix(PopupStyle.osdSurface, PopupStyle.hoverFill, PopupStyle.buttonPressed)
                border.width: Style.osdBorderWidth
                border.color: PopupStyle.osdEdge
                PopupFocusRing {
                    active: clearTrigger.enabled && clearTrigger.visualFocus
                    inset: true
                    targetRadius: parent.radius
                }
            }
            onClicked: view.beginClear()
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
            visible: !view.confirming && !view.slots.some(slot => slot.card)
            sizeBoost: view.s
            frameDevicePixelRatio: view.frameDevicePixelRatio
            frameOrigin: Qt.point(view.x + x, view.y + y)
            interactive: false
            opacity: view.entranceAmount * replacement.amount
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
        NotificationCard {
            id: confirmation
            objectName: "notificationListConfirmation"
            visible: view.confirming
            sizeBoost: view.s
            frameDevicePixelRatio: view.frameDevicePixelRatio
            frameOrigin: Qt.point(view.x + x, view.y + y)
            interactive: false
            opacity: replacement.amount
            trailingLaneWidth: 0
            height: Math.max(naturalHeight, pair.y + pair.height + 8 * view.s)
            entry: ({
                    summary: view.clearSourceKey ? qsTr("Clear notifications from %1?").arg(view.clearSourceName) : qsTr("Clear all notifications?"),
                    body: view.clearEntries.some(value => value.members.length) ? qsTr("Also dismisses %1 that are still active.").arg(view.clearEntries.filter(value => value.members.length).length) : "",
                    members: [],
                    actions: [],
                    appIcon: view.bellArtwork
                })
            Row {
                id: pair
                objectName: "notificationClearPair"
                parent: confirmation.paintedItem
                x: view.confirmationPairX
                y: Math.max(confirmation.naturalHeight + 4 * view.s, view.confirmationPairY)
                spacing: 8 * view.s
                PopupDetailCommand {
                    id: cancel
                    objectName: "notificationClearCancel"
                    text: qsTr("Cancel")
                    flat: true
                    tier: "quiet"
                    leftPadding: Style.popupQuietFeedbackOutset
                    rightPadding: leftPadding
                    cornerScale: 1
                    label.wrapMode: Text.NoWrap
                    animationsEnabled: view.animationsEnabled
                    onClicked: view.cancelClear()
                }
                PopupDetailCommand {
                    id: confirm
                    objectName: "notificationClearConfirm"
                    text: view.clearSourceKey ? qsTr("Clear") : qsTr("Clear all")
                    tier: "direct"
                    cornerScale: 1
                    label.wrapMode: Text.NoWrap
                    animationsEnabled: view.animationsEnabled
                    onClicked: view.clearAll()
                }
            }
        }
        Component {
            id: cards
            ListedCard {}
        }
        Component {
            id: sourceGroups
            NotificationSourceGroup {
                width: view.width
                sizeBoost: view.s
                frameClearance: view.frameClearance
                popupHost: view.popupHost
                animationsEnabled: view.animationsEnabled
                headingOpacity: entering ? view.entranceAmount : 1
                onToggled: view.toggleSource(sourceKey)
                onClearRequested: view.beginClear(sourceKey)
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
                clip: true
            }
        }
    }

    component ListedCard: NotificationCard {
        id: card
        property Content listOwner: null
        property bool entering: false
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
        disclosureOnClick: !!sourceGroup && !sourceGroup.expanded && sourceGroup.slots.length > 1
        popupHost: listOwner?.popupHost || card
        resolveIcon: listOwner?.resolveIcon || (name => name)
        frozen: listOwner?.frozen || false
        showDismiss: dismissedVisible || dismissAmount > 0
        trailingLaneWidth: Math.max(35.2 * sizeBoost, reservedTimeWidth)
        opacity: entering && listOwner ? listOwner.entranceAmount : 1
        Accessible.name: [entry.appName || "", summary].filter(Boolean).join(". ")
        Accessible.description: [body, "received " + timeLabel, listOwner?.missedKeys.includes(entry.key) ? "Missed" : "", disclosureOnClick ? "Enter to expand source" : hasDefault ? "Enter to open" : "Enter to dismiss"].filter(Boolean).join(". ")
        onDisclosureRequested: listOwner.toggleSource(sourceGroup.sourceKey)
        onDismissed: listOwner.dismiss(entry.key)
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
            color: Style.secondary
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
