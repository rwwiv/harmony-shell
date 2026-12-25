pragma ComponentBehavior: Bound
import QtQuick
import "components"
import "Notifications.js" as Rules
import "components/PanelStyle.js" as Style

// A screen-local registry and news column. No platform or service is created here.
Item {
    id: root
    property var controller: null
    property var adwaita: null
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
    required property real availableHeight
    // The host reserves this much paint space above the first card.
    property real upperClearance: Style.notificationExtraInset - 2
    property Item popupHost: root
    property var resolveIcon: name => name
    property var invokeAction: (entry, identifier) => controller.invokeEntry(entry, identifier)
    property var slots: []
    property int overflowCount: 0
    property var overflowKeys: []
    property real overflowTravel: 0
    property bool browsing: false
    property real browseHeight: 0
    property real peek: 0
    property var queuedKeys: []
    readonly property bool held: slots.some(slot => slot.card && (slot.card.pressing || slot.card.menuOpen || slot.card.bodyAnimating || slot.bodyAnimating))
    readonly property bool scrolling: scroll.active || scroll.momentumActive || scroll.wheelAnimation.running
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
    readonly property var live: controller ? controller.entries.filter(entry => !entry.popupHidden && entry.members.length).concat(controller.restored ? [controller.restored] : []).sort((a, b) => a.received - b.received || Number(a.key) - Number(b.key)) : []
    // The DND binding can change before the service retires held entries.
    readonly property var eligible: {
        const ready = live.filter(entry => !(controller?.catchUpEnabled && entry.quietArrival) && !Rules.held(entry, controller?.dndState?.enabled === true));
        // Priority chooses the next arrival, never the position of a drawn card.
        return ready.filter(entry => entry.urgency === 2).concat(ready.filter(entry => entry.urgency !== 2));
    }
    readonly property real gap: Style.spaceRelated * sizeBoost
    readonly property real upperBoundary: viewport.contentY - (animationsEnabled ? gap : 0)
    readonly property real revealBoundary: viewport.contentY + browseHeight + gap
    readonly property var displayed: suppressed || !selected ? [] : slots.filter(slot => slot.card && !slot.hidden
        && (!browsing || (slot.y + slot.height > upperBoundary && slot.y < revealBoundary)))
    readonly property var inputItems: displayed.map(slot => slot.input)
    // A peek at the edge is not a read receipt.
    readonly property var drawnIds: displayed.filter(slot => !browsing || slot.card?.height >= 44 * sizeBoost).map(slot => slot.key)
    signal changed
    signal historyRequested

    width: Style.notificationCardWidth * sizeBoost
    visible: selected && !suppressed
    readonly property real cardsHeight: slots.reduce((height, slot) => Math.max(height, slot.y + slot.height), 0)
    implicitHeight: Math.max(viewport.visibleHeight, overflowCue.layers ? overflowCue.y + overflowCue.height : 0)
    height: implicitHeight
    Flickable {
        id: viewport
        objectName: "liveNotificationViewport"
        width: root.width + root.edgeInset
        // One extra strip inside the clip lets the departing card fold above
        // the resting origin. Offset the content by the same amount.
        readonly property real headroom: root.animationsEnabled ? Math.min(root.gap, root.upperClearance) : 0
        readonly property real visibleHeight: root.browsing ? root.browseHeight + root.peek : Math.min(root.availableHeight, root.cardsHeight) + overflowCue.step
        y: -headroom
        height: visibleHeight + headroom
        contentWidth: width
        // Before the first gesture the queue is just identities, not live delegates.
        readonly property real minimumStep: (44 + Style.spaceRelated) * root.sizeBoost
        contentHeight: root.browsing ? Math.max(height + (root.queuedKeys.length ? root.overflowTravel : 0),
            headroom + root.cardsHeight + root.peek + root.queuedKeys.length * minimumStep) : height + root.overflowTravel
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        acceptedButtons: Qt.NoButton
        interactive: false
        clip: root.browsing
        onContentYChanged: root.scrollStack()
        Item {
            id: cardColumn
            y: viewport.headroom
            width: root.width
            height: root.cardsHeight
        }
        HoverHandler {
            id: browsingPointer
            parent: viewport
            onHoveredChanged: if (hovered)
                returnMotion.stop()
        }
        TouchpadScrollController {
            id: scroll
            flickable: viewport
            enabled: root.visible && (root.browsing || root.overflowCount > 0) && !root.held && !root.exits.length && !root.slots.some(slot => slot.card?.bodyScrollHovered)
            verticalOnly: true
            wheelStep: Math.min(viewport.visibleHeight, (root.slots[0]?.height ?? 44 * root.sizeBoost) + root.gap)
        }
    }
    Timer {
        interval: Style.notificationBrowseReturnDelay
        running: root.browsing && !browsingPointer.hovered && !root.scrolling && !root.held && !root.exits.length && !returnMotion.running
        onTriggered: {
            if (root.animationsEnabled && viewport.contentY > 0)
                returnMotion.start();
            else
                root.endBrowse();
        }
    }
    NumberAnimation {
        id: returnMotion
        target: viewport
        property: "contentY"
        to: 0
        duration: Style.disclosureMotionDuration
        easing.type: Easing.InOutCubic
        onFinished: root.endBrowse()
    }
    function endBrowse() {
        if (!browsing)
            return;
        returnMotion.stop();
        scroll.stop();
        viewport.contentY = 0;
        queuedKeys = [];
        slots = slots.filter(slot => {
            if (!slot.browseOnly)
                return true;
            discardSlot(slot);
            return false;
        });
        browsing = false;
        updateFreeze();
    }
    function scrollStack() {
        if (updating || suppressed || !selected)
            return;
        if (!browsing && viewport.contentY > 0 && overflowCount) {
            browseHeight = Math.min(availableHeight, cardsHeight);
            peek = overflowCue.step;
            queuedKeys = overflowKeys.slice();
            browsing = true;
            updateFreeze();
        }
        if (!browsing)
            return;
        if (queuedKeys.length && cardsHeight < viewport.contentY + viewport.visibleHeight + scroll.wheelStep)
            refresh();
    }
    // Both ends share the same silhouette. Neither edge takes input.
    OverflowCue {
        objectName: "notificationUpperOverflowCue"
        edgeCard: root.browsing ? root.displayed[0]?.card ?? null : null
        remaining: root.browsing ? root.slots.filter(slot => slot.card && slot.y + slot.height <= root.upperBoundary).length : 0
        readonly property real anchorY: edgeCard ? edgeCard.viewportY + edgeCard.frameOffset.y : 0
        // Compress the tucked edges into the existing gap below the bar.
        step: layers ? Math.min(root.gap, Math.max(0, anchorY + root.upperClearance) / layers) : 0
        y: anchorY - height
        rotation: 180
    }
    OverflowCue {
        id: overflowCue
        objectName: "notificationOverflowCue"
        edgeCard: root.displayed[root.displayed.length - 1]?.card ?? null
        remaining: root.browsing ? root.queuedKeys.length + root.slots.filter(slot => slot.card && slot.y >= root.revealBoundary).length : root.overflowCount
        // The queue is already populated, but the last card should slide in
        // alone. Show the edges once it reaches its resting position.
        visible: edgeCard !== null && !edgeCard.entering
        animateFill: root.animationsEnabled && !root.browsing
        // Borrow only unused space and the existing bottom clearance. Never
        // evict a card to make room for its overflow indicator.
        step: layers ? Math.min(root.gap, Math.max(0, root.availableHeight - y + Style.spaceRelated - 2) / layers) : 0
        y: edgeCard ? edgeCard.viewportY + edgeCard.height + edgeCard.frameOffset.y : 0
    }
    component OverflowCue: Item {
        id: cue
        required property var edgeCard
        required property int remaining
        required property real step
        property bool animateFill: false
        readonly property real progress: edgeCard?.revealAmount ?? 1
        readonly property int layers: edgeCard ? Math.min(2, remaining) : 0
        x: edgeCard ? edgeCard.x + edgeCard.swipeOffset + edgeCard.frameOffset.x : 0
        width: root.width
        height: layers * step
        enabled: false
        Repeater {
            model: 2
            Item {
                required property int index
                property real reveal: index < cue.layers && cue.visible ? 1 : 0
                Behavior on reveal {
                    enabled: cue.animateFill
                    NumberAnimation {
                        duration: Style.notificationOverflowRevealDuration
                        easing.type: Easing.OutCubic
                    }
                }
                readonly property real inset: (index + 2 - cue.progress) * root.gap
                x: inset
                y: index * cue.step
                width: cue.width - 2 * inset
                height: cue.step * reveal
                visible: reveal > 0 && cue.step > 0
                clip: true
                opacity: reveal * (index === 0 ? 0.46 + 0.32 * cue.progress : 0.46 * cue.progress)
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 2 * radius + parent.height
                    radius: cue.edgeCard?.frameRadius ?? 0
                    color: cue.edgeCard?.frameFill ?? PopupStyle.osdSurface
                    border.width: Style.osdBorderWidth
                    border.color: cue.edgeCard?.frameEdge ?? PopupStyle.osdEdge
                }
            }
        }
    }
    onLiveChanged: refresh()
    onEligibleChanged: refresh()
    onSelectedChanged: {
        if (!selected)
            endBrowse();
        if (selected)
            relocatingKeys = (controller?.drawnIds || []).slice();
        refresh();
    }
    onSlotsChanged: updateFreeze()
    onHeldChanged: updateFreeze()
    onCaptureActiveChanged: refresh()
    onSuppressedChanged: {
        if (suppressed)
            endBrowse();
        refresh();
    }
    onListedChanged: {
        if (listed && selected) {
            controller.drawnIds = [];
            controller.frozen = false;
            controller.yielded = true;
        }
        refresh();
    }
    onAvailableHeightChanged: {
        endBrowse();
        refresh();
    }
    onSizeBoostChanged: refresh()
    onScreensChanged: refresh()
    onDrawnIdsChanged: {
        if (browsing) {
            const fresh = drawnIds.filter(key => !shownKeys.includes(key));
            if (fresh.length)
                shownKeys = shownKeys.concat(fresh);
        }
        publish();
    }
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
        if (returnMotion.running)
            endBrowse();
        admission.stop();
        entrance.stop();
        entranceAmount = 1;
        for (const slot of slots) {
            if (slot.card)
                slot.card.entering = false;
        }
        for (const card of exits.slice())
            card.finishExit();
        refresh();
    }

    function updateFreeze() {
        const value = browsing || held || slots.some(slot => slot.card?.hovered);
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
        const top = card.viewportY;
        const paintedHeight = card.height;
        if (browsing)
            animate = animate && displayed.includes(slot) && card.revealAmount === 1;
        // Detach all motion at the painted position, including fractional alignment.
        card.snapshotPaint = true;
        card.stopShift();
        card.y = top;
        card.parent = root;
        card.stopSwipeMotion();
        const position = card.x;
        card.x = position;
        card.entering = false;
        card.freezeBodyDisclosure();
        card.bodyExpanded = card.bodyExpanded;
        card.expandedHeightLimit = card.expandedHeightLimit;
        card.closeDropdown();
        card.heldHeight = paintedHeight;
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
        const card = cardFactory.createObject(cardColumn, {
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
        card.entering = needsEntrance(entry);
        return slot;
    }
    function needsEntrance(entry) {
        return animationsEnabled && !entry.wasDrawn && !entry.lastGeneration && !shownKeys.includes(entry.key) && !relocatingKeys.includes(entry.key);
    }
    function cardValue(entry) {
        return {
            key: entry.key,
            appName: entry.appName,
            catchUp: entry.catchUp === true,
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
    function extendBrowse(next) {
        // Hold the arrival order for this gesture. New arrivals wait; a closed
        // notification is never recreated from an old snapshot.
        const entries = new Map(eligible.map(entry => [entry.key, entry]));
        const queue = queuedKeys.filter(key => entries.has(key));
        let bottom = next.reduce((sum, slot) => sum + slot.height + 8 * sizeBoost, 0);
        while (queue.length && bottom < viewport.contentY + viewport.visibleHeight + scroll.wheelStep) {
            const key = queue.shift();
            const slot = createSlot(entries.get(key));
            if (!slot)
                continue;
            slot.card.entering = false;
            slot.browseOnly = true;
            next.push(slot);
            bottom += slot.height + 8 * sizeBoost;
        }
        return queue;
    }
    function reconcileSlots() {
        chooseScreen();
        shownKeys = shownKeys.filter(key => live.some(entry => entry.key === key));
        if (!controller || !selected) {
            overflowCount = 0;
            overflowKeys = [];
            overflowTravel = 0;
            admission.stop();
            entrance.stop();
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
        // Keep the vacated slots until all overlapping exits have cleared.
        // They have no input or hold clock, but still reserve their old height.
        const holdingExits = exits.length > 0 && !suppressed;
        const closingGaps = next.some(slot => !slot.card);
        const remaining = browsing && !suppressed ? extendBrowse(next) : null;
        let pacedSlot = null;
        let displacedHeight = 0;
        let heightLimited = false;
        if (!frozen && !holdingExits) {
            next = next.filter(slot => {
                if (slot.card)
                    return true;
                slot.input.destroy();
                return false;
            });
            if (!suppressed) {
                const canAdmit = !admission.running && !entrance.running;
                const waiting = eligible.filter(entry => !incumbentsKeys.includes(entry.key));
                // A monitor handoff restores the previous stack before admitting
                // the notification that caused the move.
                if (relocatingKeys.length) {
                    const order = new Map(relocatingKeys.map((key, index) => [key, index]));
                    waiting.sort((a, b) => (order.get(a.key) ?? order.size) - (order.get(b.key) ?? order.size));
                }
                // Admission, not delivery, is paced. Resolve queued entries from
                // live state so closed or replaced messages never replay.
                // Measure newcomers before height eviction. A card
                // that cannot fit alone must not displace any fitting incumbent.
                for (const entry of waiting) {
                    // A card returning from overflow may skip its slide, but
                    // it still takes an admission slot. Only a monitor handoff
                    // restores multiple already-visible cards at once.
                    const paced = animationsEnabled && !relocatingKeys.includes(entry.key);
                    if (paced && !canAdmit)
                        break;
                    const slot = createSlot(entry);
                    if (!slot)
                        continue;
                    if (slot.height > availableHeight) {
                        heightLimited = true;
                        discardSlot(slot);
                        continue;
                    }
                    next.push(slot);
                    if (paced) {
                        pacedSlot = slot;
                        break;
                    }
                }
                relocatingKeys = [];
            }
            // Admission changes each incumbent's remaining viewport. Measure at
            // its prospective position before stale bounds can cause eviction.
            measureExpandedSlots(next);
            // Only displace a critical incumbent if the viewport itself shrank.
            while (next.reduce((sum, slot) => sum + slot.height, Math.max(0, next.length - 1) * 8 * sizeBoost) > availableHeight && next.length) {
                heightLimited = true;
                let index = -1;
                for (let i = next.length - 1; i >= 0; i--) {
                    if (next[i].card.entry.urgency !== 2) {
                        index = i;
                        break;
                    }
                }
                if (index < 0)
                    index = next.length - 1;
                displacedHeight += next[index].height + Style.spaceRelated * sizeBoost;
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
        // An entrance waiting on the burst timer is not itself overflow.
        const admitted = pacedSlot && next.includes(pacedSlot);
        if (!frozen && !holdingExits && !suppressed) {
            const full = heightLimited || y + 44 * sizeBoost > availableHeight;
            const waiting = full ? eligible.filter(entry => !next.some(slot => slot.key === entry.key)).map(entry => entry.key) : [];
            const queued = overflowKeys.filter(key => waiting.includes(key));
            if (!animationsEnabled) {
                overflowKeys = waiting;
            } else {
                const pending = waiting.find(key => !queued.includes(key));
                if (pending !== undefined && !admitted && !admission.running && !entrance.running) {
                    queued.push(pending);
                    admission.restart();
                }
                overflowKeys = queued;
            }
            overflowCount = overflowKeys.length;
            // Count measured rows at their real height so a single wheel
            // notch can finish revealing the last multiline notification.
            overflowTravel = Math.max(displacedHeight, overflowCount * viewport.minimumStep);
        }
        if (admitted)
            admission.restart();
        for (let index = 0; index < next.length; index++) {
            const slot = next[index];
            slot.hidden = suppressed;
            slot.inputHeight = slot.height + (index < next.length - 1 ? 8 * sizeBoost : 0);
            if (slot.card) {
                slot.card.moveTo(slot.y, closingGaps && !frozen && !holdingExits && !suppressed && incumbentsKeys.includes(slot.key));
                slot.card.heldHeight = slot.height;
                slot.card.visible = !slot.hidden;
                if (!slot.hidden && !slot.browseOnly && !shownKeys.includes(slot.key)) {
                    shownKeys = shownKeys.concat([slot.key]);
                    if (slot.card.entering && !entrance.running) {
                        entranceAmount = animationsEnabled ? 0 : 1;
                        if (animationsEnabled)
                            entrance.start();
                    }
                }
                slot.card.updateInput(slot);
            }
        }
        slots = next;
        if (remaining)
            queuedKeys = remaining;
        if (browsing && viewport.contentY > scroll.maximumY)
            viewport.contentY = scroll.maximumY;
        updating = false;
        publish();
        changed();
    }
    Timer {
        id: admission
        interval: Style.notificationArrivalInterval
        onTriggered: root.refresh()
    }
    NumberAnimation {
        id: entrance
        objectName: "notificationEntrance"
        target: root
        property: "entranceAmount"
        to: 1
        duration: Style.notificationEnterDuration
        easing.type: Easing.OutQuad
        onFinished: {
            for (const slot of root.slots) {
                if (slot.card)
                    slot.card.entering = false;
            }
            if (!admission.running)
                Qt.callLater(root.refresh);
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
        adwaita: root.adwaita
        property bool entering: false
        property bool exiting: false
        property bool swipingAway: false
        property bool ended: false
        property bool expired: false
        property bool slideExit: false
        property real exitAmount: 1
        readonly property bool inStack: root.browsing && !snapshotPaint
        readonly property bool foldingUp: y < viewport.contentY
        readonly property real distance: foldingUp ? y + heldHeight - root.upperBoundary : root.revealBoundary - y
        readonly property real revealAmount: inStack && animationsEnabled ? Math.max(0, Math.min(1, distance / (heldHeight + root.gap))) : 1
        // At the top, keep the summary inside the shrinking card instead
        // of scrolling it behind the viewport clip.
        readonly property real foldOffset: (foldingUp ? heldHeight : -root.gap) * (1 - revealAmount)
        readonly property real viewportY: y - (inStack ? viewport.contentY : 0) + foldOffset
        readonly property real edgeHeight: foldingUp ? root.gap : root.peek
        height: inStack && heldHeight > 0 ? edgeHeight + (heldHeight - edgeHeight) * revealAmount : frozen && heldHeight > 0 ? heldHeight : naturalHeight
        transform: [
            Scale {
                origin.x: card.width / 2
                xScale: 1 - (1 - card.revealAmount) * 2 * root.gap / card.width
            },
            Translate { y: card.foldOffset }
        ]
        paintedItem.opacity: Math.min(1, Math.max(0, (revealAmount - 0.15) * 1.5))
        sizeBoost: root.sizeBoost
        expandedHeightLimit: Math.max(44 * sizeBoost, inStack ? root.browseHeight : root.availableHeight - card.y)
        frameDevicePixelRatio: root.frameDevicePixelRatio
        frameAlignmentMoving: inStack || shift.running || root.slots.some(slot => slot.card?.bodyAnimating)
        frameOrigin: Qt.point(root.x, root.y + viewportY)
        resolveIcon: root.resolveIcon
        electronApps: root.controller.electronApps || []
        animationsEnabled: root.animationsEnabled
        popupHost: root.popupHost
        freezeZone: root.frozen
        frozen: root.frozen
        x: entering ? (root.width + root.edgeInset) * (1 - root.entranceAmount) : 0
        opacity: exiting ? exitAmount : inStack && distance <= 0 ? 0 : 0.78 + 0.22 * revealAmount
        visible: !root.suppressed && root.selected
        interactive: !exiting && !root.suppressed && (!inStack || (revealAmount === 1 || bodyExpanded) && !root.scrolling && !returnMotion.running)
        dismissOnClick: false
        disclosureOnClick: entry.catchUp === true
        onDisclosureRequested: if (entry.catchUp && root.controller.restored?.catchUp)
            root.historyRequested()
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
        onNaturalHeightChanged: if (visible && !exiting)
            layout.start()
        onViewportYChanged: if (!inStack || viewportY + height > 0 && viewportY < viewport.visibleHeight)
            updateInput()
        onHeightChanged: if (inStack)
            updateInput()
        onSwipeOffsetChanged: updateInput()
        onXChanged: updateInput()
        onFrameOffsetChanged: updateInput()
        function stopShift() {
            shift.stop();
        }
        function moveTo(destination, animate) {
            if (shift.running && shift.to === destination && animationsEnabled)
                return;
            shift.stop();
            if (!animate || !animationsEnabled || y === destination) {
                y = destination;
                return;
            }
            shift.to = destination;
            shift.start();
        }
        NumberAnimation {
            id: shift
            target: card
            property: "y"
            paused: running && (root.frozen || root.exits.length > 0)
            duration: Style.shiftMotionDuration
            easing.type: Easing.OutCubic
        }
        function updateInput(slot = root.slots.find(value => value.card === card)) {
            if (slot) {
                // Retain the resting hit area so a stationary pointer gets ScrollEnd.
                const inset = root.gap * (1 - revealAmount);
                slot.input.x = card.x + card.frameOffset.x + inset;
                slot.input.width = card.width + card.swipeOffset - 2 * inset;
                const top = card.viewportY + card.frameOffset.y;
                slot.input.y = inStack ? Math.max(0, top) : top;
                const end = top + (inStack && viewportY + heldHeight >= root.browseHeight ? height : slot.inputHeight - foldOffset);
                slot.input.height = inStack ? Math.max(0, Math.min(viewport.visibleHeight, end) - slot.input.y) : slot.inputHeight;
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
            if (!root.exits.length && root.selected)
                Qt.callLater(root.refresh);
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
