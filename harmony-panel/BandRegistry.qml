pragma ComponentBehavior: Bound
import QtQuick
import "Notifications.js" as Rules
import "components/PanelStyle.js" as Style

// A screen-local registry and news column. No platform or service is created here.
Item {
    id: root
    property var controller: null
    property var route: null
    property var screen: null
    property var screens: []
    property string focusedScreen: ""
    property real sizeBoost: 1
    property real frameDevicePixelRatio: 0
    property bool animationsEnabled: true
    property string dismissAnimation: "slide"
    property real edgeInset: Style.panelEdgeInset + Style.notificationExtraInset
    property bool captureActive: false
    property var fullscreen: null
    property real availableHeight: 640
    property Item popupHost: root
    property var resolveIcon: name => name
    property var invokeAction: (entry, identifier) => controller.invokeEntry(entry, identifier)
    property var slots: []
    property var exits: []
    property var knownKeys: []
    property var knownMembers: []
    property var shownKeys: []
    property bool updating: false
    property var relocatingKeys: []
    property bool frozen: false
    property real entranceAmount: 1
    readonly property bool selected: !!screen && !!route && route.notificationScreen === screen
    readonly property bool suppressed: captureActive || !!controller?.listOpen
    readonly property bool listed: controller?.listOpen === true
    readonly property var live: controller ? controller.entries.filter(entry => !entry.popupHidden && (entry.members.length || entry.recoveryPending)).concat(controller.restored ? [controller.restored] : []).sort((a, b) => b.received - a.received || Number(b.key) - Number(a.key)) : []
    readonly property var eligible: live.filter(entry => !Rules.held(entry, controller?.dndState?.enabled === true))
    readonly property var inputItems: suppressed || !selected ? [] : slots.filter(slot => slot.card && !slot.hidden).map(slot => slot.input)
    readonly property var drawnIds: suppressed || !selected ? [] : slots.filter(slot => slot.card && !slot.hidden).map(slot => slot.key)
    signal changed

    width: 300 * sizeBoost
    visible: selected && !suppressed
    implicitHeight: slots.reduce((height, slot) => Math.max(height, slot.y + slot.height), 0)
    height: implicitHeight
    onLiveChanged: refresh()
    onEligibleChanged: refresh()
    onSelectedChanged: {
        if (selected)
            relocatingKeys = (controller?.drawnIds || []).slice();
        refresh();
    }
    onSlotsChanged: updateFreeze()
    onCaptureActiveChanged: refresh()
    onSuppressedChanged: refresh()
    onListedChanged: {
        if (listed && selected) {
            controller.drawnIds = [];
            controller.frozen = false;
            controller.yielded = true;
        }
        refresh();
    }
    onAvailableHeightChanged: refresh()
    onSizeBoostChanged: refresh()
    onScreensChanged: refresh()
    onDrawnIdsChanged: publish()
    onFullscreenChanged: publish()
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onEntryEnded(key, expired) {
            const slot = root.slots.find(value => value.key === key);
            if (slot?.card) {
                slot.card.ended = true;
                slot.card.expired = expired;
            }
        }
    }
    onAnimationsEnabledChanged: if (!animationsEnabled) {
        entrance.stop();
        entranceAmount = 1;
        for (const slot of slots) {
            if (slot.card)
                slot.card.entering = false;
        }
        for (const card of exits.slice())
            card.finishExit();
    }

    function updateFreeze() {
        const value = slots.some(slot => slot.card && (slot.card.hovered || slot.card.pressing || slot.card.menuOpen || slot.card.bodyAnimating || slot.bodyAnimating));
        if (frozen !== value) {
            frozen = value;
            refresh();
        }
        publish();
    }
    function workspaceFullscreen(name, monitors, active, toplevels) {
        const monitor = monitors.find(value => value.name === name);
        const workspace = monitor?.activeWorkspace;
        if (!workspace || !workspace.lastIpcObject || workspace.lastIpcObject.id !== workspace.id)
            return null;
        if (workspace.hasFullscreen === true)
            return true;
        if (active?.monitor === monitor && active.wayland?.fullscreen === true)
            return true;
        if (toplevels.some(window => window.monitor === monitor && window.workspace === workspace && window.wayland?.fullscreen === true))
            return true;
        return typeof workspace.hasFullscreen === "boolean" ? false : null;
    }
    function publish() {
        if (!selected || !controller || listed)
            return;
        controller.drawnIds = drawnIds;
        controller.frozen = frozen;
        // Capture and history suppress the column; ordinary popups only cover it.
        controller.yielded = suppressed;
        controller.fullscreen = fullscreen;
    }
    function chooseScreen() {
        if (!route || !screens.length || listed)
            return;
        const arrivals = live.filter(entry => !knownKeys.includes(entry.key) || entry.members.some(member => !knownMembers.includes(member)));
        const removed = !screens.includes(route.notificationScreen);
        if (removed || arrivals.length) {
            const target = screens.find(value => value.name === focusedScreen) || screens[0];
            // Route before any screen admits newcomers or publishes drawn IDs.
            route.notificationScreen = target;
        }
        knownKeys = live.map(entry => entry.key);
        knownMembers = live.reduce((members, entry) => members.concat(entry.members), []);
    }
    function removeCard(slot, animate) {
        const card = slot.card;
        if (!card)
            return;
        // A snapshot contains no live notification/action authority.
        const amount = card.opacity;
        // An exit must not follow this burst's slide or a later burst's restart.
        const position = card.x;
        card.x = position;
        card.entering = false;
        card.snapshotPaint = true;
        card.freezeBodyDisclosure();
        card.bodyExpanded = card.bodyExpanded;
        card.expandedHeightLimit = card.expandedHeightLimit;
        card.closeDropdown();
        card.heldHeight = slot.height;
        card.frozen = true;
        card.entry = Object.assign({}, card.entry, {
            members: []
        });
        card.interactive = false;
        if (animate && animationsEnabled && !suppressed && !slot.hidden) {
            card.exiting = true;
            card.exitAmount = amount;
            card.slideExit = card.expired || (card.ended && dismissAnimation !== "fade");
            exits = exits.concat([card]);
            card.startExit();
        } else {
            card.visible = false;
            card.destroy();
        }
        slot.card = null;
    }
    function discardSlot(slot) {
        removeCard(slot, false);
        slot.input.destroy();
    }
    function createSlot(entry) {
        const value = cardValue(entry);
        const card = cardFactory.createObject(root, {
            entry: value,
            visible: false
        }) as LiveCard;
        const input = inputFactory.createObject(root) as Item;
        if (!card || !input) {
            console.error("harmony-panel notifications: card creation failed", entry.key);
            if (card)
                card.destroy();
            if (input)
                input.destroy();
            return null;
        }
        const slot = {
            key: entry.key,
            card: card,
            input: input,
            signature: JSON.stringify(value),
            y: 0,
            height: card.naturalHeight,
            naturalHeight: card.naturalHeight,
            expanded: card.bodyExpanded,
            bodyAnimating: card.bodyAnimating,
            hidden: false
        };
        card.entering = animationsEnabled && !entry.wasDrawn && !entry.lastGeneration && !shownKeys.includes(entry.key) && !relocatingKeys.includes(entry.key);
        return slot;
    }
    function cardValue(entry) {
        return {
            key: entry.key,
            appName: entry.appName,
            appIcon: entry.appIcon || "",
            desktopEntry: entry.desktopEntry || "",
            summary: entry.summary,
            body: entry.body,
            safeBody: entry.safeBody || "",
            plainBody: entry.plainBody || "",
            image: entry.image || "",
            urgency: entry.urgency,
            expireTimeout: entry.expireTimeout,
            count: entry.count,
            members: entry.members.length ? [true] : [],
            actions: (entry.actions || []).map(action => ({
                        identifier: action.identifier,
                        text: action.text
                    })),
            hints: entry.hints?.value !== undefined ? {
                value: entry.hints.value
            } : {}
        };
    }
    function refresh() {
        if (updating)
            return;
        updating = true;
        try {
            reconcileSlots();
        } finally {
            updating = false;
        }
    }
    function measureExpandedSlots(values) {
        let y = 0;
        for (const slot of values) {
            if (slot.card.bodyExpanded)
                slot.height = slot.card.heightForExpandedLimit(Math.max(44 * sizeBoost, availableHeight - y));
            y += slot.height + 8 * sizeBoost;
        }
    }
    function reconcileSlots() {
        chooseScreen();
        shownKeys = shownKeys.filter(key => live.some(entry => entry.key === key));
        if (!controller || !selected) {
            for (const slot of slots)
                discardSlot(slot);
            slots = [];
            for (const card of exits.slice())
                card.finishExit();
            updating = false;
            return;
        }
        const incumbentsKeys = slots.filter(slot => slot.card).map(slot => slot.key);
        let next = slots.slice();
        for (const slot of next) {
            const entry = eligible.find(value => value.key === slot.key);
            if (!entry && slot.card) {
                removeCard(slot, !suppressed);
            } else if (entry && slot.card) {
                const value = cardValue(entry);
                const signature = JSON.stringify(value);
                if (signature !== slot.signature) {
                    slot.signature = signature;
                    slot.card.entry = value;
                }
                if (!frozen)
                    slot.height = slot.card.naturalHeight;
            }
        }
        if (!frozen) {
            next = next.filter(slot => {
                if (slot.card)
                    return true;
                slot.input.destroy();
                return false;
            });
            if (!suppressed) {
                const incumbents = next.map(slot => eligible.find(entry => entry.key === slot.key)).filter(Boolean);
                // Measure newcomers before either count or height eviction. A card
                // that cannot fit alone must not displace any fitting incumbent.
                for (const entry of eligible) {
                    if (!next.some(slot => slot.key === entry.key)) {
                        const slot = createSlot(entry);
                        if (slot)
                            next.push(slot);
                    }
                }
                const fitting = eligible.filter(entry => next.some(slot => slot.key === entry.key && (incumbentsKeys.includes(slot.key) || slot.height <= availableHeight)));
                const admitted = Rules.overflow(fitting, 5, incumbents);
                next = next.filter(slot => {
                    if (admitted.some(entry => entry.key === slot.key))
                        return true;
                    discardSlot(slot);
                    return false;
                });
                next.sort((a, b) => eligible.findIndex(entry => entry.key === a.key) - eligible.findIndex(entry => entry.key === b.key));
            }
            // Admission changes each incumbent's remaining viewport. Measure at
            // its prospective position before stale bounds can cause eviction.
            measureExpandedSlots(next);
            // Space, like the five-card limit, never evicts a critical incumbent.
            while (next.reduce((sum, slot) => sum + slot.height, Math.max(0, next.length - 1) * 8 * sizeBoost) > availableHeight && next.length) {
                let index = -1;
                for (let i = next.length - 1; i >= 0; i--) {
                    if (next[i].card.entry.urgency !== 2) {
                        index = i;
                        break;
                    }
                }
                if (index < 0)
                    index = next.findIndex(slot => !incumbentsKeys.includes(slot.key));
                if (index < 0)
                    index = next.length - 1;
                discardSlot(next[index]);
                next.splice(index, 1);
                measureExpandedSlots(next);
            }
        }
        // Deliberate disclosure changes only incumbent geometry, never frozen
        // admission/order or another card's queued content resize.
        let y = 0;
        for (const slot of next) {
            slot.y = y;
            y += slot.height + 8 * sizeBoost;
        }
        for (let index = 0; index < next.length; index++) {
            const slot = next[index];
            slot.hidden = suppressed;
            slot.input.width = width;
            slot.input.height = slot.height + (index < next.length - 1 ? 8 * sizeBoost : 0);
            if (slot.card) {
                slot.card.y = slot.y;
                slot.card.heldHeight = slot.height;
                slot.card.visible = !slot.hidden;
                if (!slot.hidden && !shownKeys.includes(slot.key)) {
                    shownKeys = shownKeys.concat([slot.key]);
                    if (slot.card.entering && !entrance.running) {
                        entranceAmount = animationsEnabled ? 0 : 1;
                        if (animationsEnabled)
                            entrance.start();
                    }
                }
            }
            slot.input.y = slot.y + (slot.card?.frameOffset.y || 0);
            if (slot.card)
                slot.card.updateInputX();
            else
                slot.input.x = 0;
        }
        slots = next;
        updating = false;
        publish();
        changed();
    }
    NumberAnimation {
        id: entrance
        objectName: "notificationEntrance"
        target: root
        property: "entranceAmount"
        to: 1
        duration: Style.notificationEnterDuration
        easing.type: Easing.OutCubic
        onFinished: {
            for (const slot of root.slots) {
                if (slot.card)
                    slot.card.entering = false;
            }
        }
    }
    Component {
        id: inputFactory
        Item {}
    }
    Component {
        id: cardFactory
        LiveCard {}
    }
    component LiveCard: NotificationCard {
        id: card
        property bool entering: false
        property bool exiting: false
        property bool swipingAway: false
        property bool ended: false
        property bool expired: false
        property bool slideExit: false
        property real exitAmount: 1
        sizeBoost: root.sizeBoost
        expandedHeightLimit: Math.max(44 * sizeBoost, root.availableHeight - card.y)
        frameDevicePixelRatio: root.frameDevicePixelRatio
        frameAlignmentMoving: root.slots.some(slot => slot.card?.bodyAnimating)
        frameOrigin: Qt.point(root.x, root.y + y)
        resolveIcon: root.resolveIcon
        electronApps: root.controller.electronApps || []
        animationsEnabled: root.animationsEnabled
        popupHost: root.popupHost
        freezeZone: root.frozen
        frozen: root.frozen
        x: entering ? (root.width + root.edgeInset) * (1 - root.entranceAmount) : 0
        opacity: exiting ? exitAmount : 1
        visible: !root.suppressed && root.selected
        interactive: !exiting && !root.suppressed
        onDismissed: if (!exiting) {
            card.ended = true;
            if (root.controller.restored?.key === card.entry.key)
                root.controller.restored = null;
            else
                root.controller.dismissEntry(root.controller.entries.find(value => value.key === card.entry.key));
        }
        onInvoked: identifier => root.invokeAction(root.controller.entries.find(value => value.key === card.entry.key), identifier)
        onSwipeCommitted: swipingAway = true
        onPressingChanged: root.updateFreeze()
        onMenuOpenChanged: root.updateFreeze()
        onHoveredChanged: root.updateFreeze()
        onBodyExpandedChanged: layout.start()
        onBodyAnimatingChanged: {
            if (bodyAnimating && (canExpandBody || bodyDisclosureActive)) {
                const slot = root.slots.find(value => value.card === card);
                if (slot)
                    slot.bodyAnimating = true;
            }
            root.updateFreeze();
            layout.start();
        }
        onNaturalHeightChanged: layout.start()
        onSwipeOffsetChanged: updateInputX()
        onXChanged: updateInputX()
        onFrameOffsetChanged: updateInputX()
        function updateInputX() {
            const slot = root.slots.find(value => value.card === card);
            if (slot) {
                // Retain the resting hit area so a stationary pointer gets ScrollEnd.
                slot.input.x = card.x + card.frameOffset.x;
                slot.input.width = card.width + card.swipeOffset;
                slot.input.y = card.y + card.frameOffset.y;
            }
        }
        function startExit() {
            if (!slideExit)
                exitFade.start();
            if (slideExit || swipingAway) {
                exitSlide.to = Math.max(card.swipeOffset, card.width + root.edgeInset - card.x);
                exitSlide.start();
            }
        }
        function finishExit() {
            exitFade.stop();
            exitSlide.stop();
            card.visible = false;
            root.exits = root.exits.filter(value => value !== card);
            card.destroy();
        }
        NumberAnimation {
            id: exitFade
            objectName: "notificationExitFade"
            target: card
            property: "exitAmount"
            to: 0
            duration: Style.popupMotionDuration
            onFinished: card.finishExit()
        }
        NumberAnimation {
            id: exitSlide
            objectName: "notificationExitSlide"
            target: card
            property: "swipeOffset"
            duration: card.slideExit ? Style.notificationExitDuration : Style.popupMotionDuration
            easing.type: Easing.OutCubic
            onFinished: if (card.slideExit)
                card.finishExit()
        }
    }
    Timer {
        id: layout
        interval: 0
        onTriggered: {
            for (const slot of root.slots) {
                if (!slot.card)
                    continue;
                // Column may polish after motion stops, including opt-out snaps.
                // Keep the final tick held until natural and viewport heights agree.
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
            // Keep admission held until the final disclosure measurement, including
            // opt-out snaps whose Column geometry polishes after running changes.
            root.updateFreeze();
            root.refresh();
        }
    }
    Component.onDestruction: {
        if (selected && controller && !listed) {
            controller.drawnIds = [];
            controller.frozen = false;
            controller.yielded = false;
        }
    }
}
