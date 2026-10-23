pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic as Controls
import QtQuick.Templates as Templates
import "components"
import "components/PanelStyle.js" as Style

Column {
    id: root
    property bool animationsEnabled: true
    property bool flatPresentation: false
    property string iconProfile: "ripple"
    property real detailCornerScale: PopupStyle.cornerScale
    property bool savedExpanded: true
    property real maximumInventoryHeight: Style.popupListMaximumHeight
    property Component footerComponent: null
    readonly property bool flatBluetooth: flatPresentation && bluetooth
    property var leaseController: null
    property real cornerRadius: Style.radius
    objectName: "wirelessControls"
    property var controller: null
    property string kind: "bluetooth"
    property string preferredInterface: ""
    property var details: []
    property string lease: ""
    property string adapterPath: ""
    property string selectedPath: ""
    property Item selectedAnchor: null
    property var confirmation: null
    property Item confirmationAnchor: null
    property bool showAvailable: false
    property int discoveryFocusReason: Qt.OtherFocusReason
    property real discoveryPointerAt: 0
    property bool discoveryEntered: false
    property string announcement: ""
    property int nearbyIndex: 0
    property var credentialOwner: null
    property string credentialKind: ""
    property string restartTarget: ""
    readonly property bool hasCredential: !!credentialOwner && credentialOwner.credentialShowing === true
    readonly property bool pointerInInventory: inventoryHover.hovered
    property real heldCredentialRoom: 0
    readonly property real credentialValidationRoom: nearbyView && !!controller && controller.ready ? hasCredential ? credentialOwner.credentialPrompt.validationRoom : pointerInInventory ? heldCredentialRoom : 0 : 0
    onHasCredentialChanged: {
        if (hasCredential)
            heldCredentialRoom = credentialOwner.credentialPrompt.validationRoom;
        else if (!pointerInInventory)
            heldCredentialRoom = 0;
    }
    onPointerInInventoryChanged: if (!pointerInInventory && !hasCredential)
        heldCredentialRoom = 0
    Keys.onPressed: event => {
        event.accepted = false;
        if (!nearbyView || ![Qt.Key_Up, Qt.Key_Down, Qt.Key_Home, Qt.Key_End, Qt.Key_Left, Qt.Key_Right].includes(event.key))
            return;
        const peers = nearbyRows().filter(item => !item.entry.departed);
        const index = peers.findIndex(item => item.activeFocus);
        if (index < 0)
            return;
        event.accepted = true;
        const next = event.key === Qt.Key_Home ? 0 : event.key === Qt.Key_End ? peers.length - 1 : event.key === Qt.Key_Up ? Math.max(0, index - 1) : event.key === Qt.Key_Down ? Math.min(peers.length - 1, index + 1) : index;
        peers[next].forceActiveFocus(Qt.TabFocusReason);
    }
    readonly property bool nearbyView: flatBluetooth && showAvailable
    readonly property bool inventoryFrozen: nearbyView && !!controller && controller.ready && (inventoryHover.hovered || !!prompt || hasCredential)
    property bool inventoryCurrent: false
    onInventoryFrozenChanged: if (!inventoryFrozen)
        syncEntries()
    property bool navigationScanRequested: false
    onShowAvailableChanged: {
        if (showAvailable) {
            heldCredentialRoom = 0;
            navigationStarting("deeper");
            inventoryCurrent = false;
            discoveryEntered = false;
            Qt.callLater(focusDiscovery);
        }
        navigationScanRequested = bluetooth && showAvailable;
        if (navigationScanRequested)
            flushDiscovery();
    }
    property bool showSaved: false
    property bool cancelRequested: false
    property string operationTarget: ""
    property string operationAction: ""
    property Item operationAnchor: null
    property int cancellationFocusReason: Qt.OtherFocusReason
    property string queuedConnect: ""
    property string connectionError: ""
    property int operationRequestId: -1
    property var retainedEntry: null
    property var partialEntries: []
    readonly property bool pointerGuardActive: regroupGuard.running
    property real lastPointerAt: 0
    property point lastPointerPosition: Qt.point(0, 0)
    property string groupIdentity: ""
    readonly property var platformHints: Qt.styleHints
    readonly property string runningVerb: powerChanging ? powerStatus : ({
            connect: "Connecting",
            disconnect: "Disconnecting",
            forget: "Forgetting",
            trust: retainedEntry && retainedEntry.trusted ? "Removing trust from" : "Trusting",
            pair: controller && controller.phase === "connecting" ? "Connecting" : "Pairing"
        }[operationAction] || "Working")
    readonly property string waitingReason: powerChanging ? "Waiting: " + powerStatus : "Waiting: " + (nearbyView && operationAction === "trust" ? "Trusting" : runningVerb) + (retainedEntry ? " " + retainedEntry.name : "")
    readonly property bool operationMarked: operationPending.marked || hasCredential
    readonly property bool navigationBlocked: nearbyView && navigationScanRequested && !!controller && (controller.busy || controller.pending)
    readonly property bool rowWritePending: nearbyView && !!controller && (controller.busy || controller.pending || hasCredential)
    readonly property bool searchObserved: !!adapter && adapter.scanning === true
    property bool ownSearch: false
    readonly property bool searchMarked: searchObserved && (!ownSearch || searchPending.marked)
    readonly property string searchError: nearbyView && operationAction === "scan" && actionError ? controller && controller.errorCode === "Deadline" ? "Search timed out" : "Could not search" : ""
    readonly property string searchStatus: controller && controller.ready && controller.errorCode === "ServiceRestarted" && restartTarget && !displayedEntries.some(item => item.path === restartTarget) ? "Service restarted" : searchError || (navigationBlocked && operationMarked ? (operationAction === "trust" ? "Trusting" : runningVerb) + "…" : "")
    PopupPending {
        id: searchPending
        objectName: "bluetoothSearchPending"
        animationsEnabled: root.animationsEnabled
        pending: root.ownSearch && !!root.controller && (root.controller.scanPending || root.searchObserved)
    }
    onSearchObservedChanged: if (!searchObserved && controller && !controller.scanPending)
        ownSearch = false
    readonly property real pillWidth: Math.ceil(pillMetrics.advanceWidth) + 2 * Style.popupDetailInset
    PopupPending {
        id: operationPending
        objectName: "wirelessOperationPending"
        animationsEnabled: root.animationsEnabled
        pending: !!root.controller && (root.controller.busy || root.controller.pending)
    }
    TextMetrics {
        id: pillMetrics
        font.pixelSize: Style.popupDetailTextSize
        text: "Disconnecting…"
    }
    Timer {
        id: regroupGuard
        objectName: "bluetoothRegroupGuard"
        interval: root.platformHints.mouseDoubleClickInterval
    }
    readonly property bool bluetooth: kind === "bluetooth"
    readonly property bool overview: !showAvailable && !showSaved
    readonly property bool ownsLease: !!controller && !!lease && (!("lease" in controller) || controller.lease === lease)
    readonly property var observedSnapshot: controller && controller.ready ? controller.snapshot : ({
            adapters: [],
            entries: []
        })
    readonly property var adapters: observedSnapshot.adapters
    readonly property var adapter: adapters.find(item => item.path === adapterPath) || null
    readonly property var entries: observedSnapshot.entries.filter(item => item.adapter === adapterPath)
    onEntriesChanged: {
        if (flatBluetooth && controller && controller.ready) {
            if (overview && retainedEntry && !entries.some(item => item.path === retainedEntry.path))
                clearTarget();
            if (selectedPath && !entries.some(item => item.path === selectedPath)) {
                selectedPath = "";
                selectedAnchor = null;
            }
        }
    }
    readonly property var prompt: controller && ownsLease && controller.ready && controller.prompt && controller.prompt.lease === lease && controller.prompt.requestId === operationRequestId && retainedEntry && (!flatBluetooth || (controller.requestId === operationRequestId && retainedEntry.path === operationTarget && retainedEntry.adapter === adapterPath && (nearbyView || entries.some(item => item.path === operationTarget)))) ? controller.prompt : null
    readonly property bool requestOutcomeCurrent: !!controller && (!flatBluetooth || !("replyRequestId" in controller) || controller.replyRequestId === operationRequestId)
    readonly property string actionError: connectionError || (controller && ownsLease && requestOutcomeCurrent && operationRequestId >= 0 && controller.requestId === operationRequestId && controller.errorText ? controller.ready ? controller.errorText : flatBluetooth ? "" : "Change not confirmed. Retry when available." : "")
    readonly property bool backendActionable: !!controller && ownsLease && controller.ready && !controller.busy && !("pending" in controller && controller.pending) && (!flatBluetooth || observedPower !== null && !powerBlocked)
    readonly property bool actionable: backendActionable && !hasCredential
    readonly property bool scanPending: !!controller && !bluetooth && ownsLease && controller.ready && operationAction === "scan" && controller.requestId === operationRequestId && (controller.busy || controller.pending)
    readonly property bool inventoryEmpty: !!controller && controller.ready && !!adapter && powered && !overview && displayedEntries.length === 0 && !controller.discovering && !adapter.scanning && !("scanPending" in controller && controller.scanPending) && !(operationAction === "scan" && (controller.busy || controller.pending))
    readonly property bool connectionActionable: !queuedConnect && (actionable || scanPending)
    onActionableChanged: {
        if (actionable && navigationScanRequested)
            Qt.callLater(flushDiscovery);
        if (actionable && queuedConnect)
            Qt.callLater(flushConnection);
        if (actionable && cancelRequested)
            Qt.callLater(restoreOperationFocus);
    }
    readonly property bool powerBlocked: flatBluetooth && !!adapter && (adapter.powerState === "off-blocked" || adapter.blocked === "hard")
    readonly property var observedPower: powerBlocked ? false : controller && controller.ready && adapter && typeof adapter.powered === "boolean" && (!flatBluetooth || typeof adapter.powerState === "string") ? adapter.powered : null
    readonly property var shownPower: powerBlocked ? false : bluetooth && controller && controller.ready && controller.powerIntent !== undefined && controller.powerIntent !== null ? controller.powerIntent : observedPower
    readonly property bool powerChanging: bluetooth && controller && controller.powerIntent !== undefined && controller.powerIntent !== null
    readonly property string powerStatus: powerChanging ? shownPower ? "Turning on…" : "Turning off…" : status === "Off" ? "" : status
    readonly property bool confirmedOff: flatBluetooth && observedPower === false
    onConfirmedOffChanged: {
        if (confirmedOff) {
            heldCredentialRoom = 0;
            partialEntries = [];
            navigationStarting("replace");
            clearTarget();
            showAvailable = false;
            showSaved = false;
            viewChanged();
        }
    }
    readonly property bool powerReady: bluetooth ? !!controller && ownsLease && controller.ready && !!adapter && observedPower !== null && !powerBlocked : actionable && !!adapter && (!flatBluetooth || observedPower !== null)
    readonly property bool powered: flatBluetooth ? observedPower === true : !!adapter && adapter.powered
    readonly property string status: flatBluetooth && (!controller || !controller.ready || observedPower === null) ? "Unknown" : !adapter ? "Unavailable" : !powered ? "Off" : entries.some(item => item.connected) ? (bluetooth ? "On · " + entries.filter(item => item.connected).length + " connected" : "Connected") : "On"
    readonly property var displayedEntries: {
        let rows = entries.filter(item => showAvailable ? !item.saved && !item.connected : showSaved ? item.saved && !item.connected : item.connected || (bluetooth && item.saved));
        if (nearbyView)
            rows.sort((a, b) => Number(a.named === false) - Number(b.named === false) || a.name.toLocaleLowerCase().localeCompare(b.name.toLocaleLowerCase()) || (a.address || "").localeCompare(b.address || ""));
        if (flatBluetooth && overview)
            rows = rows.filter(item => item.connected).concat(rows.filter(item => !item.connected));
        if (controller && ownsLease && controller.ready && retainedEntry && (prompt || controller.busy || confirmation || nearbyView && !!actionError) && !rows.some(item => item.path === retainedEntry.path))
            rows = rows.concat([entries.find(item => item.path === retainedEntry.path) || retainedEntry]);
        if (nearbyView && controller && controller.ready)
            for (const held of partialEntries)
                if (!rows.some(item => item.path === held.path))
                    rows.push(entries.find(item => item.path === held.path) || held);
        return rows;
    }
    property string promptIdentity: ""
    signal clearSecrets
    signal navigationStarting(string direction)
    signal viewChanged
    spacing: nearbyView ? Style.spaceRelated : flatBluetooth ? Style.popupSectionSpacing : !bluetooth && !overview ? Style.smallSpacing : Style.spacing
    visible: controller !== null
    onAdaptersChanged: {
        chooseAdapter();
        if (flatBluetooth && controller && controller.ready && adapters.length === 0) {
            clearTarget();
            showAvailable = false;
            showSaved = false;
        }
    }
    onDisplayedEntriesChanged: syncEntries()
    onOverviewChanged: {
        inventoryTouchpad.stop();
        inventory.contentY = 0;
        viewChanged();
    }
    onControllerChanged: {
        if (flatBluetooth && leaseController && leaseController !== controller) {
            closed();
        }
    }
    onOwnsLeaseChanged: {
        if (!ownsLease) {
            closeCredential("loss");
            queuedConnect = "";
            clearSecrets();
        }
    }
    onPromptChanged: {
        const identity = prompt ? prompt.lease + ":" + prompt.id : "";
        if (identity !== promptIdentity) {
            promptIdentity = identity;
            clearSecrets();
        }
    }
    function syncEntries() {
        let desired = displayedEntries.slice();
        if (nearbyView && inventoryFrozen && inventoryCurrent) {
            for (let i = 0; i < rows.count; ++i) {
                const old = rows.get(i).entryData;
                const fresh = desired.find(item => item.path === old.path);
                rows.setProperty(i, "entryData", fresh ? Object.assign({}, fresh, {
                    name: old.name,
                    named: old.named
                }) : Object.assign({}, old, {
                    available: false,
                    departed: old.path !== operationTarget
                }));
            }
            reconcileNearbyFocus();
            return;
        }
        if (nearbyView && controller && operationTarget && retainedEntry && (prompt || controller.busy || actionError)) {
            let oldIndex = -1;
            for (let i = 0; i < rows.count; ++i)
                if (rows.get(i).entryData.path === operationTarget)
                    oldIndex = i;
            const held = desired.find(item => item.path === operationTarget);
            if (oldIndex >= 0 && held) {
                desired = desired.filter(item => item.path !== operationTarget);
                desired.splice(Math.min(oldIndex, desired.length), 0, held);
            }
        }
        if (nearbyView)
            for (const held of partialEntries) {
                let oldIndex = -1;
                for (let i = 0; i < rows.count; ++i)
                    if (rows.get(i).entryData.path === held.path)
                        oldIndex = i;
                const item = desired.find(entry => entry.path === held.path);
                if (oldIndex >= 0 && item) {
                    desired = desired.filter(entry => entry.path !== held.path);
                    desired.splice(Math.min(oldIndex, desired.length), 0, item);
                }
            }
        const identity = desired.map(item => item.path + ":" + item.connected).join("|");
        const losesFocus = nearbyView && nearbyRows().some(item => item.activeFocus && !desired.some(entry => entry.path === item.entry.path));
        if (losesFocus)
            focusBack(Qt.OtherFocusReason);
        if (flatBluetooth && groupIdentity && groupIdentity !== identity && ["connect", "disconnect"].includes(operationAction) && Date.now() - lastPointerAt < platformHints.mouseDoubleClickInterval) {
            regroupGuard.interval = Math.max(1, lastPointerAt + platformHints.mouseDoubleClickInterval - Date.now());
            regroupGuard.restart();
        }
        groupIdentity = identity;
        // Keep delegates (and secure inputs) alive across observer snapshots.
        for (let i = 0; i < desired.length; ++i) {
            const item = desired[i];
            let found = -1;
            for (let j = i; j < rows.count; ++j) {
                if (rows.get(j).entryData.path === item.path) {
                    found = j;
                    break;
                }
            }
            if (found < 0)
                rows.insert(i, {
                    entryData: item
                });
            else {
                if (found !== i)
                    rows.move(found, i, 1);
                rows.setProperty(i, "entryData", item);
            }
        }
        if (rows.count > desired.length)
            rows.remove(desired.length, rows.count - desired.length);
        inventoryCurrent = !!controller && controller.ready;
        reconcileNearbyFocus();
    }
    function reconcileNearbyFocus() {
        if (!nearbyView)
            return;
        const peers = nearbyRows();
        if (peers.some(item => item.activeFocus && item.entry.departed))
            focusBack(Qt.OtherFocusReason);
        if (!peers[nearbyIndex] || peers[nearbyIndex].entry.departed)
            nearbyIndex = Math.max(0, peers.findIndex(item => !item.entry.departed));
    }
    FontMetrics {
        id: nearbyMetrics
        font.pixelSize: Style.contentSize
    }
    function nearbyStatus(entry) {
        const types = {
            "audio-headset": "Headset",
            "audio-headphones": "Headphones",
            "audio-card": "Audio device",
            "input-keyboard": "Keyboard",
            "input-mouse": "Mouse",
            "input-gaming": "Game controller",
            "input-tablet": "Tablet",
            phone: "Phone",
            computer: "Computer",
            "video-display": "Display",
            "camera-photo": "Camera",
            "camera-video": "Camera",
            printer: "Printer",
            "multimedia-player": "Media player"
        };
        const address = entry.address || "";
        const line = [types[entry.icon] || "", entry.named === false ? address : ""].filter(Boolean);
        const width = Math.max(0, root.width - pillWidth - Style.spaceRelated);
        const tail = collisionTail(entry, width);
        if (entry.named !== false && tail)
            line.push(tail);
        return line.join(" · ");
    }
    function collisionTail(entry, width) {
        const address = entry.address || "";
        if (!address)
            return "";
        const shown = nearbyMetrics.elidedText(entry.name, Text.ElideRight, width);
        const rendered = [];
        for (let i = 0; i < rows.count; ++i)
            rendered.push(rows.get(i).entryData);
        const collisions = rendered.filter(item => item.path !== entry.path && nearbyMetrics.elidedText(item.name, Text.ElideRight, width) === shown);
        if (collisions.length) {
            const tail = address.split(":").slice(-2).join(":");
            return collisions.some(item => (item.address || "").endsWith(tail)) ? address : "…" + tail;
        }
        return "";
    }
    function pairingFailure(entry) {
        if (!nearbyView || !controller || !controller.ready || !ownsLease)
            return "";
        if (entry.path === restartTarget && controller.errorCode === "ServiceRestarted")
            return "Service restarted. Try again.";
        if (cancelRequested)
            return "";
        if (partialEntries.some(item => item.path === entry.path) && !(controller.busy && operationTarget === entry.path))
            return "Paired. Could not connect.";
        if (entry.path !== operationTarget || !requestOutcomeCurrent || !actionError || controller.errorCode === "Cancelled")
            return "";
        if (controller.phase === "connecting")
            return "Paired. Could not connect.";
        const code = controller.errorCode || "";
        if (code === "AuthenticationFailed")
            return controller.codeSent ? credentialKind === "pin" ? "Could not pair. Check the PIN." : "Could not pair. Check the code." : "Could not pair. Try again.";
        return ({
                AuthenticationRejected: "Pairing rejected. Try again.",
                AuthenticationCanceled: "Pairing cancelled. Try again.",
                AuthenticationTimeout: "Pairing timed out. Try again.",
                Deadline: "Pairing timed out. Try again.",
                ConnectionAttemptFailed: "Could not reach it. Try again.",
                InProgress: "Bluetooth is busy. Try again.",
                Busy: "Bluetooth is busy. Try again.",
                NotReady: "Bluetooth isn't ready. Try again.",
                UnknownObject: "Device not found. Try again.",
                Gone: "Device not found. Try again.",
                NoAgent: "Could not ask for the code.",
                AgentUnavailable: "Could not ask for the code.",
                NotAuthorized: "Not allowed by the service.",
                AccessDenied: "Not allowed by the service.",
                Unconfirmed: "Not confirmed. It may still pair.",
                Timeout: "Not confirmed. It may still pair.",
                NoReply: "Not confirmed. It may still pair.",
                ServiceRestarted: "Service restarted. Try again."
            }[code] || "Could not pair. Try again.");
    }
    function closeCredential(reason) {
        if (credentialOwner)
            credentialOwner.closeCredential(reason);
        credentialOwner = null;
    }
    function settleCredential() {
        if (credentialOwner)
            credentialOwner.settleCredential();
    }
    function scheduleCredentialSettlement() {
        Qt.callLater(() => {
            if (root)
                root.settleCredential();
        });
    }
    function revealCredential(item, bottom) {
        Qt.callLater(() => {
            if (!item || !hasCredential || credentialOwner.credentialPrompt !== item)
                return;
            const end = item.mapToItem(inventoryRows, 0, bottom).y;
            inventory.contentY = Math.max(0, Math.min(inventory.contentHeight - inventory.height, Math.max(inventory.contentY, end - inventory.height)));
        });
    }
    function nearbyRows() {
        const result = [];
        for (let i = 0; i < rowRepeater.count; ++i) {
            const row = rowRepeater.itemAt(i) as EntryRow;
            if (row && row.rowControl)
                result.push(row.rowControl);
        }
        return result;
    }
    function focusDiscovery() {
        if (!nearbyView || discoveryEntered)
            return;
        discoveryEntered = true;
        const peers = nearbyRows().filter(item => !item.entry.departed);
        if (peers.length && controller.ready) {
            nearbyIndex = 0;
            peers[0].forceActiveFocus(discoveryFocusReason);
        } else
            focusBack(discoveryFocusReason);
    }
    signal backFocusRequested(int reason)
    function focusBack(reason) {
        if (flatBluetooth)
            backFocusRequested(reason);
        else
            backButton.forceActiveFocus(reason);
    }
    function recordPointer(item, position) {
        if (!regroupGuard.running) {
            lastPointerAt = Date.now();
            lastPointerPosition = item.mapToItem(root, position.x, position.y);
        }
    }
    function guardsPointer(item, position) {
        const here = item.mapToItem(root, position.x, position.y);
        const distance = platformHints.mouseDoubleClickDistance;
        return regroupGuard.running && Math.abs(here.x - lastPointerPosition.x) <= distance && Math.abs(here.y - lastPointerPosition.y) <= distance;
    }
    function chooseAdapter() {
        if (adapter)
            return;
        if (flatBluetooth && adapterPath)
            clearTarget();
        const preferred = !bluetooth && preferredInterface ? adapters.find(item => item.name === preferredInterface) : null;
        adapterPath = preferred ? preferred.path : adapters.length === 1 ? adapters[0].path : "";
    }
    function reset() {
        closed();
        savedExpanded = true;
        cancelRequested = false;
        leaseController = controller;
        if (controller)
            lease = controller.acquire();
        chooseAdapter();
        syncEntries();
    }
    function closed() {
        heldCredentialRoom = 0;
        closeCredential("close");
        credentialKind = "";
        restartTarget = "";
        partialEntries = [];
        navigationStarting("replace");
        inventoryCurrent = false;
        if (nearbyView && nearbyRows().some(item => item.activeFocus))
            root.forceActiveFocus(Qt.OtherFocusReason);
        ownSearch = false;
        inventoryTouchpad.stop();
        inventory.contentY = 0;
        clearSecrets();
        confirmation = null;
        confirmationAnchor = null;
        retainedEntry = null;
        operationTarget = "";
        operationAction = "";
        operationAnchor = null;
        queuedConnect = "";
        connectionError = "";
        operationRequestId = -1;
        showAvailable = false;
        showSaved = false;
        selectedPath = "";
        selectedAnchor = null;
        if (leaseController && lease)
            leaseController.release(lease);
        lease = "";
        leaseController = null;
    }
    function clearTarget() {
        cancelOperation();
        retainedEntry = null;
        operationTarget = "";
        operationRequestId = -1;
        operationAnchor = null;
        selectedPath = "";
        selectedAnchor = null;
        confirmation = null;
        confirmationAnchor = null;
    }
    function restoreOperationFocus() {
        if (actionable && cancelRequested && operationAnchor && operationAnchor.visible && operationAnchor.enabled) {
            operationAnchor.forceActiveFocus(cancellationFocusReason);
            if (flatBluetooth && "focusReason" in operationAnchor)
                (operationAnchor as Templates.Control).focusReason = cancellationFocusReason;
            operationAnchor = null;
        }
    }
    function cancelOperation(reason = Qt.OtherFocusReason) {
        closeCredential("cancel");
        queuedConnect = "";
        clearSecrets();
        cancelRequested = true;
        cancellationFocusReason = reason;
        if (ownsLease)
            controller.cancel(lease);
        Qt.callLater(restoreOperationFocus);
    }
    function handleEscape() {
        const overflow = selectedAnchor as PopupOverflow;
        if (overflow && overflow.handleEscape())
            return true;
        if (confirmation) {
            cancelConfirmation(Qt.TabFocusReason);
            return true;
        }
        if (hasCredential && credentialOwner.handleCredentialEscape())
            return true;
        if (prompt || (!nearbyView && ownsLease && controller.busy && !cancelRequested)) {
            cancelOperation(Qt.TabFocusReason);
            return true;
        }
        if (selectedPath) {
            selectedPath = "";
            if (selectedAnchor)
                selectedAnchor.forceActiveFocus(Qt.TabFocusReason);
            selectedAnchor = null;
            return true;
        }
        if (showAvailable) {
            leaveDiscovery(Qt.TabFocusReason);
            return true;
        }
        if (showSaved) {
            leaveSaved(Qt.TabFocusReason);
            return true;
        }
        return false;
    }
    function leaveSaved(reason = Qt.OtherFocusReason) {
        cancelOperation();
        retainedEntry = null;
        operationRequestId = -1;
        confirmation = null;
        selectedPath = "";
        showSaved = false;
        savedButton.forceActiveFocus(reason);
    }
    function leaveDiscovery(reason = Qt.OtherFocusReason) {
        heldCredentialRoom = 0;
        closeCredential("back");
        credentialKind = "";
        restartTarget = "";
        partialEntries = [];
        navigationStarting("back");
        cancelOperation();
        operationAnchor = null;
        retainedEntry = null;
        operationRequestId = -1;
        confirmation = null;
        selectedPath = "";
        showAvailable = false;
        if (flatBluetooth)
            Qt.callLater(() => {
                if (pairCommand.visible) {
                    pairCommand.forceActiveFocus(reason);
                    pairCommand.focusReason = reason;
                } else
                    (advancedLoader.item as Item)?.forceActiveFocus(reason);
            });
        else
            discoveryButton.forceActiveFocus(reason);
    }
    function request(action, target, value, credentialRetry = false) {
        if (action === "connect" && scanPending && !queuedConnect && entries.some(item => item.path === target)) {
            queuedConnect = target;
            retainedEntry = entries.find(item => item.path === target);
            connectionError = "";
            return;
        }
        const heldConnect = nearbyView && action === "connect" && partialEntries.some(item => item.path === target);
        const ownedRetry = credentialRetry && backendActionable && hasCredential && credentialOwner.entry.path === target && credentialOwner.entry.adapter === adapterPath && action === "pair";
        if (!(actionable || ownedRetry) || !(heldConnect || ownedRetry) && !adapters.concat(entries).some(item => item.path === target))
            return;
        if (!credentialRetry)
            credentialKind = "";
        restartTarget = "";
        connectionError = "";
        if (!flatBluetooth || (confirmation && confirmation.target === target)) {
            confirmation = null;
            confirmationAnchor = null;
        }
        clearSecrets();
        cancelRequested = false;
        retainedEntry = entries.find(item => item.path === target) || (ownedRetry ? credentialOwner.entry : null);
        operationTarget = target;
        operationAction = action;
        controller.request(action, target, value, lease);
        operationRequestId = controller.requestId;
        if (flatBluetooth && showAvailable && action === "scan")
            ownSearch = !searchObserved;
    }
    function flushDiscovery() {
        if (!navigationScanRequested || !showAvailable || !actionable || observedPower !== true)
            return;
        navigationScanRequested = false;
        request("scan", adapterPath, null);
    }
    function activate(item, anchor) {
        // Resolve the current snapshot again: discovery may have changed this row.
        const entry = entries.find(candidate => candidate.path === item.path);
        if (bluetooth || !connectionActionable || !powered || !entry || entry.connected || entry.available === false || entry.blocked || !(["open", "psk"].includes(entry.security) || (entry.security === "8021x" && entry.saved)))
            return;
        operationAnchor = anchor;
        cancelRequested = false;
        request("connect", entry.path, null);
    }
    function flushConnection() {
        if (!queuedConnect || !actionable)
            return;
        const target = queuedConnect;
        queuedConnect = "";
        const entry = entries.find(item => item.path === target);
        if (!powered || !entry || entry.available === false || entry.blocked || entry.connected || !(["open", "psk"].includes(entry.security) || (entry.security === "8021x" && entry.saved))) {
            retainedEntry = null;
            connectionError = "Network changed. Choose a network again.";
            console.warn("harmony-panel: queued Wi-Fi connection no longer available");
            return;
        }
        request("connect", target, null);
    }
    function togglePower() {
        if (powerReady && bluetooth)
            controller.requestPower(adapterPath, !shownPower, lease);
        else if (powerReady)
            request("power", adapterPath, !powered);
    }
    function selectEntry(path, anchor) {
        confirmation = null;
        confirmationAnchor = null;
        selectedPath = selectedPath === path ? "" : path;
        selectedAnchor = selectedPath ? anchor : null;
    }
    function cancelConfirmation(reason = Qt.OtherFocusReason) {
        confirmation = null;
        if (confirmationAnchor)
            confirmationAnchor.forceActiveFocus(reason);
        confirmationAnchor = null;
    }
    function ask(action, item, value, anchor, triggerRect = null) {
        if (!actionable)
            return;
        confirmationAnchor = anchor || null;
        selectedAnchor = anchor || null;
        retainedEntry = item;
        selectedPath = item.path;
        confirmation = {
            action: action,
            target: item.path,
            value: value,
            triggerRect: triggerRect
        };
    }
    Component.onDestruction: closed()
    Connections {
        target: root.credentialOwner ? root.credentialOwner.credentialPrompt : null
        function onValidationRoomChanged() {
            const current = root.credentialOwner ? root.credentialOwner.credentialPrompt : null;
            if (current && current.showing)
                root.heldCredentialRoom = current.validationRoom;
        }
    }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onPhaseChanged() {
            root.scheduleCredentialSettlement();
        }
        function onErrorCodeChanged() {
            root.scheduleCredentialSettlement();
        }
        function onPromptChanged() {
            root.scheduleCredentialSettlement();
        }
        function onPromptWithdrawalChanged() {
            root.scheduleCredentialSettlement();
        }
        function onPendingChanged() {
            root.scheduleCredentialSettlement();
        }
        function onReadyChanged() {
            if (!root.controller.ready) {
                root.heldCredentialRoom = 0;
                if (root.nearbyView && root.operationTarget && root.operationAction === "pair")
                    root.restartTarget = root.operationTarget;
                root.partialEntries = [];
                root.inventoryCurrent = false;
            }
            if (root.nearbyView && !root.controller.ready)
                root.focusBack(Qt.OtherFocusReason);
            if (root.flatBluetooth && !root.controller.ready)
                root.clearTarget();
            if (!root.controller.ready && root.queuedConnect) {
                root.queuedConnect = "";
                root.connectionError = "Could not connect. Wi-Fi is unavailable.";
                console.warn("harmony-panel: queued Wi-Fi connection lost controller");
            }
        }
        function onBusyChanged() {
            root.scheduleCredentialSettlement();
            if (root.queuedConnect)
                return;
            if (root.nearbyView && !root.cancelRequested && root.controller.ready && !root.controller.busy && root.controller.errorText && root.requestOutcomeCurrent && root.controller.requestId === root.operationRequestId && (root.controller.phase === "connecting" || root.partialEntries.some(item => item.path === root.operationTarget)) && ["pair", "connect"].includes(root.operationAction)) {
                const entry = root.entries.find(item => item.path === root.operationTarget);
                if (entry && entry.saved && !entry.connected && !root.partialEntries.some(item => item.path === entry.path))
                    root.partialEntries = root.partialEntries.concat([entry]);
            }
            // Successful requests stop owning feedback; a later background read
            // failure must not be presented as that action's failure.
            if (root.controller && (!root.flatBluetooth || !root.cancelRequested) && root.ownsLease && root.controller.ready && !root.controller.busy && !root.controller.errorText && root.controller.requestId === root.operationRequestId) {
                if (root.nearbyView && ["pair", "connect"].includes(root.operationAction) && root.entries.some(item => item.path === root.operationTarget && item.connected)) {
                    root.announcement = "Connected to " + (root.entries.find(item => item.path === root.operationTarget).name);
                    if (Date.now() - root.lastPointerAt < root.platformHints.mouseDoubleClickInterval) {
                        regroupGuard.interval = Math.max(1, root.lastPointerAt + root.platformHints.mouseDoubleClickInterval - Date.now());
                        regroupGuard.restart();
                    }
                    root.leaveDiscovery(root.discoveryFocusReason);
                    root.Accessible.announce(root.announcement);
                }
                root.operationRequestId = -1;
                root.operationTarget = "";
                root.retainedEntry = null;
            }
        }
    }
    ListModel {
        id: rows
        dynamicRoles: true
    }

    Row {
        width: parent.width
        visible: !root.overview && !root.flatBluetooth
        spacing: Style.compactSpacing
        PopupActionRow {
            id: backButton
            cornerRadius: root.cornerRadius
            animationsEnabled: root.animationsEnabled
            objectName: root.flatBluetooth ? "wirelessLegacyDiscoveryBack" : root.showAvailable ? "wirelessDiscoveryBack" : "wirelessSavedBack"
            text: root.flatBluetooth ? "Back" : "‹"
            compact: true
            implicitHeight: 36
            Accessible.name: "Back"
            onClicked: {
                const reason = backButton.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason;
                if (root.showAvailable)
                    root.leaveDiscovery(reason);
                else
                    root.leaveSaved(reason);
            }
        }
        SelectableLabel {
            width: parent.width - x
            anchors.verticalCenter: parent.verticalCenter
            text: root.showSaved ? "Saved networks" : root.bluetooth ? "Pair device" : "Join network"
            font.pixelSize: Style.headingSize
            color: root.flatBluetooth ? PopupStyle.foreground : Style.foreground
        }
    }
    PopupListSurface {
        objectName: "wirelessAdapters"
        width: parent.width
        visible: root.overview && !root.confirmedOff && root.adapters.length > 1
        framed: !root.flatBluetooth
        contentItem: Column {
            Repeater {
                model: root.adapters
                delegate: PopupActionRow {
                    cornerRadius: root.cornerRadius
                    animationsEnabled: root.animationsEnabled
                    required property var modelData
                    width: parent.width
                    grouped: true
                    text: modelData.name
                    selectionIndicator: true
                    selectionMarked: root.adapterPath === modelData.path
                    enabled: root.flatBluetooth || root.actionable
                    onClicked: {
                        if (root.flatBluetooth)
                            root.clearTarget();
                        else
                            root.cancelOperation();
                        root.adapterPath = modelData.path;
                        root.selectedPath = "";
                        root.retainedEntry = null;
                    }
                }
            }
        }
    }
    SelectableLabel {
        x: root.flatBluetooth ? 0 : Style.innerInset
        width: parent.width - 2 * x
        visible: !!root.controller && root.controller.ready && !root.adapter
        text: !root.controller || !root.controller.ready ? "Unavailable" : root.adapters.length ? "Select interface" : root.flatBluetooth ? "No Bluetooth adapter" : "No wireless adapter"
        color: root.flatBluetooth ? PopupStyle.secondary : Style.secondary
        font.pixelSize: Style.secondarySize
    }
    SelectableLabel {
        objectName: "wirelessEmptyConnection"
        x: Style.innerInset
        width: parent.width - 2 * x
        visible: !root.bluetooth && root.overview && root.powered && root.displayedEntries.length === 0
        text: "Not connected"
        color: root.flatBluetooth ? PopupStyle.secondary : Style.secondary
        font.pixelSize: Style.secondarySize
    }
    Item {
        objectName: "bluetoothDevicesHeader"
        width: parent.width
        implicitHeight: Math.max(32, devicesHeading.implicitHeight, pairCommand.implicitHeight)
        visible: root.flatBluetooth && root.overview && !root.confirmedOff && !!root.controller && root.controller.ready && !!root.adapter
        SelectableLabel {
            id: devicesHeading
            objectName: "bluetoothDevicesHeading"
            x: 0
            width: parent.width - x - pairCommand.width - Style.compactSpacing
            anchors.verticalCenter: parent.verticalCenter
            text: "Devices" + (root.observedPower === true && root.entries.some(item => item.saved || item.connected) ? " · " + root.entries.filter(item => item.connected).length + " connected" : "")
            font.pixelSize: Style.groupHeadingSize
            font.weight: Style.groupHeadingWeight
            color: PopupStyle.foreground
        }
        PopupDetailCommand {
            id: pairCommand
            objectName: "bluetoothPair"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width * 0.55)
            cornerScale: root.detailCornerScale
            animationsEnabled: root.animationsEnabled
            text: "Pair device"
            tier: "quiet"
            onClicked: {
                const reason = visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason;
                root.discoveryFocusReason = reason;
                if (!visualFocus)
                    root.discoveryPointerAt = Date.now();
                root.selectedPath = "";
                root.showSaved = false;
                root.showAvailable = true;
            }
        }
    }
    Rectangle {
        objectName: "bluetoothInventoryDivider"
        width: parent.width
        height: 1
        color: PopupStyle.popupEdge
        visible: root.flatBluetooth && root.overview && !root.confirmedOff && root.entries.some(item => item.saved || item.connected)
    }
    Item {
        width: parent.width
        implicitHeight: Math.max(availableHeading.implicitHeight, refreshCommand.visible ? refreshCommand.implicitHeight : 0)
        visible: root.showAvailable
        SelectableLabel {
            id: availableHeading
            objectName: "wirelessSection-Available"
            x: root.flatBluetooth ? 0 : Style.innerInset
            width: root.nearbyView ? implicitWidth : parent.width - 2 * x - (refreshCommand.visible ? refreshCommand.width + Style.compactSpacing : 0)
            anchors.verticalCenter: parent.verticalCenter
            text: root.flatBluetooth ? "Nearby devices" : !root.controller || !root.controller.ready ? "Unavailable" : root.scanPending || (root.adapter && root.adapter.scanning) ? (root.bluetooth ? "Searching for devices…" : "Scanning…") : "Available"
            color: root.flatBluetooth ? PopupStyle.foreground : Style.secondary
            font.pixelSize: root.flatBluetooth ? Style.groupHeadingSize : Style.secondarySize
            font.weight: root.flatBluetooth ? Style.groupHeadingWeight : Font.Normal
        }
        Text {
            objectName: "bluetoothSearchStatus"
            visible: root.nearbyView && !!text
            text: root.searchStatus
            width: Math.max(0, parent.width - availableHeading.implicitWidth - refreshCommand.width - 2 * Style.spaceRelated)
            anchors.right: refreshCommand.left
            anchors.rightMargin: Style.spaceRelated
            anchors.verticalCenter: parent.verticalCenter
            font.pixelSize: Style.quietSize
            color: root.searchError ? PopupStyle.error : PopupStyle.secondary
            elide: Text.ElideRight
        }
        PopupDetailCommand {
            id: refreshCommand
            objectName: "bluetoothRefresh"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            tier: "quiet"
            visible: root.flatBluetooth
            width: Math.min(implicitWidth, parent.width * 0.55)
            cornerScale: root.detailCornerScale
            animationsEnabled: root.animationsEnabled
            text: "Refresh"
            pendingText: "Searching…"
            label.text: root.searchMarked ? "Searching…" : "Refresh"
            Accessible.name: "Refresh"
            enabled: !!root.controller && root.controller.ready && root.observedPower === true
            Accessible.description: root.navigationBlocked || root.rowWritePending ? root.waitingReason : root.searchObserved ? "Searching…" : "Search for devices"
            label.color: (root.navigationBlocked || root.rowWritePending) && root.operationMarked ? PopupStyle.disabledText : textColor
            onClicked: if (root.actionable && !root.searchObserved && !root.controller.scanPending && root.observedPower === true && Date.now() - root.discoveryPointerAt >= root.platformHints.mouseDoubleClickInterval)
                root.request("scan", root.adapterPath, null)
        }
    }
    // Only this unanchored wrapper participates in the Column's layout.
    Item {
        id: inventoryFrame
        objectName: "bluetoothInventoryFrame"
        implicitWidth: inventory.implicitWidth
        implicitHeight: inventory.implicitHeight
        width: inventory.width
        visible: !root.confirmedOff && (root.displayedEntries.length > 0 || (root.flatBluetooth && root.overview && !!root.controller && root.controller.ready && root.observedPower === true) || root.inventoryEmpty || root.nearbyView)
    }
    Flickable {
        id: inventory
        parent: inventoryFrame
        PopupEdgeFade {
            view: inventory
        }
        objectName: "bluetoothInventory"
        // Reserve both feedback margins without moving the device content lanes.
        x: root.flatBluetooth ? Style.popupFeedbackClearance - Style.outerInset : 0
        width: root.width - 2 * x
        implicitHeight: root.flatBluetooth ? Math.min(contentHeight, root.maximumInventoryHeight) : contentHeight
        contentHeight: inventoryRows.implicitHeight
        contentWidth: width
        Accessible.name: root.nearbyView ? "Nearby devices" : "Devices"
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        HoverHandler {
            id: inventoryHover
            margin: 16
            enabled: root.nearbyView
        }
        MouseArea {
            parent: inventory
            anchors.fill: parent
            z: 100
            enabled: regroupGuard.running
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                mouse.accepted = root.guardsPointer(inventory, Qt.point(mouse.x, mouse.y));
            }
        }
        onContentHeightChanged: contentY = Math.max(0, Math.min(contentY, contentHeight - height))
        TouchpadScrollController {
            id: inventoryTouchpad
            flickable: inventory
            enabled: inventory.interactive
        }
        Controls.ScrollBar.vertical: PopupScrollIndicator {
            id: inventoryScrollbar
            view: inventory
            objectName: "bluetoothInventoryScrollbar"
            width: 8
        }
        Connections {
            target: inventory ? inventory.Window.window : null
            function onActiveFocusItemChanged() {
                const focused = inventory.Window.window.activeFocusItem;
                if (!focused || !inventory.interactive)
                    return;
                let ancestor = focused.parent;
                while (ancestor && ancestor !== inventoryRows)
                    ancestor = ancestor.parent;
                if (!ancestor)
                    return;
                const top = focused.mapToItem(inventoryRows, 0, 0).y;
                if (top < inventory.contentY)
                    inventory.contentY = top;
                else if (top + focused.height > inventory.contentY + inventory.height)
                    inventory.contentY = Math.min(inventory.contentHeight - inventory.height, top + focused.height - inventory.height);
            }
        }
        Column {
            id: inventoryRows
            x: -inventory.x
            width: root.flatBluetooth ? root.width : inventory.width - (inventory.interactive ? inventoryScrollbar.width + Style.compactSpacing : 0)
            spacing: root.nearbyView ? 0 : root.flatBluetooth ? Style.smallSpacing : root.spacing
            SelectableLabel {
                objectName: "bluetoothNearbyUnknown"
                width: parent.width
                visible: root.nearbyView && (!root.controller || !root.controller.ready || root.observedPower === null)
                text: "Unknown"
                font.pixelSize: Style.quietSize
                color: PopupStyle.secondary
                activeFocusOnTab: false
            }
            SelectableLabel {
                objectName: "bluetoothEmptyDevices"
                width: parent.width
                visible: root.flatBluetooth && root.overview && !!root.controller && root.controller.ready && root.observedPower === true && !root.entries.some(item => item.saved || item.connected)
                text: "No paired devices"
                font.pixelSize: Style.quietSize
                color: PopupStyle.secondary
                activeFocusOnTab: false
            }
            SelectableLabel {
                id: nearbyEmpty
                objectName: "wirelessEmptyInventory"
                x: root.flatBluetooth ? 0 : Style.innerInset
                width: parent.width - 2 * x
                visible: root.inventoryEmpty
                text: root.showAvailable ? (root.bluetooth ? "No devices found" : "No nearby networks") : "No saved networks"
                color: PopupStyle.secondary
                font.pixelSize: Style.quietSize
                activeFocusOnTab: false
            }
            Repeater {
                id: rowRepeater
                model: rows
                delegate: EntryRow {}
            }
            Item {
                width: parent.width
                height: root.credentialValidationRoom
            }
        }
    }
    component EntryRow: Column {
        id: entryRow
        required property var entryData
        required property int index
        width: inventoryRows.width
        visible: !root.confirmedOff
        spacing: root.flatBluetooth ? 0 : Style.compactSpacing
        readonly property bool savedRow: root.flatBluetooth && root.overview && entryData.saved && !entryData.connected
        readonly property var rowControl: entryControl
        Item {
            width: parent.width
            height: savedDisclosure.visible && root.flatBluetooth && entryRow.index > 0 ? Style.popupGroupSpacing - inventoryRows.spacing : 0
        }
        PopupDisclosure {
            id: savedDisclosure
            objectName: "wirelessSection-Saved"
            width: parent.width
            visible: root.bluetooth && root.overview && !root.confirmedOff && entryRow.entryData.saved && !entryRow.entryData.connected && !root.displayedEntries.slice(0, entryRow.index).some(item => item.saved && !item.connected)
            text: root.flatBluetooth ? "Saved devices" : "Saved"
            heading: root.flatBluetooth
            flat: true
            disclosure: true
            expanded: root.savedExpanded
            label.color: root.flatBluetooth ? PopupStyle.foreground : Style.secondary
            cornerScale: root.detailCornerScale
            animationsEnabled: root.animationsEnabled
            implicitHeight: Math.max(32, contentItem.implicitHeight + topPadding + bottomPadding)
            font.pixelSize: root.flatBluetooth ? Style.groupHeadingSize : Style.secondarySize
            leftPadding: root.flatBluetooth ? 0 : Style.popupCommandInset
            rightPadding: root.flatBluetooth ? 0 : Style.popupCommandInset
            onClicked: root.savedExpanded = !root.savedExpanded
        }
        ExpandingSection {
            width: parent.width
            animationsEnabled: root.animationsEnabled
            expanded: !entryRow.savedRow || root.savedExpanded || root.selectedPath === entryRow.entryData.path || root.operationTarget === entryRow.entryData.path
            focusTarget: savedDisclosure.visible ? savedDisclosure : root
            Item {
                width: parent.width
                height: savedDisclosure.visible ? Style.popupSectionSpacing - entryRow.spacing : 0
            }
            WirelessEntry {
                id: entryControl
                activeFocusOnTab: activeFocus || root.nearbyView && !entry.departed && entryRow.index === root.nearbyIndex
                onActiveFocusChanged: if (activeFocus && root.nearbyView)
                    root.nearbyIndex = entryRow.index
                animationsEnabled: root.animationsEnabled
                width: parent.width
                controls: root
                entry: entryRow.entryData
            }
        }
    }
    PopupActionRow {
        id: savedButton
        cornerRadius: root.cornerRadius
        animationsEnabled: root.animationsEnabled
        objectName: "wirelessSaved"
        visible: !root.bluetooth && root.overview
        width: parent.width
        compact: true
        implicitHeight: Math.max(36, contentItem.implicitHeight + topPadding + bottomPadding)
        font.pixelSize: Style.primarySize
        text: "Saved networks"
        trailingComponent: Component {
            UtilityIcon {
                kind: "down"
                rotation: -90
                color: savedButton.textColor
            }
        }
        onClicked: {
            root.selectedPath = "";
            root.showSaved = true;
        }
    }
    PopupActionRow {
        id: discoveryButton
        cornerRadius: root.cornerRadius
        animationsEnabled: root.animationsEnabled
        objectName: "wirelessScan"
        width: parent.width
        compact: true
        tonal: !root.overview
        fillOpacity: Math.max(0.8, PopupStyle.buttonFillOpacity)
        implicitHeight: Math.max(36, contentItem.implicitHeight + topPadding + bottomPadding)
        font.pixelSize: Style.primarySize
        visible: !root.flatBluetooth && (root.overview || root.showAvailable)
        text: root.showAvailable ? (root.bluetooth && root.controller && root.controller.discovering ? "Stop searching" : "Refresh") : root.bluetooth ? "Pair device" : "Join network"
        trailingComponent: root.overview ? navigationChevron : null
        // Entering the list is navigation; only Refresh/Stop searching is a write.
        enabled: root.overview || (root.actionable && root.powered && (root.bluetooth || !root.adapter.scanning))
        onClicked: {
            const entering = !root.showAvailable;
            root.selectedPath = "";
            root.showSaved = false;
            root.showAvailable = true;
            if ((!root.bluetooth || !entering) && root.actionable && root.powered && (root.bluetooth || !root.adapter.scanning))
                root.request(root.bluetooth && root.controller.discovering ? "stopScan" : "scan", root.adapterPath, null);
        }
    }
    Column {
        width: parent.width
        visible: root.flatBluetooth && !root.nearbyView && root.adapters.length > 0 && (root.overview || root.showAvailable)
        Item {
            width: parent.width
            height: root.confirmedOff ? 0 : Style.popupGroupSpacing - root.spacing
        }
        Loader {
            id: advancedLoader
            objectName: "bluetoothFooter"
            visible: root.flatBluetooth && (root.overview || root.showAvailable)
            width: parent.width
            active: root.flatBluetooth && !!root.controller
            sourceComponent: root.footerComponent
        }
    }
    Component {
        id: navigationChevron
        UtilityIcon {
            kind: "down"
            rotation: -90
            color: discoveryButton.textColor
        }
    }
    SelectableLabel {
        objectName: "wirelessError"
        x: root.flatBluetooth ? 0 : Style.innerInset
        width: parent.width - 2 * x
        visible: !!text && !(root.nearbyView && root.operationAction === "scan") && !root.displayedEntries.some(item => item.path === root.operationTarget)
        text: root.actionError
        color: root.flatBluetooth ? PopupStyle.error : Style.foreground
        font.pixelSize: Style.secondarySize
        wrapMode: Text.Wrap
    }
}
