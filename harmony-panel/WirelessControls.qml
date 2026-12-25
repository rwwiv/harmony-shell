pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic as Controls
import QtQuick.Templates as Templates
import "components"
import "components/PanelStyle.js" as Style
import "WirelessInventory.js" as Inventory

Column {
    id: root
    property var adwaita: null
    readonly property color foreground: adwaita?.foreground ?? PopupStyle.foreground
    readonly property color secondary: adwaita?.secondary ?? PopupStyle.secondary
    readonly property color errorColor: adwaita?.error ?? PopupStyle.error
    property bool animationsEnabled: true
    property bool flatPresentation: false
    property real detailCornerScale: PopupStyle.cornerScale
    property real maximumInventoryHeight: adwaita ? Style.wirelessInventoryHeight : Style.popupListMaximumHeight
    // Keep the nearby heading and short known-device group above the scroll
    // viewport. Longer known lists share the same bounded inventory.
    readonly property bool fixedInventoryChrome: !!adwaita && nearbyView && knownRows.count <= 2
    // Row menus open inside the popup's own surface so every command stays clickable.
    property Item popupHost: Controls.Overlay.overlay
    readonly property bool flatBluetooth: flatPresentation
    property var leaseController: null
    property real cornerRadius: Style.radius
    objectName: "wirelessControls"
    property var controller: null
    property string lease: ""
    property string adapterPath: ""
    property string selectedPath: ""
    property Item selectedAnchor: null
    // How the confirmation was asked for: only a keyboard request shows the focus ring.
    property int confirmationFocusReason: Qt.OtherFocusReason
    // An open row menu joins the popup's input region; outside it, clicks never land.
    readonly property Item rowMenuSurface: selectedAnchor instanceof PopupOverflow && (selectedAnchor as PopupOverflow).opened ? (selectedAnchor as PopupOverflow).dropdownSurface : null
    property var confirmation: null
    property Item confirmationAnchor: null
    property alias showAvailable: requests.showAvailable
    property string announcement: ""
    property int nearbyIndex: 0
    property alias credentialOwner: credentials.owner
    property alias credentialKind: credentials.kind
    property string restartTarget: ""
    readonly property bool hasCredential: credentials.showing
    readonly property bool pointerInInventory: !refreshCommand.hovered && (knownHover.hovered || inventoryHover.hovered)
    readonly property real credentialValidationRoom: nearbyView && !!controller && controller.ready ? credentials.validationRoom : 0
    WirelessCredentials {
        id: credentials
        controller: root.controller
        ownsLease: root.ownsLease
        prompt: root.prompt
        pointerInInventory: root.pointerInInventory
        onClearSecrets: root.clearSecrets()
    }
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
    readonly property bool nearbyView: flatBluetooth && powered
    readonly property bool inventoryFrozen: nearbyView && (pointerInInventory || !!prompt || hasCredential)
    property string inventoryAdapter: ""
    onInventoryFrozenChanged: if (!inventoryFrozen)
        // A hover can thaw when the list changes height. Reconcile outside
        // that layout pass rather than mutating its models from the binding.
        Qt.callLater(syncEntries)
    onShowAvailableChanged: if (!flatBluetooth)
        requests.queueDiscovery(showAvailable)
    property bool showSaved: false
    property alias cancelRequested: requests.cancelRequested
    property alias operationTarget: requests.operationTarget
    property alias operationAction: requests.operationAction
    property Item operationAnchor: null
    property int cancellationFocusReason: Qt.OtherFocusReason
    property alias operationRequestId: requests.operationRequestId
    property alias retainedEntry: requests.retainedEntry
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
            pair: controller && ["trusting", "connecting"].includes(controller.phase) ? "Connecting" : "Pairing"
        }[operationAction] || "Working")
    readonly property string waitingReason: powerChanging ? "Waiting: " + powerStatus : "Waiting: " + runningVerb + (retainedEntry ? " " + retainedEntry.name : "")
    readonly property bool operationMarked: operationPending.marked || hasCredential
    readonly property bool rowWritePending: nearbyView && !!controller && (controller.busy || controller.pending || hasCredential)
    readonly property bool searchObserved: !!adapter && (adapter.scanning === true || controller.discovering === true)
    property alias ownSearch: requests.ownSearch
    readonly property bool searching: nearbyView && (searchObserved || controller.scanPending)
    readonly property string searchError: {
        if (!nearbyView || operationAction !== "scan" || !requestOutcomeCurrent || !ownsLease || controller.requestId !== operationRequestId)
            return "";
        if (controller.errorCode === "Deadline")
            return "Search timed out";
        return actionError || controller.errorCode ? "Could not search" : "";
    }
    readonly property string searchStatus: controller && controller.ready && controller.errorCode === "ServiceRestarted" && restartTarget && !displayedEntries.some(item => item.path === restartTarget) ? "Service restarted" : searchError
    PopupPending {
        id: searchPending
        objectName: "bluetoothSearchPending"
        animationsEnabled: root.animationsEnabled
        pending: root.ownSearch && root.searching
    }
    // Row pills share the Network Disconnect pill's compact side padding.
    readonly property real pillWidth: Math.ceil(pillMetrics.advanceWidth) + 2 * Style.spaceAttached
    PopupPending {
        id: operationPending
        objectName: "wirelessOperationPending"
        animationsEnabled: root.animationsEnabled
        pending: !!root.controller && (root.controller.busy || root.controller.pending)
    }
    TextMetrics {
        id: pillMetrics
        font.family: PopupStyle.fontFamily
        font.pixelSize: Style.popupDetailTextSize
        text: "Disconnecting…"
    }
    Timer {
        id: regroupGuard
        objectName: "bluetoothRegroupGuard"
        interval: root.platformHints.mouseDoubleClickInterval
    }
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
            if (operationAction !== "pair" && retainedEntry && !entries.some(item => item.path === retainedEntry.path))
                clearTarget();
            if (partialEntries.length)
                partialEntries = partialEntries.filter(held => entries.some(item => item.path === held.path && item.saved && !item.connected));
            if (selectedPath && !entries.some(item => item.path === selectedPath)) {
                selectedPath = "";
                selectedAnchor = null;
            }
        }
    }
    readonly property var prompt: {
        if (!ownsLease || !controller.ready || !controller.prompt || controller.prompt.lease !== lease || controller.prompt.requestId !== operationRequestId || !retainedEntry)
            return null;
        if (flatBluetooth && (!powered || operationAction !== "pair" || controller.requestId !== operationRequestId || retainedEntry.path !== operationTarget || retainedEntry.adapter !== adapterPath))
            return null;
        return controller.prompt;
    }
    readonly property bool requestOutcomeCurrent: !!controller && (!flatBluetooth || !("replyRequestId" in controller) || controller.replyRequestId === operationRequestId)
    readonly property string actionError: controller && ownsLease && requestOutcomeCurrent && operationRequestId >= 0 && controller.requestId === operationRequestId && controller.errorText ? controller.ready ? controller.errorText : flatBluetooth ? "" : "Change not confirmed. Retry when available." : ""
    readonly property bool backendActionable: !!controller && ownsLease && controller.ready && !controller.busy && !("pending" in controller && controller.pending) && (!flatBluetooth || observedPower !== null && !powerBlocked)
    readonly property bool actionable: requests.actionable
    readonly property bool inventoryEmpty: {
        if (flatBluetooth)
            return nearbyView && !searching && !searchStatus && !rows.count;
        return !!controller && controller.ready && !!adapter && powered && !overview && displayedEntries.length === 0 && !controller.discovering && !adapter.scanning && !controller.scanPending && !(operationAction === "scan" && (controller.busy || controller.pending));
    }
    onActionableChanged: {
        if (actionable && cancelRequested)
            Qt.callLater(restoreOperationFocus);
    }
    readonly property bool powerBlocked: flatBluetooth && !!adapter && (adapter.powerState === "off-blocked" || adapter.blocked === "hard")
    readonly property var observedPower: powerBlocked ? false : controller && controller.ready && adapter && typeof adapter.powered === "boolean" && (!flatBluetooth || typeof adapter.powerState === "string") ? adapter.powered : null
    readonly property var shownPower: powerBlocked ? false : controller && controller.ready && controller.powerIntent !== undefined && controller.powerIntent !== null ? controller.powerIntent : observedPower
    readonly property bool powerChanging: controller && controller.powerIntent !== undefined && controller.powerIntent !== null
    readonly property string powerStatus: powerChanging ? shownPower ? "Turning on…" : "Turning off…" : status === "Off" ? "" : status
    readonly property bool confirmedOff: flatBluetooth && observedPower === false
    onConfirmedOffChanged: {
        if (confirmedOff) {
            credentials.heldRoom = 0;
            partialEntries = [];
            navigationStarting("replace");
            clearTarget();
            showAvailable = false;
            showSaved = false;
            if (ownsLease)
                requests.queueDiscovery(true);
            viewChanged();
        }
    }
    readonly property bool powerReady: !!controller && ownsLease && controller.ready && !!adapter && observedPower !== null && !powerBlocked
    readonly property bool powered: flatBluetooth ? observedPower === true : !!adapter && adapter.powered
    readonly property string status: flatBluetooth && (!controller || !controller.ready || observedPower === null) ? "Unknown" : !adapter ? "Unavailable" : !powered ? "Off" : entries.some(item => item.connected) ? "On · " + entries.filter(item => item.connected).length + " connected" : "On"
    readonly property var displayedEntries: {
        const retain = controller && ownsLease && controller.ready && retainedEntry && retainedEntry.adapter === adapterPath && (prompt || controller.busy || confirmation || hasCredential || nearbyView && !!actionError);
        if (flatBluetooth) {
            const pairing = retain && operationAction === "pair" && (controller.busy || prompt || hasCredential);
            return powered ? Inventory.bluetooth(entries, retain ? retainedEntry : null, pairing ? operationTarget : "") : [];
        }
        const result = entries.filter(item => showAvailable ? !item.saved && !item.connected : item.connected || item.saved);
        if (retain && !result.some(item => item.path === retainedEntry.path))
            result.push(retainedEntry);
        return result;
    }
    signal clearSecrets
    signal navigationStarting(string direction)
    signal viewChanged
    spacing: flatBluetooth ? Style.popupSectionSpacing : Style.spacing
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
    onAdapterPathChanged: {
        if (flatBluetooth) {
            ownSearch = false;
            partialEntries = [];
            nearbyIndex = 0;
            inventoryTouchpad.stop();
            inventory.contentY = 0;
        }
    }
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
    function syncEntries() {
        if (inventoryFrozen && ownsLease && inventoryAdapter === adapterPath && (rows.count || knownRows.count)) {
            knownRows.refreshFrozen(displayedEntries, operationTarget);
            rows.refreshFrozen(displayedEntries, operationTarget);
            reconcileNearbyFocus();
            return;
        }
        const desired = displayedEntries;
        const identity = desired.map(item => item.path + ":" + (item.nearby ? "nearby" : item.connected ? "connected" : "saved")).join("|");
        const regrouped = groupIdentity && groupIdentity !== identity;
        if (flatBluetooth && regrouped && ["connect", "disconnect", "pair"].includes(operationAction) && Date.now() - lastPointerAt < platformHints.mouseDoubleClickInterval) {
            regroupGuard.interval = Math.max(1, lastPointerAt + platformHints.mouseDoubleClickInterval - Date.now());
            regroupGuard.restart();
        }
        groupIdentity = identity;
        const focused = flatBluetooth && regrouped && Window.window?.activeFocusItem ? deviceRow(item => item.activeFocus || item.bluetoothPrimary.activeFocus || item.rowMore.activeFocus) : null;
        const path = focused?.entry.path;
        const reason = focused?.activeFocus ? focused.focusReason : focused?.rowMore.activeFocus ? focused.rowMore.focusReason : focused?.bluetoothPrimary.focusReason;
        knownRows.reconcile(flatBluetooth ? desired.filter(item => !item.nearby) : []);
        rows.reconcile(flatBluetooth ? desired.filter(item => item.nearby) : desired);
        inventoryAdapter = powered ? adapterPath : "";
        if (path && powered) {
            const next = deviceRow(item => item.entry.path === path);
            if (next !== focused) {
                const target = next?.nearby ? next : next?.bluetoothPrimary;
                (target?.visible && target.enabled ? target : refreshCommand).forceActiveFocus(reason);
            }
        }
        if (regrouped && (path || refreshCommand.activeFocus))
            Qt.callLater(revealFocus);
        reconcileNearbyFocus();
    }
    function deviceRow(matches) {
        for (let i = 0; i < knownRepeater.count; ++i) {
            const item = knownRepeater.itemAt(i)?.rowControl;
            if (item && matches(item))
                return item;
        }
        return nearbyRows().find(matches);
    }
    function reconcileNearbyFocus() {
        if (!nearbyView)
            return;
        const peers = nearbyRows();
        if (peers.some(item => item.activeFocus && item.entry.departed))
            refreshCommand.forceActiveFocus(Qt.OtherFocusReason);
        const focused = peers.findIndex(item => item.activeFocus && !item.entry.departed);
        if (focused >= 0)
            nearbyIndex = focused;
        if (!peers[nearbyIndex] || peers[nearbyIndex].entry.departed)
            nearbyIndex = Math.max(0, peers.findIndex(item => !item.entry.departed));
    }
    FontMetrics {
        id: nearbyMetrics
        font.family: PopupStyle.fontFamily
        font.pixelSize: Style.contentSize
    }
    readonly property var deviceTypes: ({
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
        })
    // Material Design glyphs from the panel's Nerd Font, one per BlueZ icon class.
    readonly property var deviceGlyphs: ({
            "audio-headset": 0xF02CE,
            "audio-headphones": 0xF02CB,
            "audio-card": 0xF04C3,
            "input-keyboard": 0xF030C,
            "input-mouse": 0xF037D,
            "input-gaming": 0xF0297,
            "input-tablet": 0xF04F6,
            phone: 0xF011C,
            computer: 0xF0322,
            "video-display": 0xF0379,
            "camera-photo": 0xF0100,
            "camera-video": 0xF0567,
            printer: 0xF042A,
            "multimedia-player": 0xF04C3
        })
    function deviceType(entry) {
        return deviceTypes[entry.icon] || "";
    }
    function deviceGlyph(entry) {
        return String.fromCodePoint(deviceGlyphs[entry.icon] || 0xF00AF);
    }
    TextMetrics {
        id: batteryColumnMetrics
        font.family: PopupStyle.fontFamily
        font.pixelSize: Style.quietSize
        font.features: {
            "tnum": 1
        }
        text: "100%"
    }
    // Battery readings share one column on every overview row.
    readonly property real batteryColumnWidth: Math.ceil(batteryColumnMetrics.advanceWidth) + Style.spaceAttached + 19.5
    function nearbyStatus(entry) {
        const address = entry.address || "";
        const line = [deviceType(entry), entry.named === false ? address : ""].filter(Boolean);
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
        for (let i = 0; i < knownRows.count; ++i)
            rendered.push(knownRows.get(i).entryData);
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
        const partial = partialEntries.find(item => item.path === entry.path);
        if (partial && !(controller.busy && operationTarget === entry.path))
            return partial.trustFailed ? "Paired. Could not trust device." : "Paired. Could not connect.";
        if (cancelRequested)
            return "";
        if (entry.path !== operationTarget || !requestOutcomeCurrent || !actionError || controller.errorCode === "Cancelled")
            return "";
        if (controller.phase === "connecting")
            return "Paired. Could not connect.";
        if (controller.phase === "trusting")
            return "Paired. Could not trust device.";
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
    function revealFocus() {
        const focused = inventory.Window.window?.activeFocusItem;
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
        adapterPath = adapters.length === 1 ? adapters[0].path : "";
    }
    function reset() {
        closed();
        cancelRequested = false;
        leaseController = controller;
        if (controller)
            lease = controller.acquire();
        chooseAdapter();
        syncEntries();
        if (flatBluetooth)
            requests.queueDiscovery(true);
    }
    function closed() {
        requests.queueDiscovery(false);
        credentials.reset("close");
        restartTarget = "";
        partialEntries = [];
        navigationStarting("replace");
        inventoryAdapter = "";
        nearbyIndex = 0;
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
        credentials.close("cancel");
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
        if (prompt || (ownsLease && controller.busy && !cancelRequested)) {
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
        return false;
    }
    function leaveDiscovery(reason = Qt.OtherFocusReason) {
        credentials.reset("back");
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
        discoveryButton.forceActiveFocus(reason);
    }
    WirelessRequests {
        id: requests
        controller: root.controller
        lease: root.lease
        adapterPath: root.adapterPath
        adapters: root.adapters
        entries: root.entries
        flatBluetooth: root.flatBluetooth
        observedPower: root.observedPower
        backendActionable: root.backendActionable
        credentialEntry: root.hasCredential ? root.credentialOwner?.entry ?? null : null
        powerReady: root.powerReady
        shownPower: root.shownPower
        searchObserved: root.searchObserved
        onPreparing: (target, credentialRetry) => {
            if (!credentialRetry)
                root.credentialKind = "";
            root.restartTarget = "";
            if (!root.flatBluetooth || (root.confirmation && root.confirmation.target === target)) {
                root.confirmation = null;
                root.confirmationAnchor = null;
            }
            root.clearSecrets();
        }
    }
    function request(action, target, value, credentialRetry = false) {
        requests.request(action, target, value, credentialRetry);
    }
    function togglePower() {
        requests.togglePower();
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
        target: root.controller
        ignoreUnknownSignals: true
        function onReadyChanged() {
            if (!root.controller.ready) {
                credentials.heldRoom = 0;
                if (root.flatBluetooth && root.operationTarget && root.operationAction === "pair")
                    root.restartTarget = root.operationTarget;
                root.partialEntries = [];
                root.inventoryAdapter = "";
            }
            if (root.flatBluetooth && !root.controller.ready)
                root.clearTarget();
        }
        function onBusyChanged() {
            if (root.nearbyView && root.ownsLease && !root.cancelRequested && root.controller.ready && !root.controller.busy && root.controller.errorText && root.requestOutcomeCurrent && root.controller.requestId === root.operationRequestId && (["trusting", "connecting"].includes(root.controller.phase) || root.partialEntries.some(item => item.path === root.operationTarget)) && ["pair", "connect"].includes(root.operationAction)) {
                const entry = root.entries.find(item => item.path === root.operationTarget);
                if (entry && entry.saved && !entry.connected)
                    root.partialEntries = root.partialEntries.filter(item => item.path !== entry.path).concat([Object.assign({}, entry, { trustFailed: root.controller.phase === "trusting" })]);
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
                    root.Accessible.announce(root.announcement);
                }
                root.operationRequestId = -1;
                root.operationTarget = "";
                root.retainedEntry = null;
            }
        }
    }
    DeviceRows { id: knownRows }
    DeviceRows { id: rows }
    component DeviceRows: ListModel {
        dynamicRoles: true
        function refreshFrozen(desired, target) {
            for (let i = 0; i < count; ++i)
                setProperty(i, "entryData", Inventory.frozenEntry(get(i).entryData, desired, target));
        }
        // Keep delegates (and secure inputs) alive across observer snapshots.
        function reconcile(desired) {
            for (let i = 0; i < desired.length; ++i) {
                const item = desired[i];
                let found = i;
                while (found < count && get(found).entryData.path !== item.path)
                    ++found;
                if (found === count)
                    insert(i, {
                        entryData: item
                    });
                else {
                    if (found !== i)
                        move(found, i, 1);
                    setProperty(i, "entryData", item);
                }
            }
            if (count > desired.length)
                remove(desired.length, count - desired.length);
        }
    }

    Row {
        width: parent.width
        visible: !root.overview && !root.flatBluetooth
        spacing: Style.compactSpacing
        PopupActionRow {
            adwaita: root.adwaita
            id: backButton
            cornerRadius: root.cornerRadius
            animationsEnabled: root.animationsEnabled
            objectName: root.flatBluetooth ? "wirelessLegacyDiscoveryBack" : "wirelessDiscoveryBack"
            text: root.flatBluetooth ? "Back" : "‹"
            compact: true
            implicitHeight: 36
            Accessible.name: "Back"
            onClicked: {
                const reason = backButton.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason;
                root.leaveDiscovery(reason);
            }
        }
        SelectableLabel {
            width: parent.width - x
            anchors.verticalCenter: parent.verticalCenter
            text: "Pair device"
            font.pixelSize: Style.headingSize
            color: root.foreground
        }
    }
    PopupListSurface {
        objectName: "wirelessAdapters"
        width: parent.width
        visible: root.overview && root.adapters.length > 1
        framed: !root.flatBluetooth
        contentItem: Column {
            Repeater {
                model: root.adapters
                delegate: PopupActionRow {
                    adwaita: root.adwaita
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
        color: root.secondary
        font.pixelSize: Style.secondarySize
    }
    Item {
        id: pinnedInventory
        width: root.width
        implicitHeight: inventoryChrome.implicitHeight
        visible: root.fixedInventoryChrome
    }
    // Only this unanchored wrapper participates in the Column's layout.
    Item {
        id: inventoryFrame
        objectName: "bluetoothInventoryFrame"
        implicitWidth: inventory.implicitWidth
        implicitHeight: inventory.implicitHeight
        width: inventory.width
        visible: root.flatBluetooth ? root.nearbyView : !root.confirmedOff && (rows.count > 0 || root.inventoryEmpty)
    }
    Flickable {
        id: inventory
        parent: inventoryFrame
        PopupEdgeFade {
            view: inventory
        }
        objectName: "bluetoothInventory"
        // Reserve both feedback margins without moving the device content lanes.
        x: root.flatBluetooth ? Style.popupFeedbackClearance - (root.adwaita ? Style.wirelessFrameInset : Style.outerInset) : 0
        width: root.width - 2 * x
        implicitHeight: root.flatBluetooth ? Math.min(contentHeight, root.maximumInventoryHeight) : contentHeight
        contentHeight: inventoryRows.implicitHeight
        contentWidth: width
        Accessible.name: "Devices"
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        onContentHeightChanged: contentY = Math.max(0, Math.min(contentY, contentHeight - height))
        TouchpadScrollController {
            id: inventoryTouchpad
            flickable: inventory
            enabled: inventory.interactive
        }
        Controls.ScrollBar.vertical: PopupScrollIndicator {
            adwaita: root.adwaita
            id: inventoryScrollbar
            view: inventory
            objectName: "bluetoothInventoryScrollbar"
            width: 8
        }
        Connections {
            target: inventory ? inventory.Window.window : null
            function onActiveFocusItemChanged() { root.revealFocus(); }
        }
        Column {
            id: inventoryRows
            x: -inventory.x
            width: root.flatBluetooth ? root.width : inventory.width - (inventory.interactive ? inventoryScrollbar.width + Style.compactSpacing : 0)
            spacing: root.nearbyView ? 0 : root.flatBluetooth ? Style.smallSpacing : root.spacing
            Item {
                id: inventoryChromeSlot
                width: parent.width
                implicitHeight: inventoryChrome.implicitHeight
                visible: !root.fixedInventoryChrome
            }
            Column {
                id: inventoryChrome
                parent: root.fixedInventoryChrome ? pinnedInventory : inventoryChromeSlot
                width: root.flatBluetooth ? root.width : inventoryRows.width
                spacing: root.nearbyView ? 0 : inventoryRows.spacing
                AdwaitaGroup {
                    adwaita: root.adwaita
                    outline: adwaita?.light ? adwaita.ink(0.12) : "transparent"
                    padding: 0
                    visible: knownRows.count > 0
                    width: parent.width
                    spacing: 0
                    HoverHandler {
                        id: knownHover
                        enabled: root.nearbyView && knownRows.count > 0
                        margin: 16
                    }
                    Repeater {
                        id: knownRepeater
                        model: knownRows
                        delegate: EntryRow {}
                    }
                }
                Item {
                    width: parent.width
                    height: Style.wirelessSectionGap
                    visible: root.nearbyView && knownRows.count > 0
                }
                Item {
                    width: parent.width
                    implicitHeight: Math.max(availableHeading.implicitHeight, refreshCommand.visible ? refreshCommand.implicitHeight : 0)
                    visible: root.nearbyView || root.showAvailable
                    SelectableLabel {
                        id: availableHeading
                        objectName: "wirelessSection-Available"
                        x: root.flatBluetooth ? 0 : Style.innerInset
                        width: parent.width - 2 * x - (refreshCommand.visible ? refreshCommand.width + refreshCommand.anchors.rightMargin + Style.compactSpacing : 0)
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.flatBluetooth ? "Nearby devices" : !root.controller || !root.controller.ready ? "Unavailable" : root.adapter && root.adapter.scanning ? "Searching for devices…" : "Available"
                        color: root.flatBluetooth ? root.foreground : root.secondary
                        font.pixelSize: root.flatBluetooth ? Style.groupHeadingSize : Style.secondarySize
                        font.weight: root.flatBluetooth ? Style.groupHeadingWeight : Font.Normal
                    }
                    PopupDetailCommand {
                        id: refreshCommand
                        adwaita: root.adwaita
                        objectName: "bluetoothRefresh"
                        anchors.right: parent.right
                        anchors.rightMargin: root.adwaita ? Style.wirelessActionInset : 0
                        anchors.verticalCenter: parent.verticalCenter
                        tier: "quiet"
                        visible: root.flatBluetooth
                        width: Math.min(implicitWidth, parent.width * 0.55)
                        cornerScale: root.detailCornerScale
                        animationsEnabled: root.animationsEnabled
                        text: "Refresh"
                        pending: root.searching || root.rowWritePending
                        pendingText: "Searching…"
                        label.text: searchPending.marked || root.searchObserved && !root.ownSearch ? "Searching…" : "Refresh"
                        Accessible.name: "Refresh"
                        enabled: root.ownsLease && root.powered
                        Accessible.description: root.rowWritePending ? root.waitingReason : root.searching ? "Searching…" : "Search for devices"
                        label.color: root.rowWritePending && root.operationMarked ? root.adwaita?.disabled ?? PopupStyle.disabledText : textColor
                        onClicked: if (root.actionable && !root.searching && root.powered)
                            root.request("scan", root.adapterPath, null)
                    }
                }
                SelectableLabel {
                    objectName: "bluetoothSearchStatus"
                    visible: root.nearbyView && !!text
                    text: root.searchStatus
                    width: parent.width
                    font.pixelSize: Style.quietSize
                    color: root.searchError ? root.errorColor : root.secondary
                }
                Item {
                    width: parent.width
                    height: Style.wirelessHeadingGap
                    visible: !!root.adwaita && root.nearbyView
                }
            }
            Item {
                x: root.flatBluetooth ? 0 : Style.innerInset
                width: parent.width - 2 * x
                visible: root.inventoryEmpty || root.nearbyView && !rows.count && !root.searchStatus
                height: nearbyEmpty.implicitHeight
                SelectableLabel {
                    id: nearbyEmpty
                    objectName: "wirelessEmptyInventory"
                    visible: root.inventoryEmpty
                    width: parent.width
                    text: root.flatBluetooth ? "No nearby devices listed" : "No devices found"
                    color: root.secondary
                    font.pixelSize: Style.quietSize
                    activeFocusOnTab: false
                }
            }
            Column {
                width: parent.width
                HoverHandler {
                    id: inventoryHover
                    enabled: root.nearbyView && rows.count > 0
                    margin: 16
                }
                Repeater {
                    id: rowRepeater
                    model: rows
                    delegate: EntryRow {}
                }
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
        width: parent.width
        visible: !root.confirmedOff
        spacing: root.flatBluetooth ? 0 : Style.compactSpacing
        readonly property var rowControl: entryControl
        Rectangle {
            width: parent.width
            height: 1
            visible: entryRow.index > 0 && entryRow.entryData.nearby !== true
                && (!!root.adwaita || root.flatBluetooth && !entryRow.entryData.firstSaved)
            color: root.adwaita?.separator ?? PopupStyle.popupEdge
        }
        SelectableLabel {
            width: parent.width
            visible: !root.adwaita && entryRow.entryData.firstSaved === true
            topPadding: entryRow.index > 0 ? Style.spaceRelated : 0
            text: "Saved devices"
            font.pixelSize: Style.groupHeadingSize
            font.weight: Style.groupHeadingWeight
            color: root.foreground
            activeFocusOnTab: false
        }
        WirelessEntry {
            id: entryControl
            focusPolicy: !nearby || entry.departed ? Qt.NoFocus : entryRow.index === root.nearbyIndex ? Qt.StrongFocus : Qt.ClickFocus
            onActiveFocusChanged: if (activeFocus && nearby)
                root.nearbyIndex = entryRow.index
            animationsEnabled: root.animationsEnabled
            width: parent.width
            controls: root
            entry: entryRow.entryData
        }
    }
    PopupActionRow {
        adwaita: root.adwaita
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
        text: root.showAvailable ? (root.controller && root.controller.discovering ? "Stop searching" : "Refresh") : "Pair device"
        trailingComponent: root.overview ? navigationChevron : null
        // Entering the list is navigation; only Refresh/Stop searching is a write.
        enabled: root.overview || (root.actionable && root.powered)
        onClicked: {
            const entering = !root.showAvailable;
            root.selectedPath = "";
            root.showSaved = false;
            root.showAvailable = true;
            if (!entering && root.actionable && root.powered)
                root.request(root.controller.discovering ? "stopScan" : "scan", root.adapterPath, null);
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
        color: root.flatBluetooth ? root.errorColor : root.foreground
        font.pixelSize: Style.secondarySize
        wrapMode: Text.Wrap
    }
}
