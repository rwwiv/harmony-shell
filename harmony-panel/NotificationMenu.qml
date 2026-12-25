pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import QtQuick.Controls.Basic as Controls
import Quickshell
import "components"
import "components/PanelStyle.js" as Style
import "Notifications.js" as Rules
import "NotificationFrame.js" as Frame

FocusScope {
    id: view

    required property var controller
    property var adwaita: null
    readonly property int frameContentPadding: adwaita ? 18 : Style.outerInset
    readonly property color foreground: adwaita?.foreground ?? PopupStyle.foreground
    readonly property color secondary: adwaita?.secondary ?? PopupStyle.secondary
    readonly property color errorColor: adwaita?.error ?? PopupStyle.error
    readonly property color separator: adwaita ? adwaita.ink(adwaita.light ? 0.16 : 0.13) : PopupStyle.popupEdge
    property var dnd: null
    property bool groupSources: true
    property bool animationsEnabled: true
    property real maximumHeight: Infinity
    property Item popupHost: Controls.Overlay.overlay
    readonly property real popupRadius: 0
    // Match the 32px first row in Controls without clipping the 44px hit target.
    readonly property real frameTopPadding: adwaita ? frameContentPadding : Style.outerInset - (Style.popupSwitchTarget - Style.popupTrailingActionWidth) / 2
    readonly property real frameBottomPadding: adwaita ? frameContentPadding : notificationCount ? Style.popupFooterInset : Style.outerInset
    readonly property Item dropdownSurface: slots.find(slot => slot.card?.menuOpen)?.card.dropdownSurface || null
    readonly property string bellArtwork: "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><g fill="none" stroke="' + empty.artworkInk + '" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="M10.268 21a2 2 0 0 0 3.464 0"/><path d="M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8c0 4.499-1.411 5.956-2.738 7.326"/></g></svg>')
    property real clearAmount: 1
    readonly property int clearDuration: clearEntryDuration + Math.max(0, clearTargets.length - 1) * clearEntryDelay
    readonly property int clearEntryDelay: 55
    readonly property int clearEntryDuration: 320
    property Item clearOrigin: null
    readonly property real clearSlideDistance: width + 2 * frameClearance
    property string clearSourceKey: ""
    property var clearTargets: []
    readonly property bool clearing: transaction.active
    property bool confirming: false
    readonly property alias edgeFade: fade
    property real entranceAmount: 1
    readonly property real entriesHeight: groupSources ? groups.reduce((sum, group, index) => sum + group.height + groupGap(index), 0)
        : slots.reduce((sum, slot, index) => sum + slot.height + (index ? cardSpacing : 0), 0)
    property var failedImages: []
    property int focusRevision: 0
    readonly property var focusedCard: slots.find(slot => slot.key === focusedKey)?.card || null
    property var focusedKey: null
    readonly property alias footerCommand: clearTrigger
    readonly property real adwaitaFooterDividerGap: 12
    readonly property real footerSpacing: adwaita ? adwaitaFooterDividerGap + 5 : groupSources ? Style.spaceGroup : Style.spaceRelated
    readonly property bool frameAlignmentMoving: list.moving || scrollController.active || scrollController.momentumActive || scrollController.wheelAnimation.running || groups.some(group => group.animating) || slots.some(slot => slot.card?.bodyAnimating)
    readonly property real frameClearance: frameDevicePixelRatio > 0 ? 1 / frameDevicePixelRatio : 0
    readonly property real frameDevicePixelRatio: Screen.devicePixelRatio
    readonly property bool frozen: clearing || (inputPress.active && !!pointerPressTarget) || groups.some(group => group.animating || (surfaceActive && group.hovered) || group.pressing) || slots.some(slot => slot.card && ((surfaceActive && slot.card.hovered) || slot.card.pressing || slot.card.swipingAway || slot.card.menuOpen || slot.card.bodyAnimating || slot.bodyAnimating))
    readonly property bool groupClearArmed: clearSourceKey !== "" && !confirming
    readonly property real groupSpacing: adwaita ? 12 : Style.popupTaskSpacing
    readonly property real cardSpacing: adwaita ? 12 : Style.spaceRelated
    property var groups: []
    property bool keyboardInput: false
    property bool keyboardNavigated: false
    readonly property real listTop: header.height + (adwaita ? 12 : Style.spaceRelated)
    readonly property int notificationCount: slots.filter(slot => slot.card).length
    readonly property alias listView: list
    property bool mapped: false
    property var submittedEntries: null
    readonly property bool historyReadyToMark: shown && visible && !controller.mapped && controller.current && !controller.errorText
        && (controller.entries.length ? list.height > 0 && controller.entries.every(entry => slots.some(slot => slot.card && slot.paintValue === entry))
                                      : empty.visible && height > empty.y)
    property var missedKeys: []
    property var now: new Date()
    property var pendingFocusReturn: null
    property Item pointerPressTarget: null
    property bool refreshing: false
    readonly property alias scroll: scrollController
    property bool shown: false
    property var slots: []
    property bool surfaceActive: Window.window?.active ?? false

    signal closeRequested

    implicitWidth: Style.contentWidth
    implicitHeight: Math.max(0, Math.min(maximumHeight, listTop + (slots.length
        ? list.height + footerSpacing + clearTrigger.height : controller.errorText ? 0 : empty.height)))

    function resolveSourceName(value) {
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
    function resolveIcon(name, desktopEntry) {
        if (name.startsWith("/") || name.includes(":"))
            return name;
        const icon = name ? Quickshell.iconPath(name, true) : "";
        const desktop = desktopEntry ? DesktopEntries.byId(desktopEntry.replace(/\.desktop$/, "")) : null;
        return icon || (desktop?.icon ? Quickshell.iconPath(desktop.icon, true) : "");
    }

    function groupGap(index) {
        if (!index)
            return 0;
        return adwaita && groups[index - 1]?.hasStack && !groups[index]?.hasStack ? 18 : groupSpacing;
    }
    function arrangeGroups() {
        let y = 0;
        for (let i = 0; i < groups.length; ++i) {
            const group = groups[i];
            y += groupGap(i);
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
                localY += slot.height + group.entrySpacing;
            }
            y += group.height;
        }
        const maximum = list.originY + Math.max(0, y - list.height);
        list.contentY = Math.max(list.originY, Math.min(list.contentY, maximum));
    }
    function beginClear(sourceKey = "") {
        if (!enabled || !controller.actionable)
            return;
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
    function canReturnFocus(request) {
        if (!request || !request.card || pendingFocusReturn !== request || request.revision !== focusRevision || !shown || confirming || focusedKey !== request.key || !entry(request.key) || !slots.some(slot => slot.card === request.card) || request.card.menuOpen)
            return false;
        const focused = view.Window.window?.activeFocusItem;
        return focused === request.card || focused === request.card.overflowControl || focused === list.currentItem;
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
    function cancelFocusReturn() {
        focusRevision++;
        pendingFocusReturn = null;
        focusReturn.stop();
    }
    function cardValue(value) {
        // A paint copy never retains native action objects; activation resolves fresh.
        return Object.assign({}, value, {
            members: value.members.length ? [true] : [],
            actions: value.actions,
            hints: value.members.length ? value.hints : {},
            image: !failedImages.includes(value.image) && (value.members.length || String(value.image || "").startsWith("file:")) ? value.image : ""
        });
    }
    function clearAll() {
        if (!enabled || !controller.actionable)
            return;
        const source = clearSourceKey;
        for (const slot of slots.slice())
            slot.card?.finishSwipe();
        transaction.capture(source);
        clearTargets = visibleClearTargets();
        scrollController.stop();
        if (animationsEnabled && clearTargets.length)
            clearMotion.start();
        else {
            clearAmount = 0;
            transaction.submit();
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
    function closeDropdown() {
        for (const slot of slots)
            slot.card?.closeDropdown();
    }
    function closed() {
        if (!shown)
            return;
        shown = false;
        submittedEntries = null;
        closeDropdown();
        // A committed swipe must outlive its slide, even on immediate teardown.
        for (const slot of slots.slice())
            slot.card?.finishSwipe();
        if (clearing) {
            clearMotion.stop();
            transaction.submit();
        }
        cancelFocusReturn();
        pointerRelease.stop();
        pointerPressTarget = null;
        thaw.stop();
        layout.stop();
        resetClear();
        scrollController.stop();
        focus = false;
        settleEntrance();
    }
    function commands() {
        if (!focusedCard)
            return [];
        const actions = focusedCard.readOnly ? [] : focusedCard.actionRow.children;
        return [focusedCard.expandControl].concat(actions).filter(item => item.visible && item.enabled && (item.objectName === "notificationExpand" || item.objectName === "notificationAction" || item.objectName === "notificationOverflow"));
    }
    function completeClear() {
        if (!shown)
            return;
        // Retire old cards/groups offscreen before resetting their position.
        refresh();
        resetClear();
        focusEntry(visibleSlots()[0]?.key ?? null);
    }
    function dismiss(value) {
        if (!enabled || !value)
            return;
        controller.dismissEntry(value, true);
        refresh();
    }
    function entry(key) {
        return controller.entries.find(value => value.key === key);
    }
    function focusEntry(key, keyboard = true) {
        cancelFocusReturn();
        keyboardInput = keyboard;
        focusedKey = key;
        const slot = visibleSlots().find(slot => slot.key === key);
        const card = slot?.card;
        if (!card) {
            const fallback = empty.visible ? empty : view;
            fallback.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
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
    function followPointer(position) {
        if (!shown || !surfaceActive || dropdownSurface || confirming || groupClearArmed || inputPress.active)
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
    function handleEscape() {
        if (!shown)
            return false;
        if (dropdownSurface)
            closeDropdown();
        else if (confirming || groupClearArmed)
            cancelClear();
        else if (!clearing)
            closeRequested();
        return true;
    }
    function handleKey(event) {
        if (!enabled) {
            event.accepted = true;
            return;
        }
        cancelFocusReturn();
        keyboardInput = true;
        keyboardNavigated = true;
        event.accepted = true;
        if (event.key === Qt.Key_Escape) {
            event.accepted = handleEscape();
            return;
        }
        if (!controller.actionable) {
            event.accepted = false;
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
        if (group?.hasStack && [Qt.Key_Left, Qt.Key_Right].includes(event.key)) {
            const expand = event.key === Qt.Key_Right;
            if (group.expanded !== expand && !event.isAutoRepeat)
                toggleSource(group.sourceKey);
            return;
        }
        if (!focusedCard?.activeFocus && !group?.toggleControl.activeFocus && !group?.clearControl.activeFocus && !focusedCard?.focusWithin) {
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
                dismiss(focusedCard?.entry);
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
                    invoke(focusedCard.entry);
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
    function invoke(value, identifier = "default") {
        if (!enabled || !value)
            return false;
        if (identifier === "default" && !(value.members.length && value.actions.some(action => action.identifier === "default")))
            return false;
        return controller.invokeEntry(value, identifier);
    }
    function measureDisclosure(slot) {
        const card = slot.card;
        if (!card.bodyAnimating && !slot.bodyAnimating && slot.expanded === card.bodyExpanded)
            return;
        // Wait for the Column's final polish before releasing the hold.
        if (!card.bodyAnimating && card.body) {
            const height = Math.max(44 * card.sizeBoost, card.nonBodyHeight() + card.bodyViewport.height);
            if (Math.abs(card.naturalHeight - height) >= 0.01)
                return;
        }
        slot.height = card.naturalHeight;
        slot.expanded = card.bodyExpanded;
        slot.bodyAnimating = card.bodyAnimating;
    }
    function reset(keyboard = false) {
        closed();
        // Closed content can still paint during the shared frame's exit.
        clearGroups();
        for (const slot of slots)
            retireSlot(slot);
        slots = [];
        list.contentY = list.originY;
        focusedKey = null;
        missedKeys = [];
        failedImages = [];
        mapped = false;
        now = new Date();
        keyboardInput = keyboard;
        keyboardNavigated = false;
        shown = true;
        refresh();
        focusEntry(focusedKey, keyboard);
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
        if (pointerContains(quiet, position))
            return quiet;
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
    function reconcileGroups(next, preserveOrder) {
        const definitions = Rules.sourceGroups(next.filter(slot => slot.card).map(slot => slot.card.entry));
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
                    entering: mapped && animationsEnabled && !definition.entries[0].wasDrawn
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
    function refresh(measureExpansion = false) {
        if (!shown || controller.loading || refreshing || clearing)
            return;
        if (!mapped)
            missedKeys = controller.entries.filter(value => value.missed && !value.transient).map(value => value.key);
        const focusTarget = view.Window.window?.activeFocusItem;
        const focusCard = focusedCard;
        refreshing = true;
        const old = slots.slice();
        const anchor = visibleSlots().find(slot => slot.y + slot.height > list.contentY - list.originY);
        const anchorOffset = anchor ? anchor.y - (list.contentY - list.originY) : 0;
        const away = list.contentY > list.originY + 0.5;
        let next = old.slice();
        const byKey = new Map(controller.entries.map(value => [value.key, value]));
        for (const slot of next) {
            const value = byKey.get(slot.key);
            if (!value && slot.card) {
                retireSlot(slot);
            } else if (value && slot.card) {
                if (!slot.card.swipingAway && slot.paintValue !== value) {
                    slot.paintValue = value;
                    slot.card.entry = cardValue(value);
                }
                if (measureExpansion)
                    measureDisclosure(slot);
                if (!frozen)
                    slot.height = slot.card.naturalHeight;
            }
        }
        if (!frozen) {
            next = next.filter(slot => slot.card);
            const existing = new Set(next.map(slot => slot.key));
            for (const value of controller.entries) {
                if (!existing.has(value.key)) {
                    const card = cards.createObject(list.contentItem, {
                        entry: cardValue(value),
                        entering: mapped && animationsEnabled && !value.wasDrawn
                    }) as NotificationCard;
                    if (!card) {
                        console.error("harmony-panel notifications: list card creation failed", value.key);
                        continue;
                    }
                    next.push({
                        key: value.key,
                        paintValue: value,
                        card: card,
                        height: card.naturalHeight,
                        expanded: card.bodyExpanded,
                        bodyAnimating: card.bodyAnimating,
                        y: 0
                    });
                }
            }
            next.sort((a, b) => byKey.get(b.key).received - byKey.get(a.key).received || Number(b.key) - Number(a.key));
        }
        let y = 0;
        for (const slot of next) {
            slot.y = y;
            if (slot.card) {
                slot.card.y = y;
                slot.card.listY = y;
                slot.card.heldHeight = slot.height;
            }
            y += slot.height + cardSpacing;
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
            if (!confirming && !groupClearArmed && (previousIndex >= 0 || focusTarget === empty || focusTarget === view || focusTarget === list.currentItem || (!old.length && !ownsFocus(view, focusTarget))))
                focusEntry(focusedKey, keyboardInput);
        }
        if (!entrance.running && next.some(slot => slot.card?.entering)) {
            entranceAmount = 0;
            entrance.start();
        }
        refreshing = false;
        if ((confirming || groupClearArmed) && (!clearOrigin || !clearOrigin.visible))
            cancelClear(false);
        if ((confirming || groupClearArmed) && clearOrigin && focusTarget === clearOrigin && clearOrigin.visible && view.Window.window?.activeFocusItem === list.currentItem)
            clearOrigin.forceActiveFocus(keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason);
        // ListView's sizing delegates are not keyboard stops. Rebuilding its
        // model must not replace the focus of a surviving card or command.
        if (!confirming && focusCard && focusedKey === focusCard.entry.key && slots.some(slot => slot.card === focusCard) && !focusCard.menuOpen && ownsFocus(focusCard, focusTarget) && focusTarget.visible && focusTarget.enabled && view.Window.window?.activeFocusItem === list.currentItem)
            focusTarget.forceActiveFocus(keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason);
    }
    function requestFocusReturn(card) {
        if (!shown)
            return;
        pendingFocusReturn = {
            key: card.entry.key,
            card: card,
            revision: focusRevision
        };
        focusReturn.restart();
    }
    function resetClear() {
        transaction.reset();
        clearTargets = [];
        confirming = false;
        clearOrigin = null;
        clearSourceKey = "";
        clearAmount = 1;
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
    function scheduleLayout() {
        if (shown)
            layout.start();
    }
    function tab(backwards) {
        const group = slots.find(slot => slot.key === focusedKey)?.group;
        const stops = [quiet, focusedCard || empty].concat(commands(), group ? [group.toggleControl, group.clearControl] : [], slots.some(slot => slot.card) ? [clearTrigger] : []).filter(item => item.visible && item.enabled);
        if (!stops.length)
            return;
        const index = stops.findIndex(item => item.activeFocus);
        const next = index < 0 ? (backwards ? stops.length - 1 : 0) : (index + (backwards ? -1 : 1) + stops.length) % stops.length;
        stops[next].forceActiveFocus(Qt.TabFocusReason);
    }
    function settleEntrance() {
        entrance.stop();
        entranceAmount = 1;
        for (const group of groups)
            group.entering = false;
        for (const slot of slots) {
            if (slot.card)
                slot.card.entering = false;
        }
    }
    function toggleSource(key) {
        if (!enabled)
            return;
        const group = groups.find(value => value.sourceKey === key);
        if (!group?.hasStack)
            return;
        cancelFocusReturn();
        scrollController.stop();
        for (const slot of group.slots)
            slot.card?.closeDropdown();
        const target = !group.expanded;
        if (!target && group.slots.some(slot => slot.key === focusedKey))
            focusedKey = group.slots[0]?.key ?? null;
        group.setExpanded(target);
        arrangeGroups();
        focusEntry(group.slots[0]?.key ?? null, keyboardInput);
    }
    function visibleClearTargets() {
        const targets = [];
        for (const slot of visibleSlots()) {
            if (!transaction.includes(slot.key))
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
    function visibleSlots() {
        return slots.filter(slot => slot.card && (!groupSources || !slot.group || slot.group.expanded || slot.group.slots[0] === slot));
    }

    Keys.priority: Keys.BeforeItem
    enabled: shown && !clearing

    Keys.onPressed: event => handleKey(event)
    Component.onDestruction: closed()
    onHistoryReadyToMarkChanged: {
        if (historyReadyToMark)
            view.Window.window?.update();
        else
            submittedEntries = null;
    }
    onAnimationsEnabledChanged: if (!animationsEnabled) {
        if (clearing) {
            clearMotion.stop();
            clearAmount = 0;
            transaction.submit();
        }
        settleEntrance();
    }
    onFrozenChanged: if (shown && !frozen)
        thaw.start()
    onAdwaitaChanged: if (shown) scheduleLayout()
    onGroupSourcesChanged: if (shown) {
        scrollController.stop();
        clearGroups();
        refresh();
    }

    Item {
        id: pointerInputObserver

        anchors.fill: parent
        // Visit this passive observer before a child control accepts the
        // press. It never accepts the event or changes the clicked target.
        z: 1

        PointHandler {
            id: inputPress

            acceptedButtons: Qt.LeftButton | Qt.RightButton
            target: null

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
        enabled: view.shown
        resolveTarget: point => null
        scope: view
        suspended: !view.surfaceActive || !!view.dropdownSurface || inputPress.active

        onMoved: position => view.followPointer(view.mapFromGlobal(position.x, position.y))
    }
    MouseArea {
        acceptedButtons: Qt.AllButtons
        enabled: view.confirming || view.groupClearArmed
        anchors.fill: parent
        // The first press elsewhere cancels only, never dismisses a card
        // or invokes an action underneath the inline confirmation.
        z: 2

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
        model: view.commands().concat([quiet, clearTrigger])

        delegate: QtObject {
            required property Item modelData

            Component.onCompleted: modelData.Keys.forwardTo = [view]
        }
    }
    Connections {
        function syncEntries() {
            if (!view.shown || view.controller.loading)
                return;
            if (view.clearing)
                transaction.reconcile();
            else
                view.refresh();
        }
        function onEntriesChanged() { syncEntries(); }
        function onLoadingChanged() { syncEntries(); }
        function onActionableChanged() {
            if (view.shown && !view.controller.actionable) {
                view.closeDropdown();
                view.cancelClear(false);
            }
        }
        function onInvoked() {
            if (view.shown)
                view.closeRequested();
        }

        target: view.controller
    }
    Connections {
        target: view.shown && !view.controller.mapped ? view.Window.window : null

        function onAfterAnimating() {
            view.submittedEntries = view.historyReadyToMark ? view.controller.entries : null;
        }
        function onFrameSwapped() {
            // An in-flight loading frame must not acknowledge a newer snapshot.
            if (!view.historyReadyToMark)
                return;
            if (view.submittedEntries !== view.controller.entries) {
                view.Window.window?.update();
                return;
            }
            view.mapped = true;
            view.controller.listMapped();
        }
    }
    Timer {
        id: thaw

        interval: 0
        objectName: "notificationListThaw"

        onTriggered: view.refresh()
    }
    Timer {
        id: layout

        interval: 0

        onTriggered: view.refresh(true)
    }
    Timer {
        id: focusReturn

        interval: 0
        objectName: "notificationListFocusReturn"

        onTriggered: view.returnEntryFocus()
    }
    Timer {
        id: pointerRelease

        interval: 0

        onTriggered: view.pointerPressTarget = null
    }
    NumberAnimation {
        id: entrance

        duration: Style.popupMotionDuration
        easing.type: Easing.OutCubic
        property: "entranceAmount"
        target: view
        to: 1

        onFinished: view.settleEntrance()
    }
    ClearTransaction {
        id: transaction

        controller: view.controller

        onSettled: view.completeClear()
    }
    NumberAnimation {
        id: clearMotion

        duration: view.clearDuration
        easing.type: Easing.Linear
        from: 1
        property: "clearAmount"
        target: view
        to: 0

        onFinished: transaction.submit()
    }
    Column {
        id: header

        width: view.width

        Item {
            height: quiet.height + (view.adwaita ? 6 : 0)
            width: parent.width

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: quiet.verticalCenter
                color: view.foreground
                font.pixelSize: Style.primarySize
                text: qsTr("Do not disturb")
                font.family: PopupStyle.fontFamily
            }
            PopupSwitch {
                id: quiet
                adwaita: view.adwaita

                Accessible.name: qsTr("Do not disturb")
                anchors.right: parent.right
                anchors.rightMargin: view.adwaita ? 0 : -inkInsetEnd
                animationsEnabled: view.animationsEnabled
                objectName: "historyDnd"
                size: "compact"
                value: view.dnd?.loaded ? view.dnd.shown : null

                onClicked: view.dnd.setEnabled(!value)
            }
        }
        Text {
            color: view.errorColor
            font.pixelSize: Style.quietSize
            text: view.dnd?.errorText || view.dnd?.actionError || ""
            font.family: PopupStyle.fontFamily
            textFormat: Text.PlainText
            visible: text.length > 0
            width: parent.width
            wrapMode: Text.Wrap
        }
        Rectangle {
            color: view.separator
            height: 1
            width: parent.width
        }
        Text {
            color: view.errorColor
            font.pixelSize: Style.quietSize
            text: view.controller.errorText
            font.family: PopupStyle.fontFamily
            textFormat: Text.PlainText
            topPadding: Style.spaceRelated
            visible: text.length > 0
            width: parent.width
            wrapMode: Text.Wrap
        }
    }
    Item {
        id: viewport

        enabled: view.controller.actionable
        clip: true
        height: Frame.pixelExtent(list.height + 2 * view.frameClearance, view.frameDevicePixelRatio)
        layer.textureSize: view.frameDevicePixelRatio > 0 ? Qt.size(Math.round(width * view.frameDevicePixelRatio), Math.round(height * view.frameDevicePixelRatio)) : Qt.size(0, 0)
        visible: view.slots.length > 0
        width: Frame.pixelExtent(view.width + 2 * view.frameClearance, view.frameDevicePixelRatio)
        x: -view.frameClearance
        y: view.listTop - view.frameClearance

        ListView {
            id: list

            boundsBehavior: Flickable.StopAtBounds
            clip: false
            contentHeight: Math.max(0, view.entriesHeight)
            height: Math.max(0, Math.min(view.entriesHeight, view.maximumHeight - view.listTop - clearTrigger.height - view.footerSpacing))
            interactive: view.shown
            model: view.groupSources ? view.groups : view.slots
            spacing: view.groupSources ? 0 : view.cardSpacing
            width: view.width
            x: view.frameClearance
            y: view.frameClearance

            Controls.ScrollBar.vertical: PopupScrollIndicator {
                adwaita: view.adwaita
                anchors.bottom: undefined
                anchors.top: undefined
                height: list.height
                parent: viewport.parent
                view: list
                x: list.width + (Style.panelEdgeInset - width) / 2
                y: viewport.y + list.y
            }
            delegate: Item {
                required property var modelData
                required property int index

                height: modelData.height + (view.groupSources ? view.groupGap(index) : 0)
                width: list.width
            }

            PopupEdgeFade {
                id: fade

                effectTarget: viewport
                fadeSize: Style.scrollEdgeFadeSize
                boundSoftwareLayer: !!view.adwaita
                view: list
            }
            TouchpadScrollController {
                id: scrollController

                flickable: list
                verticalOnly: true
                wheelStep: 240
            }
        }
    }
    Rectangle {
        objectName: "notificationFooterDivider"
        width: view.width
        height: 1
        color: view.separator
        visible: clearTrigger.visible
        y: view.adwaita ? view.listTop + list.height + view.adwaitaFooterDividerGap : clearTrigger.y - view.footerSpacing / 2
    }
    Text {
        objectName: "notificationCount"
        font.family: PopupStyle.fontFamily
        anchors.verticalCenter: clearTrigger.verticalCenter
        width: Math.max(0, clearTrigger.x - Style.spaceRelated)
        visible: clearTrigger.visible
        opacity: clearTrigger.opacity
        text: view.notificationCount === 1 ? qsTr("1 notification") : qsTr("%1 notifications").arg(view.notificationCount)
        font.pixelSize: view.adwaita ? 12 : Style.quietSize
        color: view.secondary
        elide: Text.ElideRight
    }
    NotificationClearButton {
        id: clearTrigger
        adwaita: view.adwaita

        enabled: view.controller.actionable
        animationsEnabled: view.animationsEnabled
        armed: view.confirming
        background.objectName: "notificationClearSurface"
        flat: true
        font.pixelSize: view.adwaita ? 14 : Style.quietSize
        label.elide: Text.ElideRight
        label.wrapMode: Text.NoWrap
        leftPadding: view.adwaita ? 10 : Style.spaceRelated
        name: armed ? qsTr("Confirm clearing all notifications") : restText
        objectName: "notificationClearTrigger"
        opacity: view.clearSourceKey === "" ? view.clearAmount : 1
        restText: qsTr("Clear all")
        rightPadding: leftPadding
        tier: "quiet"
        visible: view.notificationCount > 0
        width: Math.min(view.width, Math.ceil(implicitWidth))
        x: view.width - width
        y: view.listTop + list.height + view.footerSpacing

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
        adwaita: view.adwaita

        embedded: true
        entry: ({
                summary: qsTr("No notifications"),
                members: [],
                actions: [],
                appIcon: view.bellArtwork
            })
        frameDevicePixelRatio: view.frameDevicePixelRatio
        frameOrigin: Qt.point(view.x + x, view.y + y)
        interactive: false
        objectName: "notificationListEmpty"
        trailingLaneWidth: 0
        visible: !view.clearing && !view.controller.loading && !view.controller.errorText
            && !view.controller.entries.length && !view.slots.some(slot => slot.card)
        width: Math.min(view.width, Math.ceil(readingLeft + emptyTitleMetrics.advanceWidth + readingRight))
        x: (view.width - width) / 2
        y: view.listTop
    }
    Component {
        id: cards

        ListedCard {
        }
    }
    Component {
        id: sourceGroups

        NotificationSourceGroup {
            id: sourceGroup
            adwaita: view.adwaita

            animationsEnabled: view.animationsEnabled
            clearArmed: view.groupClearArmed && view.clearSourceKey === sourceKey
            headingOffset: expanded ? view.clearOffsetFor(firstCard) : 0
            frameClearance: view.frameClearance
            headingOpacity: entering ? view.entranceAmount : 1
            popupHost: view.popupHost
            width: view.width
            x: view.clearOffsetFor(sourceGroup)

            Component.onCompleted: {
                toggleControl.Keys.forwardTo = [view];
                clearControl.Keys.forwardTo = [view];
            }
            onAnimatingChanged: {
                view.arrangeGroups();
                if (!animating && view.shown)
                    thaw.start();
            }
            onClearCancelled: view.cancelClear(false)
            onClearRequested: {
                if (clearArmed)
                    view.clearAll();
                else
                    view.beginClear(sourceKey);
            }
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
            onToggled: view.toggleSource(sourceKey)
        }
    }
    Component {
        id: cardClips

        Item {
            clip: true
            width: parent ? parent.width : 0
        }
    }

    component ClearTransaction: Timer {
        property bool active: false
        property var batch: []
        required property var controller

        signal settled

        function capture(sourceKey) {
            batch = controller.entries.filter(value => !sourceKey || Rules.sourceKey(value) === sourceKey).map(value => controller.captureClear(value));
            active = true;
        }
        function includes(key) {
            return batch.some(target => target.entry.key === key);
        }
        function reconcile() {
            if (!running)
                return;
            batch = batch.filter(target => controller.clearPending(target));
            if (!batch.length) {
                reset();
                settled();
            }
        }
        function reset() {
            stop();
            batch = [];
            active = false;
        }
        function submit() {
            if (!active || running)
                return;
            // Only reconcile after dispatch: a dismissal can close synchronously.
            controller.dismissBatch(batch);
            start();
            reconcile();
        }

        interval: 2000

        onTriggered: {
            console.warn("harmony-panel notifications: clear acknowledgement timed out keys=" + batch.map(target => target.entry.key).join(","));
            reset();
            settled();
        }
    }
    component ListedCard: NotificationCard {
        id: card

        readonly property real dismissAmount: stackDismissSuppressed || !listOwner?.surfaceActive ? 0 : keyboardDismissedVisible || dismissPressed ? 1 : pointerMotion.hoverAmount
        readonly property bool dismissPressed: listOwner?.pointerPressTarget === dismissControl
        readonly property bool dismissedVisible: !stackDismissSuppressed && listOwner?.surfaceActive === true && (hovered || keyboardDismissedVisible || dismissPressed)
        property bool entering: false
        readonly property bool focusWithin: activeFocus || dismissControl.activeFocus || expandControl.activeFocus || actionRow.children.some(item => item.activeFocus) || menuOpen
        readonly property bool keyboardDismissedVisible: focusWithin && listOwner?.keyboardInput === true && listOwner?.keyboardNavigated === true
        readonly property bool keyboardFocused: selected && focusWithin && listOwner?.keyboardInput === true && listOwner?.surfaceActive === true
        readonly property var listOwner: view
        property real listY: y
        property bool menuFromEntry: false
        property var pendingSwipe: null
        readonly property real reservedTimeWidth: Math.max(timeMetrics.advanceWidth, ...["88:88", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].concat(["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].map(month => "28 " + month)).map(text => laneMetrics.advanceWidth(text)))
        readonly property bool selected: listOwner?.focusedKey === entry.key
        readonly property var sourceGroup: listOwner?.slots.find(slot => slot.key === entry.key)?.group || null
        readonly property bool joined: !!adwaita && !!sourceGroup && sourceGroup.hasStack && (sourceGroup.expanded || sourceGroup.animating)
        readonly property bool stackDismissSuppressed: !!sourceGroup && sourceGroup.hasStack && (!sourceGroup.expanded || sourceGroup.animating) && sourceGroup.slots[0]?.card === card
        property bool swipingAway: false
        readonly property string timeLabel: Rules.receivedTime(new Date(entry.received), listOwner?.now || new Date())

        function finishSwipe() {
            if (!pendingSwipe)
                return;
            const target = pendingSwipe;
            pendingSwipe = null;
            exitSlide.stop();
            listOwner.controller.dismissCaptured(target);
            swipingAway = false;
            swipeOffset = 0;
            listOwner.scheduleLayout();
        }

        Accessible.description: [body, "received " + timeLabel, listOwner?.missedKeys.includes(entry.key) ? "Missed" : "", !listOwner?.controller.actionable ? "" : disclosureOnClick ? "Enter to expand source" : hasDefault ? "Enter to open" : dismissOnClick ? "Enter to dismiss" : "Delete to dismiss"].filter(Boolean).join(". ")
        Accessible.name: [entry.appName || "", summary].filter(Boolean).join(". ")
        Keys.forwardTo: listOwner ? [listOwner] : []
        animationsEnabled: listOwner?.animationsEnabled !== false
        disclosureOnClick: !!sourceGroup && !sourceGroup.expanded && sourceGroup.slots.length > 1
        dismissOnClick: false
        electronApps: listOwner?.controller?.electronApps || []
        embedded: true
        adwaita: view.adwaita
        historyCard: !!adwaita
        roundHistoryTop: !sourceGroup || !joined || sourceGroup.slots[0]?.card === card
        roundHistoryBottom: !sourceGroup || !joined || sourceGroup.slots[sourceGroup.slots.length - 1]?.card === card
        frameAlignmentMoving: listOwner?.frameAlignmentMoving || false
        frameDevicePixelRatio: listOwner?.frameDevicePixelRatio || 0
        frameOrigin: Qt.point(view.x, view.y + view.listTop + listY - view.listView.contentY)
        frozen: listOwner?.frozen || false
        interactive: !swipingAway
        opacity: entering && listOwner ? listOwner.entranceAmount : 1
        popupHost: listOwner?.popupHost || card
        resolveIcon: listOwner?.resolveIcon || (name => name)
        showDismiss: dismissedVisible || dismissAmount > 0
        trailingLaneWidth: Math.max(35.2 * sizeBoost, reservedTimeWidth)
        width: view.width

        trailingComponent: Text {
            color: view.secondary
            font: timeMetrics.font
            horizontalAlignment: Text.AlignRight
            objectName: "notificationReceivedTime"
            opacity: 1 - card.dismissAmount
            text: card.timeLabel
            width: card.trailingLaneWidth
        }
        transform: Translate {
            x: card.listOwner?.clearOffsetFor(card) || 0
        }

        onActiveFocusChanged: if (activeFocus && listOwner)
            listOwner.focusedKey = entry.key
        onAnimationsEnabledChanged: if (!animationsEnabled && exitSlide.running) {
            finishSwipe();
        }
        onBodyAnimatingChanged: {
            if (bodyAnimating && (canExpandBody || bodyDisclosureActive) && listOwner) {
                const slot = listOwner.slots.find(value => value.card === card);
                if (slot)
                    slot.bodyAnimating = true;
            }
            listOwner?.scheduleLayout();
        }
        onBodyExpandedChanged: listOwner?.scheduleLayout()
        onDisclosureRequested: listOwner.toggleSource(sourceGroup.sourceKey)
        onDismissed: {
            if (swipingAway && animationsEnabled) {
                exitSlide.to = Math.max(swipeOffset, width + view.frameClearance);
                exitSlide.start();
            } else if (swipingAway) {
                finishSwipe();
            } else {
                listOwner.dismiss(entry);
            }
        }
        onInvoked: identifier => listOwner.invoke(entry, identifier)
        onMenuOpenChanged: if (!menuOpen && menuFromEntry) {
            menuFromEntry = false;
            listOwner?.requestFocusReturn(card);
        }
        onNaturalHeightChanged: listOwner?.scheduleLayout()
        onSwipeCommitted: {
            if (listOwner.enabled && listOwner.controller.actionable) {
                pendingSwipe = listOwner.controller.captureClear(entry);
                swipingAway = true;
            }
        }

        NumberAnimation {
            id: exitSlide

            duration: Style.notificationExitDuration
            easing.type: Easing.OutCubic
            property: "swipeOffset"
            target: card

            onFinished: card.finishSwipe()
        }
        PointerMotion {
            id: pointerMotion

            animationsEnabled: card.animationsEnabled
            hovered: card.hovered && card.listOwner?.surfaceActive === true
            interactive: card.listOwner?.surfaceActive || false
        }
        Binding {
            property: "opacity"
            target: card.dismissControl
            value: card.dismissAmount
        }
        Binding {
            property: "enabled"
            target: card.dismissControl
            value: card.interactive && !card.stackDismissSuppressed
        }
        PopupFocusRing {
            active: card.keyboardFocused
            inset: true
            parent: card.paintedItem
            targetRadius: card.frameRadius
            ringColor: view.adwaita?.focus ?? PopupStyle.focusRingColor
        }
        Rectangle {
            color: PopupStyle.attention
            height: width
            parent: card.paintedItem
            radius: width / 2
            visible: card.listOwner?.missedKeys.includes(card.entry.key) || false
            width: 5 * card.sizeBoost
            x: (13.2 + 24.2) * card.sizeBoost - width / 2
            y: 9.9 * card.sizeBoost - height / 2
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
        Image {
            source: card.readOnly ? card.entry.image || "" : ""
            visible: false

            onStatusChanged: if (status === Image.Error && card.readOnly) {
                card.listOwner.failedImages = card.listOwner.failedImages.concat([card.entry.image]);
                card.entry = Object.assign({}, card.entry, {
                    image: ""
                });
            }
        }
    }
}
