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
    property real detailCornerScale: PopupStyle.cornerScale
    property bool savedExpanded: true
    property real maximumInventoryHeight: Style.popupListMaximumHeight
    property Component footerComponent: null
    readonly property bool flatBluetooth: flatPresentation && bluetooth
    property var leaseController: null
    property var lastSnapshot: ({
            adapters: [],
            entries: []
        })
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
    property bool navigationScanRequested: false
    onShowAvailableChanged: {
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
    property real lastPointerAt: 0
    property point lastPointerPosition: Qt.point(0, 0)
    property string groupIdentity: ""
    readonly property var platformHints: Qt.styleHints
    readonly property string runningVerb: powerChanging ? powerStatus : ({
            connect: "Connecting",
            disconnect: "Disconnecting",
            forget: "Forgetting",
            trust: retainedEntry && retainedEntry.trusted ? "Removing trust from" : "Trusting",
            pair: "Pairing"
        }[operationAction] || "Working")
    readonly property string waitingReason: powerChanging ? "Waiting: " + powerStatus : "Waiting: " + runningVerb + (retainedEntry ? " " + retainedEntry.name : "")
    readonly property bool operationMarked: operationPending.marked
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
    readonly property var observedSnapshot: controller && controller.ready ? controller.snapshot : flatBluetooth && controller ? lastSnapshot : ({
            adapters: [],
            entries: []
        })
    onObservedSnapshotChanged: {
        if (controller && controller.ready)
            lastSnapshot = controller.snapshot;
    }
    readonly property var adapters: observedSnapshot.adapters
    readonly property var adapter: adapters.find(item => item.path === adapterPath) || null
    readonly property var entries: observedSnapshot.entries.filter(item => item.adapter === adapterPath)
    onEntriesChanged: {
        if (flatBluetooth && controller && controller.ready) {
            if (retainedEntry && !entries.some(item => item.path === retainedEntry.path))
                clearTarget();
            if (selectedPath && !entries.some(item => item.path === selectedPath)) {
                selectedPath = "";
                selectedAnchor = null;
            }
        }
    }
    readonly property var prompt: controller && ownsLease && controller.ready && controller.prompt && controller.prompt.lease === lease && controller.prompt.requestId === operationRequestId && retainedEntry && (!flatBluetooth || (controller.requestId === operationRequestId && retainedEntry.path === operationTarget && retainedEntry.adapter === adapterPath && entries.some(item => item.path === operationTarget))) ? controller.prompt : null
    readonly property string actionError: connectionError || (controller && ownsLease && operationRequestId >= 0 && controller.requestId === operationRequestId && controller.errorText ? (controller.ready ? controller.errorText : "Change not confirmed. Retry when available.") : "")
    readonly property bool actionable: !!controller && ownsLease && controller.ready && !controller.busy && !("pending" in controller && controller.pending) && (!flatBluetooth || observedPower !== null)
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
    readonly property var observedPower: controller && controller.ready && adapter && typeof adapter.powered === "boolean" ? adapter.powered : null
    readonly property var shownPower: bluetooth && controller && controller.powerIntent !== undefined && controller.powerIntent !== null ? controller.powerIntent : observedPower
    readonly property bool powerChanging: bluetooth && controller && controller.powerIntent !== undefined && controller.powerIntent !== null
    readonly property string powerStatus: powerChanging ? shownPower ? "Turning on…" : "Turning off…" : status === "Off" ? "" : status
    readonly property bool confirmedOff: flatBluetooth && observedPower === false
    onConfirmedOffChanged: {
        if (confirmedOff) {
            const restoreFocus = showAvailable || !!prompt || !!confirmation || !!selectedPath;
            clearTarget();
            showAvailable = false;
            showSaved = false;
            if (restoreFocus)
                Qt.callLater(() => (advancedLoader.item as Item)?.forceActiveFocus(Qt.OtherFocusReason));
            viewChanged();
        }
    }
    readonly property bool powerReady: bluetooth ? !!controller && ownsLease && controller.ready && !!adapter && observedPower !== null : actionable && !!adapter && (!flatBluetooth || observedPower !== null)
    readonly property bool powered: flatBluetooth ? observedPower === true : !!adapter && adapter.powered
    readonly property string status: flatBluetooth && (!controller || !controller.ready || observedPower === null) ? "Unknown" : !adapter ? "Unavailable" : !powered ? "Off" : entries.some(item => item.connected) ? (bluetooth ? "On · " + entries.filter(item => item.connected).length + " connected" : "Connected") : "On"
    readonly property var displayedEntries: {
        let rows = entries.filter(item => showAvailable ? !item.saved && !item.connected : showSaved ? item.saved && !item.connected : item.connected || (bluetooth && item.saved));
        if (flatBluetooth && overview)
            rows = rows.filter(item => item.connected).concat(rows.filter(item => !item.connected));
        if (controller && ownsLease && controller.ready && retainedEntry && (prompt || controller.busy || confirmation) && !rows.some(item => item.path === retainedEntry.path))
            rows = rows.concat([retainedEntry]);
        return rows;
    }
    property string promptIdentity: ""
    signal clearSecrets
    signal viewChanged
    spacing: flatBluetooth ? Style.popupSectionSpacing : !bluetooth && !overview ? Style.smallSpacing : Style.spacing
    visible: controller !== null
    onAdaptersChanged: chooseAdapter()
    onDisplayedEntriesChanged: syncEntries()
    onOverviewChanged: {
        inventoryTouchpad.stop();
        inventory.contentY = 0;
        viewChanged();
    }
    onControllerChanged: {
        if (flatBluetooth && leaseController && leaseController !== controller) {
            closed();
            lastSnapshot = controller && controller.ready ? controller.snapshot : {
                adapters: [],
                entries: []
            };
        }
    }
    onOwnsLeaseChanged: {
        if (!ownsLease) {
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
        const identity = displayedEntries.map(item => item.path + ":" + item.connected).join("|");
        if (flatBluetooth && groupIdentity && groupIdentity !== identity && ["connect", "disconnect"].includes(operationAction) && Date.now() - lastPointerAt < platformHints.mouseDoubleClickInterval) {
            regroupGuard.interval = Math.max(1, lastPointerAt + platformHints.mouseDoubleClickInterval - Date.now());
            regroupGuard.restart();
        }
        groupIdentity = identity;
        // Keep delegates (and secure inputs) alive across observer snapshots.
        for (let i = 0; i < displayedEntries.length; ++i) {
            const item = displayedEntries[i];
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
        if (rows.count > displayedEntries.length)
            rows.remove(displayedEntries.length, rows.count - displayedEntries.length);
    }
    function recordPointer(item, position) {
        if (!regroupGuard.running) {
            lastPointerAt = Date.now();
            lastPointerPosition = item.mapToItem(inventory, position.x, position.y);
        }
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
        cancelOperation();
        operationAnchor = null;
        retainedEntry = null;
        operationRequestId = -1;
        confirmation = null;
        selectedPath = "";
        showAvailable = false;
        if (flatBluetooth)
            Qt.callLater(() => (pairCommand.visible ? pairCommand : advancedLoader.item as Item)?.forceActiveFocus(reason));
        else
            discoveryButton.forceActiveFocus(reason);
    }
    function request(action, target, value) {
        if (action === "connect" && scanPending && !queuedConnect && entries.some(item => item.path === target)) {
            queuedConnect = target;
            retainedEntry = entries.find(item => item.path === target);
            connectionError = "";
            return;
        }
        if (!actionable || !adapters.concat(entries).some(item => item.path === target))
            return;
        connectionError = "";
        if (!flatBluetooth || (confirmation && confirmation.target === target)) {
            confirmation = null;
            confirmationAnchor = null;
        }
        clearSecrets();
        cancelRequested = false;
        retainedEntry = entries.find(item => item.path === target) || null;
        operationTarget = target;
        operationAction = action;
        controller.request(action, target, value, lease);
        operationRequestId = controller.requestId;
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
        target: root.controller
        function onReadyChanged() {
            if (root.flatBluetooth && !root.controller.ready)
                root.clearTarget();
            if (!root.controller.ready && root.queuedConnect) {
                root.queuedConnect = "";
                root.connectionError = "Could not connect. Wi-Fi is unavailable.";
                console.warn("harmony-panel: queued Wi-Fi connection lost controller");
            }
        }
        function onBusyChanged() {
            if (root.queuedConnect)
                return;
            // Successful requests stop owning feedback; a later background read
            // failure must not be presented as that action's failure.
            if (root.controller && root.ownsLease && root.controller.ready && !root.controller.busy && !root.controller.errorText && root.controller.requestId === root.operationRequestId) {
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
        visible: !root.overview
        spacing: Style.compactSpacing
        PopupActionRow {
            id: backButton
            cornerRadius: root.cornerRadius
            animationsEnabled: root.animationsEnabled
            objectName: root.showAvailable ? "wirelessDiscoveryBack" : "wirelessSavedBack"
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
        visible: root.flatBluetooth && root.overview && !root.confirmedOff && (!root.controller || !root.controller.ready || !!root.adapter)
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
                root.selectedPath = "";
                root.showSaved = false;
                root.showAvailable = true;
                backButton.forceActiveFocus(reason);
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
            width: parent.width - 2 * x - (refreshCommand.visible ? refreshCommand.width + Style.compactSpacing : 0)
            anchors.verticalCenter: parent.verticalCenter
            text: root.flatBluetooth && root.observedPower === null ? "Unknown" : !root.controller || !root.controller.ready ? "Unavailable" : root.scanPending || (root.adapter && root.adapter.scanning) ? (root.bluetooth ? "Searching for devices…" : "Scanning…") : "Available"
            color: root.flatBluetooth ? PopupStyle.secondary : Style.secondary
            font.pixelSize: Style.secondarySize
        }
        PopupActionRow {
            id: refreshCommand
            objectName: "bluetoothRefresh"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            compact: true
            visible: root.flatBluetooth
            width: Math.min(implicitWidth, parent.width * 0.55)
            implicitHeight: Math.max(40, contentItem.implicitHeight + topPadding + bottomPadding)
            cornerRadius: root.cornerRadius
            animationsEnabled: root.animationsEnabled
            text: root.controller && root.controller.discovering ? "Stop searching" : "Refresh"
            enabled: root.actionable && root.observedPower === true
            onClicked: root.request(root.controller.discovering ? "stopScan" : "scan", root.adapterPath, null)
        }
    }
    // Only this unanchored wrapper participates in the Column's layout.
    Item {
        id: inventoryFrame
        objectName: "bluetoothInventoryFrame"
        implicitWidth: inventory.implicitWidth
        implicitHeight: inventory.implicitHeight
        width: inventory.width
        visible: !root.confirmedOff && (root.displayedEntries.length > 0 || (root.flatBluetooth && root.overview && !!root.controller && root.controller.ready && root.observedPower === true) || root.inventoryEmpty)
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
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        MouseArea {
            parent: inventory
            anchors.fill: parent
            z: 100
            enabled: regroupGuard.running
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                const distance = root.platformHints.mouseDoubleClickDistance;
                mouse.accepted = Math.abs(mouse.x - root.lastPointerPosition.x) <= distance && Math.abs(mouse.y - root.lastPointerPosition.y) <= distance;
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
            target: inventory.Window.window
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
            spacing: root.flatBluetooth ? Style.smallSpacing : root.spacing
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
                model: rows
                delegate: Column {
                    id: entryRow
                    required property var entryData
                    required property int index
                    width: inventoryRows.width
                    visible: !root.confirmedOff
                    spacing: root.flatBluetooth ? 0 : Style.compactSpacing
                    readonly property bool savedRow: root.flatBluetooth && root.overview && entryData.saved && !entryData.connected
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
                            animationsEnabled: root.animationsEnabled
                            width: parent.width
                            controls: root
                            entry: entryRow.entryData
                        }
                    }
                }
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
        visible: root.flatBluetooth && (root.overview || root.showAvailable)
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
        visible: !!text && !root.displayedEntries.some(item => item.path === root.operationTarget)
        text: root.actionError
        color: root.flatBluetooth ? PopupStyle.error : Style.foreground
        font.pixelSize: Style.secondarySize
        wrapMode: Text.Wrap
    }
}
