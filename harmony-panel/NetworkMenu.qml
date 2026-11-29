pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "components"
import "components/PanelStyle.js" as Style

Control {
    id: root
    property bool animationsEnabled: true
    // Networks are listed inline, so the content has no depth to travel.
    readonly property string contentTransitionKey: "network"
    property string contentTransitionDirection: "replace"
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property var networkState: ({
            connections: [],
            primaryInterface: ""
        })
    property string iconProfile: "ripple"
    property string errorText: ""
    property string failure: ""
    property var controller: null
    property var portalProbe: null
    property var vpnState: null
    property bool signInFailed: false
    readonly property bool portalRequired: !!portalProbe && portalProbe.state === "portal" && !!wifiSsid && portalProbe.networkInterface === (networkActions.adapter ? networkActions.adapter.name : monitorWifi ? monitorWifi.interface : "") && portalProbe.associations[portalProbe.networkInterface]?.name === wifiSsid
    readonly property bool exitNodeActive: !!vpnState && vpnState.available && !!vpnState.snapshot?.exitNode && ["connected", "connecting"].includes(vpnState.snapshot.tailscale)
    signal closePopupRequested
    property Item popupHost: Overlay.overlay
    property int navigationFocusReason: Qt.OtherFocusReason
    property bool advancedDispatched: false
    property string lastEntryKey: ""
    property Item credentialHost: null
    readonly property var password: credentials.field
    readonly property alias actions: networkActions
    readonly property alias wifiDetails: wifiDetails
    readonly property PopupOverflow overflowMenu: header.loadedTrailing as PopupOverflow
    // Row menus (Forget network) must join the popup's input region to take clicks.
    property PopupOverflow openRowMenu: null
    readonly property Item dropdownSurface: (overflowMenu ? overflowMenu.dropdownSurface : null) || (openRowMenu ? openRowMenu.dropdownSurface : null)
    readonly property bool picking: networkActions.page === "nearby"
    readonly property var connections: networkState.connections || []
    readonly property bool observationsCurrent: networkState.available !== false
    readonly property bool wirelessCurrent: !!controller && controller.ready
    readonly property bool controlsUnavailable: !!controller && controller.unavailable === true
    readonly property bool noAdapter: wirelessCurrent && !networkActions.adapter
    readonly property bool powerBlocked: wirelessCurrent && !!networkActions.adapter && ["soft", "hard", "both"].includes(networkActions.adapter.blocked)
    readonly property bool confirmedOff: wirelessCurrent && !!networkActions.adapter && networkActions.adapter.powered === false
    readonly property bool powerOffPending: networkActions.pending && networkActions.shownPower === false
    readonly property var monitorWifi: observationsCurrent ? connections.find(c => c.kind === "wifi" && (!networkActions.adapter || c.interface === networkActions.adapter.name)) || null : null
    readonly property var stationEntry: wirelessCurrent && networkActions.adapter ? networkActions.entries.find(e => e.path === networkActions.adapter.network) || null : null
    readonly property bool stationConnected: wirelessCurrent && !!networkActions.adapter && (networkActions.adapter.connected === true || networkActions.adapter.state === "roaming")
    readonly property bool stationJoining: wirelessCurrent && !!networkActions.adapter && networkActions.adapter.state === "connecting"
    readonly property var wifiConnection: {
        if (retainingJoinPresentation)
            return joinPresentation.connection;
        if (noAdapter || confirmedOff || powerBlocked || !observationsCurrent)
            return null;
        if (disconnectPending)
            return disconnectRequest.connection;
        if (!monitorWifi)
            return null;
        return !wirelessCurrent || stationConnected && stationEntry && stationEntry.name === monitorWifi.ssid ? monitorWifi : null;
    }
    readonly property string wifiSsid: {
        if (retainingJoinPresentation)
            return joinPresentation.ssid;
        if (noAdapter || confirmedOff || powerBlocked)
            return "";
        if (disconnectPending && wirelessCurrent)
            return disconnectRequest.ssid;
        if (wirelessCurrent)
            return stationConnected && stationEntry && stationEntry.connected === true ? stationEntry.name : "";
        return monitorWifi ? monitorWifi.ssid : "";
    }
    readonly property string wifiPhase: {
        if (networkActions.pending)
            return networkActions.shownPower ? qsTr("Turning on…") : qsTr("Turning off…");
        if (retainingJoinPresentation)
            return joinPresentation.phase;
        if (stationJoining)
            return qsTr("Joining…");
        if (powerBlocked)
            return qsTr("Blocked");
        if (wirelessCurrent && !noAdapter && !confirmedOff && !stationConnected)
            return qsTr("Disconnected");
        if (portalRequired)
            return qsTr("Sign-in required");
        if (wifiConnection)
            return badge(wifiConnection);
        return !controller && observationsCurrent && !monitorWifi ? qsTr("Disconnected") : "";
    }
    readonly property string overviewCommand: noAdapter || powerBlocked && networkActions.adapter.blocked !== "soft" ? "" : powerBlocked ? qsTr("Unblock in Network settings") : !controller || controlsUnavailable ? qsTr("Open Network settings") : ""
    readonly property string connectionKey: JSON.stringify(connections.filter(c => c.kind === "ethernet" || c.kind === "other").map(c => JSON.stringify([c.kind, c.interface])).sort())
    property var disconnectRequest: null
    property string disconnectError: ""
    property string disconnectErrorSsid: ""
    property string powerFailure: ""
    property bool powerAttemptValue: false
    property bool powerRadioUnavailable: false
    property string announcement: ""
    readonly property bool portalStatusVisible: wifiPhase === qsTr("Sign-in required")
    onPortalStatusVisibleChanged: {
        if (portalStatusVisible) {
            announcement = qsTr("Wi-Fi needs sign-in");
            root.Accessible.announce(announcement);
        }
    }
    readonly property bool disconnectPending: !!disconnectRequest && !!controller && networkActions.ownsLease && controller.requestId === disconnectRequest.id && (controller.busy || controller.pending)
    property bool disconnectFocused: false
    // Only confirmed, non-sensitive summary paint may outlive its logical identity.
    property var summaryRecord: ({data: {kind: "wifi", ssid: ""}, path: "", current: false, status: ""})
    property var joinPresentation: null
    readonly property bool retainingJoinPresentation: !!joinPresentation && !!controller && !!networkActions.connectionContext && networkActions.connectionPending && !networkActions.localCredentialPrompt && networkActions.ownsLease && wirelessCurrent && observationsCurrent && !controlsUnavailable && !noAdapter && !confirmedOff && !powerBlocked && networkActions.connectionContext.owner === joinPresentation.owner && networkActions.connectionContext.requestId === joinPresentation.requestId && networkActions.adapterPath === joinPresentation.adapter && !(stationConnected && stationEntry && stationEntry.connected === true && networkActions.adapter.network === networkActions.connectionContext.path)
    readonly property bool canDisconnectDisplayed: networkActions.canDisconnect && stationConnected && !!stationEntry && stationEntry.connected === true && wifiSsid === stationEntry.name
    function cacheJoinPresentation(context) {
        if (!context || context.outcome || !controller || context.requestId !== controller.requestId) {
            joinPresentation = null;
            return;
        }
        if (joinPresentation && joinPresentation.owner === context.owner && joinPresentation.requestId === context.requestId)
            return;
        const previous = joinPresentation && joinPresentation.owner === context.owner && joinPresentation.adapter === context.adapter ? joinPresentation : null;
        const record = previous ? previous.record : summaryRecord;
        const shown = previous ? previous.shown : summaryShown;
        joinPresentation = {
            owner: context.owner, requestId: context.requestId, adapter: context.adapter,
            shown: shown, record: record, ssid: shown ? record.data.ssid : "",
            connection: shown && record.current ? record.data : null,
            phase: previous ? previous.phase : wifiPhase
        };
    }
    onRetainingJoinPresentationChanged: Qt.callLater(updateSummary)
    property bool summaryShown: false
    property bool summaryMotion: false
    property bool outcomeReflow: false
    property var layoutOutcome: null
    property var confirmedOutcome: null
    function settleInventoryMoves() {
        if (!nearbyNetworks)
            return;
        for (const row of nearbyRows())
            row.settleMove();
    }
    function stopOutcomeMotion() {
        summaryMotion = false;
        outcomeReflow = false;
        layoutOutcome = null;
        confirmedOutcome = null;
        settleInventoryMoves();
    }
    function validOutcome(outcome) {
        return !!outcome && !!controller && networkActions.ownsLease && outcome.owner === networkActions.owner && outcome.adapter === networkActions.adapterPath && outcome.requestId === controller.requestId && wirelessCurrent && observationsCurrent && !controlsUnavailable && !noAdapter && !powerBlocked && !controller.errorCode && !controller.errorText && (outcome.connected || networkActions.adapter.connected === false);
    }
    function ownedSummaryChange() {
        if (!controller || !networkActions.ownsLease || !wirelessCurrent || !observationsCurrent || controlsUnavailable || controller.errorCode || controller.errorText || noAdapter || confirmedOff || powerBlocked)
            return false;
        const context = networkActions.connectionContext;
        if (wifiSsid && context && !context.outcome && networkActions.validContext() && context.requestId === controller.requestId && networkActions.adapter.network === context.path && stationEntry && stationEntry.connected === true)
            return true;
        const request = disconnectRequest;
        return !wifiSsid && !!request && request.owner === networkActions.owner && request.adapter === networkActions.adapterPath && request.id === controller.requestId && !disconnectPending && !stationConnected && networkActions.adapter.connected === false;
    }
    function updateSummary(syncInventory) {
        if (retainingJoinPresentation) {
            summaryShown = joinPresentation.shown;
            summaryRecord = joinPresentation.record;
            return;
        }
        const shown = wifiSsid.length > 0;
        const changed = shown !== summaryShown || shown && summaryRecord.data.ssid !== wifiSsid;
        if (changed) {
            const settled = confirmedOutcome;
            summaryMotion = networkActions.opened && (ownedSummaryChange() || validOutcome(settled) && settled.connected === shown);
            if (summaryMotion) {
                layoutOutcome = {path: shown ? networkActions.adapter.network : disconnectRequest ? disconnectRequest.path : settled.path, connected: shown, owner: networkActions.owner, adapter: networkActions.adapterPath, requestId: controller.requestId};
            } else
                layoutOutcome = null;
            confirmedOutcome = null;
            // Identity replacements discard the old subject immediately.
            if (shown && summaryShown && summaryRecord.data.ssid !== wifiSsid) {
                const animate = summaryMotion;
                summaryMotion = false;
                summaryFade.stop();
                wifiDetails.opacity = animate && animationsEnabled ? 0 : 1;
                summaryMotion = animate;
                wifiDetails.opacity = Qt.binding(() => root.summaryShown ? 1 : 0);
            }
            summaryShown = shown;
            if (!shown)
                wifiDetails.expanded = false;
        }
        if (shown)
            summaryRecord = {
                data: Object.assign({}, wifiConnection || {kind: "wifi"}, {ssid: wifiSsid}),
                path: networkActions.adapter ? networkActions.adapter.network : "",
                current: !!wifiConnection,
                status: stationJoining ? qsTr("Joining…") : !wifiConnection ? qsTr("Details unknown") : ""
            };
        if (changed && summaryMotion && syncInventory !== false)
            syncNearby();
    }
    onWifiSsidChanged: Qt.callLater(updateSummary)
    onWifiConnectionChanged: Qt.callLater(updateSummary)
    onControllerChanged: stopOutcomeMotion()
    onWirelessCurrentChanged: if (!wirelessCurrent)
        stopOutcomeMotion()
    onObservationsCurrentChanged: if (!observationsCurrent)
        stopOutcomeMotion()
    onControlsUnavailableChanged: if (controlsUnavailable)
        stopOutcomeMotion()
    onNoAdapterChanged: if (noAdapter)
        stopOutcomeMotion()
    onPowerBlockedChanged: if (powerBlocked)
        stopOutcomeMotion()
    onAnimationsEnabledChanged: if (!animationsEnabled) {
        outcomeReflow = false;
        summaryHeight.complete();
        summaryFade.complete();
        settleInventoryMoves();
    }
    property double regroupGuardUntil: 0
    readonly property var platformHints: Qt.styleHints
    readonly property string nearbyKey: JSON.stringify(networkActions.displayedEntries)
    property var nearbyEntries: ({})
    property var signalBands: ({})
    property bool pointerInInventory: inventoryHover.hovered
    property bool menuInInventory: false
    readonly property bool inventoryCurrent: wirelessCurrent && !!networkActions.adapter && networkActions.adapter.powered === true && !powerBlocked && !controlsUnavailable
    readonly property bool inventoryFrozen: pointerInInventory || credentials.showing || menuInInventory || !!forgetTarget
    property string forgetTarget: ""
    property var forgetContext: null
    property var forgetRequest: null
    property string rowFailurePath: ""
    property string rowFailure: ""
    property bool scanOnEntry: false
    property int scanRequestId: -1
    property bool ownScan: false
    property bool sawScan: false
    property string scanFailure: ""
    property double lastChoiceAt: 0
    property int currentRow: 0
    readonly property bool writePending: !!controller && networkActions.ownsLease && (controller.busy || controller.pending)
    readonly property bool forgetPending: !!forgetRequest && writePending && controller.requestId === forgetRequest.id
    readonly property bool commandPending: writePending && networkActions.operation !== "connect"
    readonly property string waitingName: forgetRequest ? forgetRequest.entry.name : networkActions.connectionContext && networkActions.connectionContext.entry ? networkActions.connectionContext.entry.name : disconnectRequest ? disconnectRequest.ssid : ""
    readonly property string waitingVerb: forgetPending ? qsTr("Forgetting") : disconnectPending ? qsTr("Disconnecting") : networkActions.operation === "power" ? qsTr("Changing Wi-Fi power") : qsTr("Joining")
    readonly property string waitingReason: qsTr("Waiting: %1 %2").arg(waitingVerb).arg(waitingName)
    signal actionRequested
    signal viewChanged
    implicitWidth: Style.contentWidth
    implicitHeight: contentItem.implicitHeight
    font.pixelSize: Style.primarySize
    Keys.onEscapePressed: event => event.accepted = handleEscape(Qt.TabFocusReason)

    ListModel {
        id: connectionModel
    }
    ListModel {
        id: nearbyModel
    }
    function syncIdentities(model, keys) {
        for (let i = model.count - 1; i >= 0; i--)
            if (keys.indexOf(model.get(i).identityKey) < 0)
                model.remove(i);
        for (let i = 0; i < keys.length; i++) {
            let existing = i;
            while (existing < model.count && model.get(existing).identityKey !== keys[i])
                existing++;
            if (existing === model.count)
                model.insert(i, {
                    identityKey: keys[i]
                });
            else if (existing !== i)
                model.move(existing, i, 1);
        }
    }
    function syncNearby() {
        const shown = wifiSsid.length > 0;
        if (shown !== summaryShown || shown && summaryRecord.data.ssid !== wifiSsid)
            updateSummary(false);
        const focused = nearbyRows().find(row => row.command.activeFocus);
        let focusedIndex = focused ? nearbyRows().indexOf(focused) : -1;
        // The current network leads the Wi-Fi group, so the list holds only the others.
        const fresh = inventoryCurrent ? networkActions.displayedEntries.filter(e => e.available !== false && ["open", "psk", "8021x"].includes(e.security) && !currentEntry(e)) : [];
        const entries = {};
        const bands = Object.assign({}, signalBands);
        for (const entry of fresh) {
            const signal = currentEntry(entry) && monitorWifi ? monitorWifi.signal : entry.signal;
            const old = bands[entry.path] || 0;
            bands[entry.path] = signal === null || signal === undefined ? 0 : signal >= 67 ? 3 : old === 3 && signal >= 62 ? 3 : signal >= 34 ? 2 : old >= 2 && signal >= 29 ? 2 : 1;
            entries[entry.path] = entry;
        }
        signalBands = bands;
        let paths = fresh.map(e => e.path).sort((a, b) => {
            const rank = e => currentEntry(e) ? 0 : e.saved ? 1 : e.security === "8021x" ? 3 : 2;
            return rank(entries[a]) - rank(entries[b]) || bands[b] - bands[a] || entries[a].name.localeCompare(entries[b].name, undefined, {
                sensitivity: "base"
            }) || a.localeCompare(b);
        });
        const context = networkActions.connectionContext;
        const held = context && networkActions.validContext() ? context.path : rowFailurePath;
        if (inventoryCurrent && inventoryFrozen && nearbyModel.count) {
            const sorted = paths;
            const outcome = validOutcome(layoutOutcome) ? layoutOutcome : null;
            paths = nearbyRows().map(row => row.identity).filter(path => !(outcome && outcome.connected && outcome.path === path) && !currentEntry(nearbyEntries[path]));
            // Your own result may move its subject; scan membership stays frozen.
            if (outcome && !outcome.connected && entries[outcome.path] && !paths.includes(outcome.path))
                paths.splice(Math.max(0, Math.min(paths.length, sorted.indexOf(outcome.path))), 0, outcome.path);
        } else if (inventoryCurrent && held && !currentEntry(networkActions.entries.find(entry => entry.path === held))) {
            const old = nearbyRows().findIndex(row => row.identity === held);
            if (old >= 0) {
                paths = paths.filter(path => path !== held);
                paths.splice(Math.min(old, paths.length), 0, held);
            }
        }
        for (const path of paths)
            if (!entries[path] && nearbyEntries[path])
                entries[path] = Object.assign({}, nearbyEntries[path], {
                    available: path === held
                });
        const keys = paths.map(path => JSON.stringify(path));
        const membershipChanged = keys.length !== nearbyModel.count || keys.some((key, index) => nearbyModel.get(index).identityKey !== key);
        if (membershipChanged) {
            const outcome = layoutOutcome;
            const key = outcome ? JSON.stringify(outcome.path) : "";
            const wasListed = nearbyRows().some(row => row.identityKey === key);
            const listed = keys.includes(key);
            const ownsChange = validOutcome(outcome) && wasListed !== listed && listed !== outcome.connected;
            outcomeReflow = ownsChange && animationsEnabled;
            if (ownsChange || outcome && !validOutcome(outcome))
                layoutOutcome = null;
            if (!outcomeReflow)
                settleInventoryMoves();
        }
        nearbyEntries = entries;
        syncIdentities(nearbyModel, keys);
        nearbyContent.forceLayout();
        // The outcome owns this synchronization only, even if an earlier
        // observation already applied its membership change.
        layoutOutcome = null;
        attachCredentials();
        if (focused) {
            const availableRows = nearbyRows().filter(row => row.entry && row.entry.available !== false);
            const next = availableRows.find(row => row.identity === focused.identity) || availableRows[Math.min(focusedIndex, availableRows.length - 1)];
            if (next)
                next.command.forceActiveFocus(navigationFocusReason);
            else if (overflowMenu)
                overflowMenu.forceActiveFocus(navigationFocusReason);
        }
    }
    function nearbyRows() {
        return Array.from({
            length: nearbyNetworks.count
        }, (_, i) => nearbyNetworks.itemAt(i)).filter(Boolean);
    }
    function currentEntry(entry) {
        return !!entry && (retainingJoinPresentation && joinPresentation.shown && entry.path === joinPresentation.record.path || disconnectPending && entry.path === disconnectRequest.path || entry.connected === true && stationConnected && !!networkActions.adapter && networkActions.adapter.network === entry.path);
    }
    function bandText(entry) {
        return [qsTr("Signal unknown"), qsTr("weak signal"), qsTr("fair signal"), qsTr("strong signal")][signalBands[entry.path] || 0];
    }
    function statusText(entry, width) {
        if (!entry)
            return "";
        let line = currentEntry(entry) ? qsTr("Connected") : entry.saved ? qsTr("Saved") : entry.security === "open" ? qsTr("Open") : entry.security === "psk" ? qsTr("Password required") : qsTr("Enterprise · Needs an iwd profile");
        if (entry.security === "open" && (entry.saved || currentEntry(entry)))
            line += qsTr(" · Open");
        const peers = nearbyRows().filter(row => row.entry && row.identity !== entry.path && elidedName(entry.name, width) === elidedName(row.entry.name, width));
        // Compare the rendered prefix, not a guessed character count.
        if (peers.some(row => row.entry.security === entry.security))
            line += " · " + bandText(entry);
        return line;
    }
    function elidedName(name, width) {
        return nameMetrics.elidedText(name, Text.ElideRight, width);
    }
    function joinFailure(context) {
        if (!context || !context.outcome)
            return "";
        const code = context.code || "Failed";
        return ({
                InProgress: qsTr("Wi-Fi is busy. Try again."),
                PermissionDenied: qsTr("Not allowed by the wireless service."),
                NotConfigured: qsTr("Needs setup outside Harmony."),
                NotSupported: qsTr("Needs setup outside Harmony."),
                NotFound: qsTr("Out of range."),
                NoAgent: qsTr("Could not ask for the password. Try again."),
                NotAvailable: qsTr("Radio unavailable."),
                Aborted: qsTr("Join interrupted. Try again."),
                Deadline: qsTr("Not confirmed yet. It may still connect."),
                Unconfirmed: qsTr("Not confirmed yet. It may still connect."),
                Timeout: qsTr("Not confirmed yet. It may still connect."),
                ServiceRestarted: qsTr("Wi-Fi service restarted. Try again.")
            })[code] || (code === "Failed" && context.passphraseSent ? qsTr("Could not join. Check the password.") : qsTr("Could not join. Try again."));
    }
    function scanWhenReady() {
        if (scanOnEntry && picking && inventoryCurrent && networkActions.idle) {
            scanOnEntry = false;
            refreshNetworks();
        }
    }
    function refreshNetworks() {
        if (!networkActions.idle || !inventoryCurrent || networkActions.scanning)
            return;
        scanFailure = "";
        ownScan = true;
        sawScan = false;
        networkActions.scan();
        scanRequestId = controller.requestId;
    }
    function settlePicker() {
        if (!picking || !controller || !networkActions.ownsLease)
            return;
        if (confirmedOutcome && !writePending) {
            updateSummary();
            confirmedOutcome = null;
        }
        if (forgetRequest && !writePending) {
            const request = forgetRequest;
            forgetRequest = null;
            if (controller.requestId === request.id && wirelessCurrent) {
                const code = controller.errorCode || "";
                rowFailurePath = request.entry.path;
                rowFailure = code || controller.errorText ? code === "PermissionDenied" ? qsTr("Not allowed by the wireless service.") : ["Deadline", "Timeout", "Unconfirmed"].includes(code) ? qsTr("Not confirmed yet.") : code === "ServiceRestarted" ? qsTr("Wi-Fi service restarted. Try again.") : qsTr("Could not forget.") : "";
                if (!rowFailure)
                    rowFailurePath = "";
                finishForget();
                announcement = rowFailure || qsTr("Forgot %1").arg(request.entry.name);
                root.Accessible.announce(announcement);
            }
        }
        scanWhenReady();
        const completed = controller.snapshot.scanCompleted;
        if (ownScan && inventoryCurrent && !networkActions.scanning && completed && completed.lease === networkActions.owner && completed.requestId === scanRequestId && completed.target === networkActions.adapterPath)
            ownScan = false;
        if (!networkActions.scanning && !writePending && controller.requestId === scanRequestId && (!("replyRequestId" in controller) || controller.replyRequestId === scanRequestId) && controller.errorCode) {
            scanFailure = ["Timeout", "Deadline"].includes(controller.errorCode) ? qsTr("Scan timed out") : qsTr("Could not scan");
            ownScan = false;
        }
        attachCredentials();
    }
    function settleJoin() {
        // NetworkActions' queued validation retires this context after settlement.
        const context = networkActions.connectionContext;
        if (!picking || !context || context.outcome || !networkActions.validContext() || !networkActions.ownsLease)
            return;
        if (controller.busy || controller.pending || controller.prompt || controller.errorCode || controller.errorText)
            return;
        if (controller.requestId !== context.requestId || ("replyRequestId" in controller && controller.replyRequestId !== context.requestId))
            return;
        if (!stationConnected || networkActions.adapter.network !== context.path || !stationEntry || stationEntry.connected !== true)
            return;
        updateSummary();
        const name = context.entry.name;
        const pointer = lastChoiceAt;
        credentials.back();
        networkActions.clearConnection();
        if (disconnectPill && disconnectPill.visible)
            disconnectPill.forceActiveFocus(navigationFocusReason);
        regroupGuardUntil = pointer ? pointer + platformHints.mouseDoubleClickInterval : 0;
        announcement = qsTr("Connected to %1").arg(name);
        root.Accessible.announce(announcement);
    }
    function serviceRestarted() {
        if (!picking)
            return;
        credentials.withdraw();
        const path = forgetRequest ? forgetRequest.entry.path : lastEntryKey ? JSON.parse(lastEntryKey) : "";
        if (inventoryCurrent && networkActions.entries.some(entry => entry.path === path && entry.available !== false)) {
            rowFailurePath = path;
            rowFailure = qsTr("Wi-Fi service restarted. Try again.");
            scanFailure = "";
        } else {
            scanFailure = qsTr("Service restarted");
        }
    }
    function finishForget() {
        const row = nearbyRows().find(row => row.identity === forgetTarget);
        if (row)
            row.command.forceActiveFocus(navigationFocusReason);
        forgetTarget = "";
    }
    function beginForget(entry) {
        if (!entry || !entry.saved || entry.available === false || writePending)
            return;
        forgetTarget = entry.path;
        forgetContext = {
            entry: Object.assign({}, entry),
            owner: networkActions.owner,
            adapter: networkActions.adapterPath
        };
        rowFailure = "";
        rowFailurePath = "";
        Qt.callLater(() => {
            const row = nearbyRows().find(row => row.identity === forgetTarget);
            if (row) {
                row.cancelForget.forceActiveFocus(navigationFocusReason);
                revealItem(row.forgetCommand);
            }
        });
    }
    function forgetNetwork(entry) {
        if (!entry || forgetRequest || !networkActions.idle)
            return;
        const context = forgetContext;
        if (!context || context.owner !== networkActions.owner || context.adapter !== networkActions.adapterPath || context.entry.path !== entry.path || context.entry.known !== entry.known || !entry.saved) {
            finishForget();
            return;
        }
        const previous = controller.requestId;
        networkActions.forget(entry.known);
        if (controller.requestId === previous + 1) {
            lastEntryKey = JSON.stringify(entry.path);
            forgetRequest = {
                id: controller.requestId,
                entry: entry
            };
        }
    }
    function forgetCopy(entry) {
        if (!entry)
            return "";
        const current = currentEntry(entry);
        const consequence = entry.security === "open" ? current ? qsTr("This disconnects it, and Wi-Fi stops joining it by itself.") : qsTr("Wi-Fi stops joining it by itself.") : (current ? qsTr("This disconnects it. ") : "") + (entry.security === "8021x" ? qsTr("Its iwd profile is deleted, and only root can set it up again.") : qsTr("Enter its password to join again."));
        return qsTr("Forget %1? ").arg(entry.name) + consequence;
    }
    function escaped(text) {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
    }
    onInventoryFrozenChanged: Qt.callLater(syncNearby)
    onPointerInInventoryChanged: if (!pointerInInventory) {
        for (const row of nearbyRows()) {
            row.credentialSlot.heldHeight = credentials.parent === row.credentialSlot && credentials.showing ? credentials.implicitHeight : 0;
        }
    }
    onInventoryCurrentChanged: {
        if (!inventoryCurrent) {
            menuInInventory = false;
            forgetTarget = "";
            forgetContext = null;
            forgetRequest = null;
            rowFailurePath = "";
            rowFailure = "";
            if (controller && controller.errorCode === "ServiceRestarted")
                scanFailure = qsTr("Service restarted");
        } else {
            if (scanFailure === qsTr("Service restarted"))
                serviceRestarted();
            else if (picking && !ownScan) {
                scanOnEntry = true;
                Qt.callLater(scanWhenReady);
            }
        }
        Qt.callLater(syncNearby);
    }
    onMonitorWifiChanged: Qt.callLater(syncNearby)
    onStationEntryChanged: Qt.callLater(syncNearby)
    onStationConnectedChanged: Qt.callLater(syncNearby)
    onConnectionKeyChanged: Qt.callLater(() => {
        if (root)
            root.syncIdentities(connectionModel, JSON.parse(root.connectionKey));
    })
    onNearbyKeyChanged: Qt.callLater(() => {
        if (root) {
            root.syncNearby();
        }
    })
    onImplicitHeightChanged: Qt.callLater(() => {
        if (root && root.Window.window)
            root.revealItem(root.Window.window.activeFocusItem);
    })
    function reset(keyboard) {
        joinPresentation = null;
        summaryMotion = false;
        confirmedOutcome = null;
        layoutOutcome = null;
        outcomeReflow = false;
        settleInventoryMoves();
        closeDropdown();
        signInFailed = false;
        if (portalProbe)
            portalProbe.opened();
        advancedDispatched = false;
        lastEntryKey = "";
        password.text = "";
        networkActions.open();
        listNetworks();
        disconnectRequest = null;
        disconnectError = "";
        powerFailure = "";
        powerRadioUnavailable = false;
        regroupGuardUntil = 0;
        currentRow = 0;
        rowFailure = "";
        rowFailurePath = "";
        announcement = "";
        navigationFocusReason = keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason;
        root.forceActiveFocus(Qt.OtherFocusReason);
        Qt.callLater(focusSafe);
        viewChanged();
    }
    // Opening lists networks inline and scans once Wi-Fi can.
    function listNetworks() {
        lastEntryKey = "";
        scanFailure = "";
        scanOnEntry = true;
        const previous = controller ? controller.requestId : -1;
        networkActions.openPicker();
        scanOnEntry = !controller || controller.requestId === previous;
        scanRequestId = controller ? controller.requestId : -1;
        ownScan = !scanOnEntry;
        sawScan = false;
        scanWhenReady();
        inventory.contentY = 0;
    }
    function closed() {
        joinPresentation = null;
        summaryMotion = false;
        confirmedOutcome = null;
        layoutOutcome = null;
        outcomeReflow = false;
        settleInventoryMoves();
        closeDropdown();
        scanOnEntry = false;
        forgetTarget = "";
        forgetRequest = null;
        if (credentials)
            credentials.closed();
        networkActions.close();
        disconnectRequest = null;
        disconnectError = "";
        powerFailure = "";
        powerRadioUnavailable = false;
        if (password)
            password.text = "";
    }
    function advanced() {
        if (advancedDispatched)
            return;
        advancedDispatched = true;
        closed();
        actionRequested();
    }
    function closeDropdown() {
        if (overflowMenu)
            overflowMenu.closeDropdown();
        for (const row of nearbyRows())
            row.command.menu.closeDropdown();
    }
    function handleEscape(reason) {
        if (overflowMenu && overflowMenu.handleEscape())
            return true;
        navigationFocusReason = reason === undefined ? Qt.TabFocusReason : reason;
        for (const row of nearbyRows())
            if (row.command.menu.handleEscape())
                return true;
        if (forgetTarget && !forgetPending) {
            finishForget();
            return true;
        }
        if (credentials.showing && !credentials.submitted && credentials.cancel()) {
            return true;
        }
        return false;
    }
    function attachCredentials() {
        let host = null;
        const context = networkActions.connectionContext;
        if (context && networkActions.prompt && networkActions.prompt.kind !== "RequestPassphrase") {
            const path = context.path;
            networkActions.cancel();
            rowFailurePath = path;
            rowFailure = qsTr("Needs setup outside Harmony.");
            return;
        }
        if ((networkActions.prompt || networkActions.submitted) && context && context.path) {
            const key = JSON.stringify(context.path);
            for (let i = 0; i < nearbyNetworks.count; i++) {
                const row = nearbyNetworks.itemAt(i) as NearbyRow;
                if (row && row.identityKey === key) {
                    host = row.credentialSlot;
                    lastEntryKey = key;
                    break;
                }
            }
        }
        // After Cancel the prompt may still be animating closed; holding its height would freeze it.
        if (credentialHost && credentialHost !== host)
            credentialHost.heldHeight = pointerInInventory && credentials.departureReason !== "cancel" ? credentials.height : 0;
        credentialHost = host;
        if (host && !credentials.showing && networkActions.prompt && networkActions.prompt.kind === "RequestPassphrase") {
            credentials.lease = networkActions.owner;
            credentials.requestId = context.requestId;
            credentials.target = context.path;
            credentials.promptId = networkActions.prompt.id;
            credentials.open();
        } else if (!host && credentials.showing)
            credentials.withdraw();
    }
    function focusSafe() {
        if (!networkActions.opened || !visible || !Window.window || !Window.window.visible)
            return;
        if (credentials.showing && networkActions.submitted)
            return;
        // A settled draft's failure event owns focus, not late prompt cleanup.
        if (networkActions.submitted && networkActions.connectionContext && networkActions.connectionContext.outcome)
            return;
        let target = networkActions.prompt && credentialHost && credentials.showing ? password : null;
        if (!target && picking) {
            for (let i = 0; i < nearbyNetworks.count; i++) {
                const row = nearbyNetworks.itemAt(i) as NearbyRow;
                if (row && row.identityKey === lastEntryKey && row.command.enabled) {
                    target = row.command;
                    break;
                }
            }
        }
        if (!target)
            target = chooseCommand.visible ? chooseCommand : wifiPower.visible && wifiPower.enabled && confirmedOff ? wifiPower : overflowMenu;
        if (!target)
            return;
        target.forceActiveFocus(navigationFocusReason);
    }
    function disconnectNetwork() {
        if (!controller || !canDisconnectDisplayed || Date.now() < regroupGuardUntil || powerOffPending)
            return;
        if (networkActions.canInterruptCredentialPrompt && credentialHost) {
            credentials.depart(false, "cancel");
            credentialHost.heldHeight = 0;
        }
        const previous = controller.requestId;
        const ssid = wifiSsid;
        const connection = wifiConnection;
        const path = networkActions.adapter ? networkActions.adapter.network : "";
        const adapter = networkActions.adapterPath;
        networkActions.disconnect();
        if (controller.requestId === previous + 1) {
            disconnectError = "";
            disconnectRequest = {
                id: controller.requestId,
                owner: networkActions.owner,
                path: path,
                adapter: adapter,
                ssid: ssid,
                connection: connection,
                pressedAt: navigationFocusReason === Qt.OtherFocusReason ? Date.now() : 0
            };
        }
    }
    function settleDisconnect() {
        const request = disconnectRequest;
        if (!request || !controller || controller.busy || controller.pending)
            return;
        if (!networkActions.ownsLease || request.owner !== networkActions.owner || request.adapter !== networkActions.adapterPath || request.id !== controller.requestId) {
            disconnectRequest = null;
            return;
        }
        const code = !wirelessCurrent ? "Failed" : controller.errorCode || "";
        if ((code || controller.errorText) && code !== "Cancelled" && code !== "Superseded") {
            disconnectError = code === "PermissionDenied" ? qsTr("Not allowed by the wireless service.") : ["Timeout", "Deadline", "Unconfirmed"].includes(code) ? qsTr("Not confirmed. It may still disconnect.") : code === "ServiceRestarted" ? qsTr("Wi-Fi service restarted. Try again.") : qsTr("Could not disconnect.");
            disconnectErrorSsid = request.ssid;
        } else if (!code && !stationConnected) {
            confirmedOutcome = {path: request.path, connected: false, owner: request.owner, adapter: networkActions.adapterPath, requestId: request.id};
            regroupGuardUntil = request.pressedAt ? request.pressedAt + platformHints.mouseDoubleClickInterval : 0;
            announcement = qsTr("Disconnected from %1").arg(request.ssid);
            root.Accessible.announce(announcement);
            if (disconnectFocused)
                (refresh.visible ? refresh : wifiPower).forceActiveFocus(navigationFocusReason);
        }
        disconnectRequest = null;
        updateSummary();
        disconnectFocused = false;
    }
    Connections {
        target: root.controller
        function onBusyChanged() {
            root.settleDisconnect();
            root.settleJoin();
            Qt.callLater(root.settlePicker);
        }
        function onPendingChanged() {
            root.settleDisconnect();
            root.settleJoin();
            Qt.callLater(root.settlePicker);
        }
        function onSnapshotChanged() {
            Qt.callLater(root.settlePicker);
        }
        function onPromptChanged() {
            root.settleJoin();
        }
        function onErrorCodeChanged() {
            if (root.controller.errorCode === "ServiceRestarted")
                root.serviceRestarted();
            Qt.callLater(root.settlePicker);
        }
        function onPowerIntentChanged() {
            if (typeof root.controller.powerIntent === "boolean")
                root.powerAttemptValue = root.controller.powerIntent;
        }
        function onPowerRequestIdChanged() {
            const controller = root.controller;
            if (controller.powerIntent === false && controller.powerOwner === networkActions.owner && controller.powerTarget === networkActions.adapterPath && controller.powerRequestId === controller.requestId && root.wifiSsid)
                root.confirmedOutcome = {path: networkActions.adapter.network, connected: false, owner: networkActions.owner, adapter: networkActions.adapterPath, requestId: controller.requestId};
        }
        function onRequestIdChanged() {
            root.disconnectError = "";
            root.rowFailure = "";
            root.rowFailurePath = "";
        }
    }
    onDisconnectPendingChanged: if (!disconnectPending && disconnectRequest)
        Qt.callLater(settleDisconnect)
    function revealItem(item) {
        if (!item)
            return;
        let ancestor = item;
        while (ancestor && ancestor !== root)
            ancestor = ancestor.parent;
        if (!ancestor)
            return;
        ancestor = item.parent;
        while (ancestor && ancestor !== root && !(ancestor instanceof Flickable))
            ancestor = ancestor.parent;
        if (ancestor instanceof Flickable) {
            const top = item.mapToItem(ancestor.contentItem, 0, 0).y;
            const inset = Style.scrollEdgeFadeSize;
            ancestor.contentY = Math.max(0, Math.min(ancestor.contentHeight - ancestor.height, top < ancestor.contentY + inset ? top - inset : Math.max(ancestor.contentY, top + item.height + inset - ancestor.height)));
        }
        ancestor = root.parent;
        while (ancestor && !("contentY" in ancestor && "contentHeight" in ancestor))
            ancestor = ancestor.parent;
        const viewport = ancestor as Flickable;
        if (!viewport)
            return;
        const top = item.mapToItem(viewport.contentItem, 0, 0).y;
        const bottom = top + item.height;
        if (top < viewport.contentY)
            viewport.contentY = Math.max(0, top - Style.spaceRelated);
        else if (bottom > viewport.contentY + viewport.height)
            viewport.contentY = Math.min(viewport.contentHeight - viewport.height, bottom - viewport.height + Style.spaceRelated);
    }
    function badge(connection) {
        if (!observationsCurrent || connections.length < 2 || (connection.kind === "wifi" && !wifiConnection))
            return "";
        const families = connection.primaryFamilies || [];
        const divided = connections.some(c => (c.primaryFamilies || []).length && c.interface !== connection.interface);
        if (divided && families.length === 1)
            return families[0] === 4 ? qsTr("Primary IPv4") : qsTr("Primary IPv6");
        return families.length ? qsTr("Primary") : "";
    }
    onVisibleChanged: if (!visible)
        closed()
    Connections {
        target: root.Window.window
        function onActiveFocusItemChanged() {
            const item = root.Window.window.activeFocusItem;
            Qt.callLater(() => {
                if (root && item)
                    root.revealItem(item);
            });
        }
    }
    NetworkActions {
        id: networkActions
        controller: root.controller
        onOwnsLeaseChanged: if (!ownsLease)
            root.stopOutcomeMotion()
        onReadyChanged: if (!ready)
            root.stopOutcomeMotion()
        onClearSecret: if (credentials)
            credentials.closed()
        onSubmittedChanged: if (submitted && credentials.showing) {
            credentials.submitted = true;
            password.deselect();
        }
        onAdapterChanged: if (!adapter && opened)
            Qt.callLater(networkActions.chooseAdapter)
        onAdapterPathChanged: {
            root.stopOutcomeMotion();
            root.lastEntryKey = "";
            root.closeDropdown();
            Qt.callLater(() => {
                if (root) {
                    root.attachCredentials();
                    root.focusSafe();
                }
            });
        }
        onPromptKeyChanged: {
            Qt.callLater(() => {
                if (root) {
                    root.attachCredentials();
                    root.focusSafe();
                }
            });
        }
        onConnectionContextChanged: {
            const context = networkActions.connectionContext;
            root.cacheJoinPresentation(context);
            if (root.credentialHost && context && context.path && credentials.target && context.path !== credentials.target) {
                // An accepted new choice deliberately cancels the old prompt;
                // only background withdrawals keep empty room under the pointer.
                credentials.depart(false, "cancel");
                root.credentialHost.heldHeight = 0;
            }
            Qt.callLater(() => {
                if (root)
                    root.syncNearby();
            });
        }
        onConnectionFailed: requestId => {
            const context = networkActions.connectionContext;
            if (context && networkActions.validContext() && context.requestId === requestId && root.controller.requestId === requestId && (!("replyRequestId" in root.controller) || root.controller.replyRequestId === requestId)) {
                networkActions.connectionContext = Object.assign({}, context, {
                    code: root.controller.errorCode || "",
                    passphraseSent: root.controller.passphraseSent === true
                });
            }
            Qt.callLater(() => {
                if (root && networkActions.connectionContext && networkActions.connectionContext.requestId === requestId) {
                    root.announcement = root.joinFailure(networkActions.connectionContext);
                    root.Accessible.announce(root.announcement);
                }
                if (root && networkActions.submitted && !networkActions.connectionPending && networkActions.connectionContext && networkActions.connectionContext.requestId === requestId && networkActions.connectionContext.outcome) {
                    if (networkActions.connectionContext.code === "ServiceRestarted")
                        credentials.withdraw();
                    else
                        credentials.failed("");
                }
            });
        }
        onRetryPassphrase: id => {
            Qt.callLater(() => {
                if (root && networkActions.prompt && networkActions.prompt.id === id && password.text.length)
                    networkActions.respond(id, password.text);
            });
        }
        onCredentialRejected: {
            credentials.failed("");
            credentials.retry = false;
            credentials.validationText = credentials.validation();
        }
        onLocalErrorChanged: if (localError && !networkActions.connectionContext && root.lastEntryKey) {
            root.rowFailurePath = JSON.parse(root.lastEntryKey);
            root.rowFailure = qsTr("This network changed. Choose it again.");
        }
        onPendingChanged: if (pending) {
            root.powerFailure = "";
            root.powerRadioUnavailable = false;
            root.powerAttemptValue = root.controller.powerIntent === true;
        }
        onPowerErrorChanged: if (powerError) {
            root.powerRadioUnavailable = root.powerAttemptValue && root.controller && root.controller.errorCode === "NotAvailable";
            root.powerFailure = root.powerRadioUnavailable ? qsTr("Could not turn Wi-Fi on: radio unavailable.") : root.powerAttemptValue ? qsTr("Could not turn Wi-Fi on. Try again.") : qsTr("Could not turn Wi-Fi off. Try again.");
        }
    }
    FontMetrics {
        id: nameMetrics
        font.pixelSize: Style.contentSize
    }
    PopupPending {
        id: writeMark
        pending: root.writePending
        animationsEnabled: root.animationsEnabled
    }
    PopupPending {
        id: scanMark
        pending: root.ownScan
        animationsEnabled: root.animationsEnabled
    }
    Connections {
        target: networkActions
        function onIdleChanged() {
            Qt.callLater(root.settlePicker);
        }
        function onScanningChanged() {
            if (networkActions.scanning)
                root.sawScan = true;
            Qt.callLater(root.settlePicker);
        }
    }
    component Copy: Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: PopupStyle.secondary
        font.pixelSize: Style.secondarySize
    }
    component Action: NetworkAction {
        Layout.fillWidth: true
        cornerScale: root.cornerScale
        animationsEnabled: root.animationsEnabled
        onPressed: root.navigationFocusReason = visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason
        onKeyboardActivated: root.navigationFocusReason = Qt.TabFocusReason
    }
    component NearbyRow: ColumnLayout {
        id: row
        required property string identityKey
        readonly property var identity: JSON.parse(identityKey)
        readonly property var entry: root.nearbyEntries[identity] || null
        readonly property bool pending: networkActions.connectionPending && !!networkActions.connectionContext && networkActions.connectionContext.path === identity
        readonly property alias credentialSlot: entryCredentials
        readonly property alias command: command
        readonly property alias cancelForget: cancelForget
        readonly property alias forgetCommand: forgetCommand
        objectName: "nearbyRow"
        Layout.fillWidth: true
        spacing: 0
        // Disclosure and feedback geometry already owns its motion (or jumps).
        onImplicitHeightChanged: if (entry && rowReady) {
            root.outcomeReflow = false;
            root.settleInventoryMoves();
        }
        property bool rowReady: false
        Component.onCompleted: Qt.callLater(() => {
            if (row)
                row.rowReady = true;
        })
        function shiftTo(destination) {
            rowMove.stop();
            rowMove.to = destination;
            rowMove.start();
        }
        function settleMove() {
            rowMove.complete();
        }
        NumberAnimation {
            id: rowMove
            target: row
            property: "y"
            duration: Style.shiftMotionDuration
            easing.type: Easing.OutCubic
        }
        readonly property bool prompting: credentials.showing && root.credentialHost === entryCredentials
        PopupListRow {
            id: command
            objectName: "nearbyEntry"
            Layout.fillWidth: true
            variant: "option"
            implicitHeight: Math.max(53.2, baseHeight)
            // While its prompt is open, the row and prompt share one card the width of the row highlight.
            Rectangle {
                objectName: "credentialCard"
                z: -2
                x: -Style.popupQuietPaintInsetX
                width: command.width + 2 * Style.popupQuietPaintInsetX
                height: row.height
                radius: Style.popupInnerRadius * command.cornerScale
                // A quiet tone, so hover and focus paint inside the card stay legible.
                color: PopupStyle.translucent(PopupStyle.foreground, 0.04)
                visible: row.prompting || entryCredentials.implicitHeight > 0 || root.forgetTarget === row.identity
            }
            animationsEnabled: root.animationsEnabled
            cornerScale: root.cornerScale
            popupHost: root.popupHost
            text: row.entry ? row.entry.name : ""
            nameArea.clip: true
            nameLabel.text: nameScroll.singleLineText
            nameLabel.maximumLineCount: 1
            nameLabel.elide: nameScroll.scrolling ? Text.ElideNone : Text.ElideRight
            nameLabel.x: -nameScroll.offset
            NetworkNameScroll {
                id: nameScroll
                objectName: "nearbyNameScroll"
                parent: command.nameArea
                anchors.fill: parent
                text: command.text
                label: command.nameLabel
                focusTarget: command
                hovered: command.pointerMotion.hovered
                animationsEnabled: root.animationsEnabled
                suppressed: command.menu.opened
                // PopupListRow already owns the name's full-text tooltip.
                tooltipEnabled: false
            }
            tooltip.textElided: nameScroll.overflow > 0
            tooltip.hovered: nameScroll.hovered
            tooltip.suppressed: command.menu.opened || nameScroll.overflow <= 0
            tooltip.target: command.nameArea
            tooltip.anchorItem: command.nameArea
            statusText: root.statusText(row.entry, nameWidth)
            current: root.currentEntry(row.entry)
            opacity: row.entry && row.entry.available === false ? 0 : 1
            Accessible.ignored: !row.entry || row.entry.available === false
            menu.enabled: !!row.entry && row.entry.available !== false
            pendingText: credentials.showing && root.credentialHost === entryCredentials ? "" : qsTr("Joining…")
            errorText: root.rowFailurePath === row.identity ? root.rowFailure : networkActions.connectionContext && networkActions.connectionContext.path === row.identity ? root.joinFailure(networkActions.connectionContext) : ""
            pending: row.pending
            blocked: root.commandPending && writeMark.marked
            blockedReason: root.waitingReason
            inert: !row.entry || row.entry.available === false || row.entry.security === "8021x" && !row.entry.saved
            readingText: row.entry ? root.bandText(row.entry) : ""
            readingLeading: true
            Accessible.name: text + (row.entry && root.nearbyRows().some(other => other.entry && other.identity !== row.identity && root.elidedName(other.entry.name, nameWidth) === root.elidedName(text, nameWidth)) ? row.entry.security === "open" ? qsTr(", open") : qsTr(", secured") : "")
            Accessible.description: [errorText || (marked && pendingText ? pendingText : statusText), readingText && !statusText.includes(readingText) ? readingText : "", blocked ? blockedReason : "", pending ? qsTr("Pending") : "", row.entry && row.entry.saved ? qsTr("Press Menu or Shift+F10 for more actions") : ""].filter(Boolean).join(" · ")
            focusPolicy: activeFocus || root.currentRow === row.index ? Qt.StrongFocus : Qt.ClickFocus
            onActiveFocusChanged: if (activeFocus) {
                root.currentRow = row.index;
                root.revealItem(command);
            }
            KeyNavigation.tab: credentials.showing ? credentials.field : root.forgetTarget ? nearbyRows().find(item => item.identity === root.forgetTarget).cancelForget : root.overflowMenu
            Keys.onUpPressed: event => row.moveFocus(event, -1)
            Keys.onDownPressed: event => row.moveFocus(event, 1)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Home || event.key === Qt.Key_End)
                    row.moveFocus(event, event.key === Qt.Key_Home ? -nearbyNetworks.count : nearbyNetworks.count);
                else
                    handleKey(event);
            }
            actions: row.entry && row.entry.saved ? [
                {
                    text: qsTr("Forget network"),
                    refusesPresses: () => root.writePending,
                    blocked: () => writeMark.marked && root.writePending,
                    description: () => root.writePending ? root.waitingReason : "",
                    action: () => root.beginForget(row.entry)
                }
            ] : []
            Connections {
                target: command.menu
                function onOpenedChanged() {
                    root.menuInInventory = root.nearbyRows().some(item => item.command.menu.opened);
                    if (command.menu.opened)
                        root.openRowMenu = command.menu;
                    else if (root.openRowMenu === command.menu)
                        root.openRowMenu = null;
                }
            }
            readingComponent: Component {
                Item {
                    NetworkIcon {
                        anchors.centerIn: parent
                        scale: 0.943
                        color: PopupStyle.secondary
                        networkState: ({
                                available: true,
                                connected: true,
                                kind: "wifi",
                                signal: [null, 20, 50, 80][root.signalBands[row.identity] || 0]
                            })
                        Accessible.ignored: true
                    }
                }
            }
            onActivated: {
                if (Date.now() < root.regroupGuardUntil || root.commandPending || !row.entry || row.entry.available === false)
                    return;
                root.navigationFocusReason = visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason;
                root.lastEntryKey = row.identityKey;
                if (current)
                    return;
                if (networkActions.canConnect(networkActions.entries.find(entry => entry.path === row.identity))) {
                    root.lastChoiceAt = visualFocus ? 0 : Date.now();
                    root.rowFailure = "";
                    root.rowFailurePath = "";
                    root.forgetTarget = "";
                    networkActions.connectEntry(row.entry.path);
                }
            }
        }
        required property int index
        function moveFocus(event, delta) {
            event.accepted = true;
            const rows = root.nearbyRows().filter(row => row.entry && row.entry.available !== false);
            const position = rows.findIndex(row => row.identity === identity);
            const next = rows[Math.max(0, Math.min(rows.length - 1, position + delta))];
            if (next)
                next.command.forceActiveFocus(Qt.TabFocusReason);
        }
        Item {
            id: entryCredentials
            Layout.fillWidth: true
            // The prompt belongs to its row: it starts in the row's text column.
            // The prompt's own ring room keeps its field on the text column and 8px off the card edge.
            Layout.leftMargin: Style.popupListReadingSize + Style.popupGlyphGutterGap - Style.focusRingWidth - Style.focusRingOffset
            Layout.rightMargin: Style.spaceRelated - Style.focusRingWidth - Style.focusRingOffset
            // Grows and collapses with the prompt instead of drawing over the next row.
            clip: true
            property real heldHeight: 0
            readonly property real targetHeight: Math.max(credentials.parent === this ? credentials.implicitHeight : 0, root.pointerInInventory ? heldHeight : 0)
            Behavior on implicitHeight {
                enabled: root.animationsEnabled
                onEnabledChanged: if (!enabled) {
                    credentialHeight.complete();
                    entryCredentials.implicitHeight = Qt.binding(() => entryCredentials.targetHeight);
                }
                NumberAnimation {
                    id: credentialHeight
                    duration: Style.disclosureMotionDuration
                    easing.type: Easing.InOutCubic
                }
            }

            implicitHeight: targetHeight
            visible: implicitHeight > 0
        }
        ExpandingSection {
            objectName: "forgetDisclosure"
            Layout.fillWidth: true
            // Like the password prompt: on the row's text column, 8px off the card edge.
            Layout.leftMargin: Style.popupListReadingSize + Style.popupGlyphGutterGap
            Layout.rightMargin: Style.spaceRelated
            expanded: root.forgetTarget === row.identity
            animationsEnabled: root.animationsEnabled && root.inventoryCurrent && networkActions.ownsLease
            focusTarget: command
            Accessible.ignored: !expanded
            Column {
                id: confirmation
                width: parent.width
                spacing: Style.innerInset
                bottomPadding: Style.spaceGroup
                Accessible.role: Accessible.Grouping
                Accessible.name: root.forgetCopy(row.entry)
                // The question, with its consequence as quiet sub-text beneath it.
                Column {
                    width: parent.width
                    spacing: Style.spaceAttached
                    NetworkNameScroll {
                        id: forgetNameScroll
                        width: parent.width
                        text: row.entry ? qsTr("Forget %1?").arg(row.entry.name) : ""
                        label: forgetName
                        focusTarget: confirmation
                        animationsEnabled: root.animationsEnabled
                        Label {
                            id: forgetName
                            objectName: "forgetQuestion"
                            width: parent.width
                            x: -forgetNameScroll.offset
                            text: forgetNameScroll.singleLineText
                            textFormat: Text.PlainText
                            wrapMode: Text.NoWrap
                            maximumLineCount: 1
                            elide: forgetNameScroll.scrolling ? Text.ElideNone : Text.ElideRight
                            Accessible.name: forgetNameScroll.text
                            color: PopupStyle.foreground
                            font.pixelSize: Style.contentSize
                        }
                    }
                    Label {
                        objectName: "forgetConsequence"
                        width: parent.width
                        text: row.entry ? root.forgetCopy(row.entry).slice(qsTr("Forget %1? ").arg(row.entry.name).length) : ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: PopupStyle.secondary
                        font.pixelSize: Style.quietSize
                    }
                }
                Row {
                    width: parent.width
                    spacing: Style.spaceGroup
                    // Right-aligned pair, as in the password prompt: Forget ends on the column edge.
                    layoutDirection: Qt.RightToLeft
                    PopupDetailCommand {
                        id: forgetCommand
                        objectName: "forgetNetwork"
                        text: qsTr("Forget")
                        pendingText: qsTr("Forgetting…")
                        pending: root.forgetPending
                        minimumTargetHeight: Style.popupDetailTargetHeight
                        paintVerticalInset: (Style.popupDetailTargetHeight - Style.popupDetailPaintHeight) / 2
                        paintRadius: Style.popupDetailRadius
                        leftPadding: Style.popupDetailInset
                        rightPadding: Style.popupDetailInset
                        animationsEnabled: root.animationsEnabled
                        Accessible.name: qsTr("Forget %1").arg(command.text)
                        onClicked: root.forgetNetwork(row.entry)
                    }
                    PopupDetailCommand {
                        id: cancelForget
                        objectName: "cancelForget"
                        text: qsTr("Cancel")
                        tier: "quiet"
                        pending: root.forgetPending
                        label.color: root.forgetPending && writeMark.marked ? PopupStyle.disabledText : textColor
                        Accessible.description: root.forgetPending ? qsTr("Forgetting…") : ""
                        animationsEnabled: root.animationsEnabled
                        onClicked: root.finishForget()
                    }
                    PopupFocusGroup {
                        members: [cancelForget, forgetCommand]
                        axis: "horizontal"
                        currentIndex: 0
                    }
                }
            }
        }
    }
    contentItem: ColumnLayout {
        spacing: Style.spaceGroup
        CompactPopupTitle {
            id: header
            Layout.fillWidth: true
            title: qsTr("Network")
            navigation: ""
            backName: qsTr("Back to Network")
            navigationAnimationsEnabled: root.animationsEnabled
            onBackRequested: {
                root.navigationFocusReason = backControl.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason;
                root.back();
            }
            trailingComponent: Component {
                PopupOverflow {
                    id: overflow
                    objectName: "networkOverflow"
                    description: qsTr("Network settings")
                    KeyNavigation.tab: wifiPower.visible ? wifiPower : chooseCommand.visible ? chooseCommand : refresh.visible ? refresh : null
                    popupHost: root.popupHost
                    animationsEnabled: root.animationsEnabled
                    cornerScale: root.cornerScale
                    actions: [
                        {
                            text: qsTr("Network settings"),
                            objectName: "advancedAction",
                            description: qsTr("Saved and hidden networks, in Impala. Lifts a software block first."),
                            action: () => root.advanced()
                        }
                    ]
                }
            }
            subtitleLabel.objectName: "networkStatus"
            subtitle: !root.observationsCurrent ? qsTr("Unknown") : ""
            iconComponent: Component {
                NetworkIcon {
                    objectName: "networkHeaderIcon"
                    networkState: root.observationsCurrent && root.networkState.primaryInterface ? root.networkState : ({
                            available: root.observationsCurrent,
                            connected: false,
                            kind: "wifi"
                        })
                    iconProfile: root.iconProfile
                    color: PopupStyle.foreground
                }
            }
        }
        Copy {
            objectName: "networkHandoffError"
            Layout.fillWidth: true
            text: root.failure === "start" ? qsTr("Could not open Network settings.") : root.failure === "exit" ? qsTr("Network settings exited with an error.") : ""
            color: PopupStyle.error
            visible: text.length > 0
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.spaceRelated
            Accessible.role: Accessible.Grouping
            Accessible.name: qsTr("Wi-Fi") + (root.wifiPhase ? ", " + root.wifiPhase : "")
            RowLayout {
                Layout.fillWidth: true
                Layout.rightMargin: -wifiPower.inkInsetEnd
                Label {
                    objectName: "wifiHeading"
                    text: networkActions.adapters.length > 1 && networkActions.adapter ? qsTr("Wi-Fi · %1").arg(networkActions.adapter.name) : qsTr("Wi-Fi")
                    color: PopupStyle.foreground
                    font.pixelSize: Style.groupHeadingSize
                    font.weight: Font.DemiBold
                }
                Label {
                    objectName: "wifiPrimaryBadge"
                    text: root.wifiPhase
                    visible: text.length > 0
                    color: PopupStyle.secondary
                    font.pixelSize: Style.secondarySize
                }
                Item {
                    Layout.fillWidth: true
                }
                Item {
                    implicitWidth: wifiPower.width
                    implicitHeight: Style.popupTrailingActionWidth
                    visible: !!root.controller && !root.controlsUnavailable && !root.noAdapter
                    NetworkPower {
                        id: wifiPower
                        y: (parent.height - height) / 2
                        objectName: "wifiPower"
                        interfaceName: networkActions.adapter ? networkActions.adapter.name : ""
                        powered: networkActions.shownPower
                        pending: networkActions.pending
                        enabled: networkActions.ready && !root.powerBlocked
                        Accessible.description: root.powerBlocked ? networkActions.adapter.blocked === "soft" ? qsTr("Blocked. Unblock in Network settings.") : qsTr("Blocked. Use the Wi-Fi hardware switch or key.") : !known ? qsTr("Unknown") : checked ? qsTr("On") : qsTr("Off")
                        KeyNavigation.tab: root.stationConnected ? root.disconnectPill : wifiDetails.disclosure.visible ? wifiDetails.disclosure : chooseCommand.visible ? chooseCommand : refresh.visible ? refresh : root.overflowMenu
                        animationsEnabled: root.animationsEnabled
                        onClicked: {
                            root.navigationFocusReason = visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason;
                            networkActions.power(networkActions.adapterPath);
                        }
                    }
                }
            }
            Copy {
                objectName: "overviewFeedback"
                text: root.powerFailure
                color: PopupStyle.error
                Layout.topMargin: -Style.spaceAttached
                visible: text.length > 0
            }
            Item {
                id: summarySlot
                objectName: "wifiSummaryMotion"
                Layout.fillWidth: true
                implicitHeight: root.summaryShown ? wifiDetails.implicitHeight : 0
                visible: root.wifiSsid.length > 0 || root.summaryMotion && !root.summaryShown && implicitHeight > 0
                clip: true
                Behavior on implicitHeight {
                    enabled: root.animationsEnabled && root.summaryMotion
                    onEnabledChanged: if (!enabled) {
                        summaryHeight.complete();
                        summarySlot.implicitHeight = Qt.binding(() => root.summaryShown ? wifiDetails.implicitHeight : 0);
                    }
                    NumberAnimation {
                        id: summaryHeight
                        duration: Style.shiftMotionDuration
                        easing.type: Easing.OutCubic
                    }
                }
                NetworkConnection {
                    id: wifiDetails
                    objectName: "wifiConnection"
                    width: parent.width
                    visible: summarySlot.visible
                    enabled: root.summaryShown && root.wifiSsid === root.summaryRecord.data.ssid
                    Accessible.ignored: !enabled
                    opacity: root.summaryShown ? 1 : 0
                    Behavior on opacity {
                        enabled: root.animationsEnabled && root.summaryMotion
                        onEnabledChanged: if (!enabled) {
                            summaryFade.complete();
                            wifiDetails.opacity = Qt.binding(() => root.summaryShown ? 1 : 0);
                        }
                        NumberAnimation {
                            id: summaryFade
                            duration: Style.shiftMotionDuration
                            easing.type: Easing.OutCubic
                        }
                    }
                    showHeading: false
                    // Readings stay live. The retained record is only outgoing paint.
                    connection: root.wifiSsid ? root.wifiConnection || {kind: "wifi", ssid: root.wifiSsid} : root.summaryRecord.data
                    current: root.wifiSsid ? !!root.wifiConnection : root.summaryRecord.current
                    onExpandedChanged: if (root.wifiSsid)
                        root.summaryMotion = false
                    statusText: root.retainingJoinPresentation ? root.joinPresentation.record.status : root.wifiSsid ? root.stationJoining ? qsTr("Joining…") : !root.wifiConnection ? qsTr("Details unknown") : "" : root.summaryRecord.status
                    summaryAction: root.controller ? disconnectLane : null
                    summaryError: root.disconnectErrorSsid === root.wifiSsid ? root.disconnectError : ""
                    onSummaryErrorChanged: if (summaryError)
                        root.summaryMotion = false
                    animationsEnabled: root.animationsEnabled
                }
            }
            Copy {
                objectName: "wifiState"
                visible: text.length > 0
                text: root.noAdapter ? qsTr("No Wi-Fi adapter") : root.powerBlocked && networkActions.adapter.blocked !== "soft" ? qsTr("Use the Wi-Fi hardware switch or key.") : root.controlsUnavailable ? qsTr("Wi-Fi controls unavailable") : ""
            }
            Action {
                id: chooseCommand
                objectName: "chooseNetworkAction"
                Layout.fillWidth: false
                Layout.maximumWidth: parent.width
                implicitWidth: label.implicitWidth + leftPadding + rightPadding
                flat: true
                visible: root.overviewCommand.length > 0 || root.powerRadioUnavailable
                enabled: !root.powerOffPending
                Accessible.description: root.powerOffPending ? root.wifiPhase : ""
                text: root.powerRadioUnavailable ? qsTr("Open Network settings") : root.overviewCommand
                minimumTargetHeight: Style.popupDetailTargetHeight
                KeyNavigation.tab: signInCommand.visible ? signInCommand : refresh.visible ? refresh : root.overflowMenu
                onClicked: {
                    if (Date.now() < root.regroupGuardUntil)
                        return;
                    root.advanced();
                }
            }
            Action {
                id: signInCommand
                objectName: "openSignInPage"
                Layout.fillWidth: false
                Layout.maximumWidth: parent.width
                implicitWidth: label.implicitWidth + leftPadding + rightPadding
                minimumTargetHeight: Style.popupDetailTargetHeight
                flat: true
                visible: root.portalRequired && !root.exitNodeActive
                text: qsTr("Open sign-in page")
                Accessible.description: qsTr("In your browser")
                KeyNavigation.tab: root.overflowMenu
                onClicked: {
                    root.signInFailed = !root.portalProbe.openSignIn();
                    if (!root.signInFailed)
                        root.closePopupRequested();
                }
            }
            Copy {
                objectName: "portalExitNodePointer"
                Layout.fillWidth: true
                Layout.minimumHeight: Style.popupDetailTargetHeight
                visible: root.portalRequired && root.exitNodeActive
                text: qsTr("Turn off Tailscale's exit node to sign in.")
            }
            Copy {
                objectName: "portalLaunchError"
                Layout.fillWidth: true
                visible: root.portalRequired && !root.exitNodeActive && root.signInFailed
                text: qsTr("Could not open the sign-in page.")
                color: PopupStyle.error
            }
        }
        ColumnLayout {
            id: pickerContent
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: root.picking && root.inventoryCurrent
            spacing: Style.spaceRelated
            RowLayout {
                Layout.fillWidth: true
                spacing: Style.spaceRelated
                Label {
                    Layout.minimumWidth: 0
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: qsTr("Other networks")
                    color: PopupStyle.foreground
                    font.pixelSize: Style.groupHeadingSize
                    font.weight: Style.groupHeadingWeight
                }
                Label {
                    objectName: "scanFailure"
                    text: root.scanFailure || (root.writePending && writeMark.marked && !networkActions.connectionContext && !root.forgetPending ? root.waitingVerb + "…" : "")
                    visible: text.length > 0
                    color: root.scanFailure ? PopupStyle.error : PopupStyle.secondary
                    font.pixelSize: Style.quietSize
                }
                Item {
                    Layout.fillWidth: true
                }
                PopupDetailCommand {
                    id: refresh
                    objectName: "refreshAction"
                    text: networkActions.scanning && (!root.ownScan || scanMark.marked) ? qsTr("Scanning…") : qsTr("Refresh")
                    implicitWidth: refreshMetrics.advanceWidth
                    tier: "quiet"
                    visible: !root.confirmedOff && !root.noAdapter && !root.controlsUnavailable
                    enabled: root.wirelessCurrent
                    pending: root.writePending || networkActions.scanning
                    label.color: root.writePending && writeMark.marked ? PopupStyle.disabledText : textColor
                    Accessible.name: qsTr("Refresh")
                    Accessible.description: root.writePending ? root.waitingReason : qsTr("Scan for networks")
                    animationsEnabled: root.animationsEnabled
                    KeyNavigation.tab: root.nearbyRows().length ? root.nearbyRows()[Math.min(root.currentRow, root.nearbyRows().length - 1)].command : root.overflowMenu
                    onClicked: root.refreshNetworks()
                    TextMetrics {
                        id: refreshMetrics
                        font: refresh.font
                        text: qsTr("Scanning…")
                    }
                }
            }
            Item {
                id: inventoryFrame
                Layout.fillWidth: true
                implicitHeight: inventory.implicitHeight
                Flickable {
                    id: inventory
                    objectName: "networkInventory"
                    x: Style.popupFeedbackClearance - Style.outerInset
                    width: parent.width - 2 * x
                    height: implicitHeight
                    implicitHeight: Math.min(contentHeight, Style.popupListMaximumHeight)
                    contentHeight: inventoryRows.implicitHeight
                    contentWidth: width
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.VerticalFlick
                    interactive: contentHeight > height
                    Accessible.name: qsTr("Other networks")
                    PopupEdgeFade {
                        id: edgeFade
                        objectName: "networkEdgeFade"
                        view: inventory
                    }
                    HoverHandler {
                        id: inventoryHover
                        margin: Style.spaceGroup
                    }
                    TouchpadScrollController {
                        flickable: inventory
                        enabled: inventory.interactive
                    }
                    ScrollBar.vertical: PopupScrollIndicator {
                        view: inventory
                        objectName: "networkInventoryScrollbar"
                        width: Style.spaceRelated
                    }
                    ColumnLayout {
                        id: inventoryRows
                        x: -inventory.x
                        width: pickerContent.width
                        spacing: 0
                        Copy {
                            objectName: "nearbyEmptyState"
                            visible: text.length > 0
                            text: root.controlsUnavailable ? qsTr("Wi-Fi controls unavailable") : !root.wirelessCurrent ? qsTr("Unknown") : root.noAdapter ? qsTr("No Wi-Fi adapter") : root.confirmedOff ? qsTr("Wi-Fi is off") : nearbyModel.count === 0 && !networkActions.scanning && !root.scanOnEntry && !root.ownScan && !root.scanFailure ? qsTr("No networks found") : ""
                        }
                        PopupDetailCommand {
                            text: qsTr("Open Network settings")
                            tier: "quiet"
                            animationsEnabled: root.animationsEnabled
                            visible: root.controlsUnavailable
                            onClicked: root.advanced()
                        }
                        Column {
                            id: nearbyContent
                            objectName: "nearbyContent"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.preferredWidth: 0
                            spacing: 0
                            visible: root.inventoryCurrent
                            move: Transition {
                                id: inventoryTransition
                                enabled: root.outcomeReflow
                                // Keep the native row hit target moving, but own each animation
                                // so the opt-out can finish it (Qt clones transition animations).
                                PropertyAction {
                                    property: "y"
                                    value: inventoryTransition.ViewTransition.item ? inventoryTransition.ViewTransition.item.y : 0
                                }
                                ScriptAction {
                                    script: inventoryTransition.ViewTransition.item.shiftTo(inventoryTransition.ViewTransition.destination.y)
                                }
                            }
                            Repeater {
                                id: nearbyNetworks
                                model: root.picking ? nearbyModel : null
                                onItemAdded: Qt.callLater(root.attachCredentials)
                                onItemRemoved: Qt.callLater(root.attachCredentials)
                                delegate: NearbyRow {
                                    width: nearbyContent.width
                                }
                            }
                        }
                    }
                }
            }
            Copy {
                objectName: "networkFeedback"
                visible: text.length > 0 && !networkActions.displayedEntries.some(e => e.available !== false && JSON.stringify(e.path) === root.lastEntryKey)
                text: networkActions.localError ? qsTr("This network changed. Choose it again.") : ""
                color: PopupStyle.error
            }
        }
        ColumnLayout {
            objectName: "connectionSummaries"
            Layout.fillWidth: true
            visible: root.observationsCurrent && connectionModel.count > 0
            spacing: Style.spaceDivided
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: PopupStyle.popupEdge
            }
            Repeater {
                model: connectionModel
                NetworkConnection {
                    required property string identityKey
                    readonly property var identity: JSON.parse(identityKey)
                    objectName: "connectionCard"
                    Layout.fillWidth: true
                    connection: Object.assign({}, root.connections.find(c => c.kind === identity[0] && c.interface === identity[1]) || {}, {
                        multiple: root.connections.filter(c => c.kind === "ethernet").length > 1
                    })
                    primaryLabel: root.badge(connection)
                    current: root.observationsCurrent
                    animationsEnabled: root.animationsEnabled
                }
            }
        }
    }
    property Item disconnectPill: null
    Component {
        id: disconnectLane
        Item {
            implicitWidth: pill.implicitWidth
            implicitHeight: Style.popupTrailingActionWidth
            Action {
                id: pill
                objectName: "disconnectAction"
                width: parent.width
                height: parent.height
                visible: root.stationConnected || root.disconnectPending || root.retainingJoinPresentation && root.joinPresentation.shown
                enabled: !root.powerOffPending && (root.disconnectPending || root.canDisconnectDisplayed)
                minimumTargetHeight: Style.popupTrailingActionWidth
                paintVerticalInset: 2
                paintRadius: 14
                leftPadding: Style.spaceAttached
                rightPadding: Style.spaceAttached
                topPadding: 2
                bottomPadding: 2
                font.pixelSize: Style.quietSize
                text: qsTr("Disconnect")
                pendingText: qsTr("Disconnecting…")
                pending: root.disconnectPending
                Accessible.name: qsTr("Disconnect %1").arg(root.wifiSsid)
                Accessible.description: root.powerOffPending ? root.wifiPhase : pending ? label.text === pendingText ? pendingText : qsTr("Pending") : ""
                KeyNavigation.tab: wifiDetails.disclosure
                onActiveFocusChanged: if (activeFocus || visible)
                    root.disconnectFocused = activeFocus
                onClicked: root.disconnectNetwork()
                Component.onCompleted: root.disconnectPill = pill
                Component.onDestruction: root.disconnectPill = null
            }
        }
    }
    PopupCredentialPrompt {
        id: credentials
        objectName: "credentials"
        parent: root.credentialHost || root
        width: parent.width
        // The prompt leaves its slot as soon as Cancel clears the host; the slot animates instead.
        animatesHeight: false
        active: false
        visible: !!root.credentialHost && showing
        variant: "passphrase"
        controllerReady: root.inventoryCurrent
        pointerInFreezeZone: root.pointerInInventory
        animationsEnabled: root.animationsEnabled
        onImplicitHeightChanged: if (root.credentialHost && showing)
            root.credentialHost.heldHeight = root.pointerInInventory ? Math.max(root.credentialHost.heldHeight, implicitHeight) : implicitHeight
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape)
                root.navigationFocusReason = Qt.TabFocusReason;
            event.accepted = false;
        }
        returnFocus: root.nearbyRows().find(row => row.credentialSlot === root.credentialHost)?.command || null
        field.objectName: "passwordField"
        cancelCommand.objectName: "cancelPassword"
        commitCommand.objectName: "submitPassword"
        entrance.objectName: "credentialEntrance"
        field.Accessible.name: qsTr("Password for %1").arg(networkActions.connectionContext && networkActions.connectionContext.entry ? networkActions.connectionContext.entry.name : "")
        onResponseRequested: (value, retry) => {
            if (retry)
                networkActions.joinDraft();
            else if (networkActions.prompt)
                networkActions.respond(networkActions.prompt.id, value);
        }
        cancelCommand.onPressed: root.navigationFocusReason = cancelCommand.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason
        onCancelled: {
            const target = returnFocus;
            // Cancel is yours: release the held room now rather than when the pointer leaves.
            if (root.credentialHost)
                root.credentialHost.heldHeight = 0;
            networkActions.cancel();
            if (target) {
                target.forceActiveFocus(root.navigationFocusReason);
                target.focusReason = root.navigationFocusReason;
            }
        }
        onRevealRequested: Qt.callLater(() => root.revealItem(credentials.commitCommand))
    }
}
