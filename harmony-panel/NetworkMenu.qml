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
    readonly property string contentTransitionKey: networkActions.page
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
    property Item popupHost: Overlay.overlay
    property int navigationFocusReason: Qt.OtherFocusReason
    property bool advancedDispatched: false
    property string lastEntryKey: ""
    property Item credentialHost: null
    property string credentialRevision: ""
    readonly property alias actions: networkActions
    readonly property PopupOverflow overflowMenu: header.loadedTrailing as PopupOverflow
    readonly property Item dropdownSurface: overflowMenu ? overflowMenu.dropdownSurface : null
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
        if (noAdapter || confirmedOff || powerBlocked || !observationsCurrent)
            return null;
        if (disconnectPending)
            return disconnectRequest.connection;
        if (!monitorWifi)
            return null;
        return !wirelessCurrent || stationConnected && stationEntry && stationEntry.name === monitorWifi.ssid ? monitorWifi : null;
    }
    readonly property string wifiSsid: {
        if (noAdapter || confirmedOff || powerBlocked)
            return "";
        if (disconnectPending && wirelessCurrent)
            return disconnectRequest.ssid;
        if (wirelessCurrent)
            return (stationConnected || stationJoining) && stationEntry ? stationEntry.name : "";
        return monitorWifi ? monitorWifi.ssid : "";
    }
    readonly property string wifiPhase: {
        if (networkActions.pending)
            return networkActions.shownPower ? qsTr("Turning on…") : qsTr("Turning off…");
        if (stationJoining)
            return qsTr("Joining…");
        if (powerBlocked)
            return qsTr("Blocked");
        if (wirelessCurrent && !noAdapter && !confirmedOff && !stationConnected)
            return qsTr("Disconnected");
        if (wifiConnection)
            return badge(wifiConnection);
        return !controller && observationsCurrent && !monitorWifi ? qsTr("Disconnected") : "";
    }
    readonly property string overviewCommand: noAdapter || powerBlocked && networkActions.adapter.blocked !== "soft" ? "" : powerBlocked ? qsTr("Unblock in Network settings") : !controller || controlsUnavailable ? qsTr("Open Network settings") : confirmedOff ? "" : qsTr("Choose network")
    readonly property string connectionKey: JSON.stringify(connections.filter(c => c.kind === "ethernet" || c.kind === "other").map(c => JSON.stringify([c.kind, c.interface])).sort())
    property var disconnectRequest: null
    property string disconnectError: ""
    property string disconnectErrorSsid: ""
    property string powerFailure: ""
    property bool powerAttemptValue: false
    property bool powerRadioUnavailable: false
    property string announcement: ""
    readonly property bool disconnectPending: !!disconnectRequest && !!controller && networkActions.ownsLease && controller.requestId === disconnectRequest.id && (controller.busy || controller.pending)
    property bool disconnectFocused: false
    property double regroupGuardUntil: 0
    readonly property var platformHints: Qt.styleHints
    readonly property string nearbyKey: JSON.stringify(networkActions.displayedEntries.filter(e => e.available !== false).map(e => JSON.stringify(e.path)).sort())
    readonly property bool connecting: !!(networkActions.ownsLease && controller && controller.busy && networkActions.operation === "connect" && !networkActions.prompt)
    signal actionRequested
    signal viewChanged
    implicitWidth: Style.contentWidth
    implicitHeight: contentItem.implicitHeight
    font.pixelSize: Style.primarySize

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
        if (nearbyModel.count && networkActions.connectionContext && networkActions.validContext()) {
            attachCredentials();
            return;
        }
        syncIdentities(nearbyModel, JSON.parse(nearbyKey));
        attachCredentials();
        if (networkActions.prompt && credentialHost)
            Qt.callLater(focusSafe);
    }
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
        closeDropdown();
        advancedDispatched = false;
        lastEntryKey = "";
        password.text = "";
        networkActions.open();
        disconnectRequest = null;
        disconnectError = "";
        powerFailure = "";
        powerRadioUnavailable = false;
        regroupGuardUntil = 0;
        navigationFocusReason = keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason;
        root.forceActiveFocus(Qt.OtherFocusReason);
        Qt.callLater(focusSafe);
        viewChanged();
    }
    function chooseNetwork() {
        lastEntryKey = "";
        networkActions.openPicker();
        viewChanged();
        Qt.callLater(focusSafe);
    }
    function back() {
        networkActions.cancel();
        networkActions.pickerMode = false;
        networkActions.navigate("overview");
        password.text = "";
        viewChanged();
        chooseCommand.forceActiveFocus(navigationFocusReason);
    }
    function closed() {
        closeDropdown();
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
    }
    function handleEscape(reason) {
        if (overflowMenu && overflowMenu.handleEscape())
            return true;
        navigationFocusReason = reason === undefined ? Qt.TabFocusReason : reason;
        if (networkActions.prompt || connecting) {
            networkActions.cancel();
            Qt.callLater(focusSafe);
            return true;
        }
        if (picking) {
            back();
            return true;
        }
        return false;
    }
    function attachCredentials() {
        let host = null;
        const context = networkActions.connectionContext;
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
        credentialHost = host;
    }
    function focusSafe() {
        if (!networkActions.opened || !visible || !Window.window || !Window.window.visible)
            return;
        // A settled draft's failure event owns focus, not late prompt cleanup.
        if (networkActions.submitted && networkActions.connectionContext && networkActions.connectionContext.outcome)
            return;
        let target = networkActions.prompt && credentialHost && password.visible ? password : null;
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
            target = picking ? (refresh.enabled ? refresh : backCommand) : chooseCommand.visible ? chooseCommand : wifiPower.visible && wifiPower.enabled && confirmedOff ? wifiPower : overflowMenu;
        if (!target)
            return;
        target.forceActiveFocus(navigationFocusReason);
    }
    function disconnectNetwork() {
        if (!controller || Date.now() < regroupGuardUntil || powerOffPending)
            return;
        const previous = controller.requestId;
        const ssid = wifiSsid;
        const connection = wifiConnection;
        networkActions.disconnect();
        if (controller.requestId === previous + 1) {
            disconnectError = "";
            disconnectRequest = {
                id: controller.requestId,
                owner: networkActions.owner,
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
        if (!networkActions.ownsLease || request.owner !== networkActions.owner || request.id !== controller.requestId) {
            disconnectRequest = null;
            return;
        }
        const code = !wirelessCurrent ? "Failed" : controller.errorCode || "";
        if ((code || controller.errorText) && code !== "Cancelled" && code !== "Superseded") {
            disconnectError = code === "PermissionDenied" ? qsTr("Not allowed by the wireless service.") : ["Timeout", "Deadline", "Unconfirmed"].includes(code) ? qsTr("Not confirmed. It may still disconnect.") : code === "ServiceRestarted" ? qsTr("Wi-Fi service restarted. Try again.") : qsTr("Could not disconnect.");
            disconnectErrorSsid = request.ssid;
        } else if (!code && !stationConnected) {
            regroupGuardUntil = request.pressedAt ? request.pressedAt + platformHints.mouseDoubleClickInterval : 0;
            announcement = qsTr("Disconnected from %1").arg(request.ssid);
            root.Accessible.announce(announcement);
            if (disconnectFocused)
                chooseCommand.forceActiveFocus(navigationFocusReason);
        }
        disconnectRequest = null;
        disconnectFocused = false;
    }
    Connections {
        target: root.controller
        function onBusyChanged() {
            root.settleDisconnect();
        }
        function onPendingChanged() {
            root.settleDisconnect();
        }
        function onPowerIntentChanged() {
            if (typeof root.controller.powerIntent === "boolean")
                root.powerAttemptValue = root.controller.powerIntent;
        }
        function onRequestIdChanged() {
            root.disconnectError = "";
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
        ancestor = root.parent;
        while (ancestor && !("contentY" in ancestor && "contentHeight" in ancestor))
            ancestor = ancestor.parent;
        const viewport = ancestor as Flickable;
        if (!viewport)
            return;
        const top = item.mapToItem(viewport.contentItem, 0, 0).y;
        const bottom = top + item.height;
        if (top < viewport.contentY)
            viewport.contentY = Math.max(0, top - 8);
        else if (bottom > viewport.contentY + viewport.height)
            viewport.contentY = Math.min(viewport.contentHeight - viewport.height, bottom - viewport.height + 8);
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
        onClearSecret: if (password)
            password.text = ""
        onAdapterChanged: if (!adapter && opened)
            Qt.callLater(networkActions.chooseAdapter)
        onAdapterPathChanged: {
            root.closeDropdown();
            Qt.callLater(() => {
                if (root) {
                    root.attachCredentials();
                    root.focusSafe();
                }
            });
        }
        onPromptKeyChanged: {
            if (networkActions.prompt && !networkActions.submitted)
                root.credentialRevision = networkActions.prompt.id;
            Qt.callLater(() => {
                if (root) {
                    root.attachCredentials();
                    root.focusSafe();
                }
            });
        }
        onConnectionContextChanged: Qt.callLater(() => {
            if (root)
                root.syncNearby();
        })
        onConnectionFailed: requestId => {
            Qt.callLater(() => {
                if (root && networkActions.submitted && !networkActions.connectionPending && networkActions.connectionContext && networkActions.connectionContext.requestId === requestId && networkActions.connectionContext.outcome) {
                    password.selectAll();
                    password.forceActiveFocus(root.navigationFocusReason);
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
            password.selectAll();
            password.forceActiveFocus(root.navigationFocusReason);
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
        readonly property var entry: networkActions.displayedEntries.find(e => e.path === identity) || null
        readonly property bool pending: networkActions.connectionPending && !!networkActions.connectionContext && networkActions.connectionContext.path === identity
        readonly property alias credentialSlot: entryCredentials
        readonly property alias command: command
        objectName: "nearbyRow"
        Layout.fillWidth: true
        spacing: 0
        Action {
            id: command
            objectName: "nearbyEntry"
            text: row.entry ? row.entry.name : ""
            flat: true
            secondaryText: !row.entry ? "" : !root.wirelessCurrent || !networkActions.adapter ? qsTr("Unknown") : !networkActions.adapter.powered ? qsTr("Last seen") : row.entry.connected ? qsTr("Connected") : row.pending ? qsTr("Joining network…") : row.entry.security === "open" ? qsTr("Open network") : row.entry.security === "psk" ? qsTr("Password required") : qsTr("Enterprise network")
            pending: row.pending
            // Connected rows are readable list entries, not disabled commands.
            enabled: !!row.entry && (row.entry.connected || (networkActions.canChoose && networkActions.adapter.powered))
            onClicked: {
                root.lastEntryKey = row.identityKey;
                if (row.entry.connected)
                    return;
                if (networkActions.canConnect(row.entry))
                    networkActions.connectEntry(row.entry.path);
                else
                    networkActions.localError = qsTr("This network needs advanced settings.");
            }
        }
        Item {
            id: entryCredentials
            Layout.fillWidth: true
            Layout.margins: Style.popupSectionSpacing
            implicitHeight: credentials.parent === this ? credentials.implicitHeight : 0
            visible: credentials.parent === this && (!!networkActions.prompt || networkActions.submitted)
        }
        Copy {
            visible: row.identityKey === root.lastEntryKey && text.length > 0
            text: networkActions.localError || (networkActions.connectionContext && networkActions.connectionContext.path === row.identity ? networkActions.connectionContext.outcome || "" : "")
        }
        Action {
            objectName: "cancelConnection"
            visible: row.identityKey === root.lastEntryKey && !networkActions.prompt && !networkActions.submitted && root.connecting
            text: qsTr("Cancel")
            onClicked: {
                networkActions.cancel();
                root.focusSafe();
            }
        }
    }
    contentItem: ColumnLayout {
        spacing: root.picking ? Style.popupTaskSpacing : Style.spaceGroup
        CompactPopupTitle {
            id: header
            Layout.fillWidth: true
            title: qsTr("Network")
            trailingComponent: Component {
                PopupOverflow {
                    id: overflow
                    objectName: "networkOverflow"
                    description: qsTr("Network settings")
                    KeyNavigation.tab: !root.picking ? wifiPower.visible ? wifiPower : chooseCommand.visible ? chooseCommand : null : null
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
            visible: !root.picking
            spacing: Style.spaceRelated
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
                        KeyNavigation.tab: root.stationConnected ? root.disconnectPill : chooseCommand.visible ? chooseCommand : root.overflowMenu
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
            NetworkConnection {
                id: wifiDetails
                objectName: "wifiConnection"
                Layout.fillWidth: true
                visible: root.wifiSsid.length > 0
                showHeading: false
                connection: root.wifiConnection || ({
                        kind: "wifi",
                        ssid: root.wifiSsid
                    })
                current: !!root.wifiConnection
                summaryAction: root.controller ? disconnectLane : null
                summaryError: root.disconnectErrorSsid === root.wifiSsid ? root.disconnectError : ""
                animationsEnabled: root.animationsEnabled
            }
            Copy {
                objectName: "wifiState"
                visible: text.length > 0
                text: root.noAdapter ? qsTr("No Wi-Fi adapter") : root.powerBlocked && networkActions.adapter.blocked !== "soft" ? qsTr("Use the Wi-Fi hardware switch or key.") : root.controlsUnavailable ? qsTr("Wi-Fi controls unavailable") : root.wifiSsid && !root.wifiConnection && !root.stationJoining ? qsTr("Details unknown") : ""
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
                KeyNavigation.tab: root.overflowMenu
                onClicked: {
                    if (Date.now() < root.regroupGuardUntil)
                        return;
                    if (text === qsTr("Choose network"))
                        root.chooseNetwork();
                    else
                        root.advanced();
                }
            }
        }
        ColumnLayout {
            objectName: "connectionSummaries"
            Layout.fillWidth: true
            visible: !root.picking && root.observationsCurrent && connectionModel.count > 0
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
        ColumnLayout {
            Layout.fillWidth: true
            visible: root.picking
            spacing: Style.popupSectionSpacing
            RowLayout {
                Layout.fillWidth: true
                Action {
                    id: backCommand
                    objectName: "backAction"
                    Layout.fillWidth: false
                    text: qsTr("Back")
                    horizontalAlignment: Text.AlignLeft
                    flat: true
                    onClicked: root.back()
                }
                Label {
                    Layout.fillWidth: true
                    text: networkActions.adapter ? qsTr("Wi-Fi · %1").arg(networkActions.adapter.name) : qsTr("Wi-Fi")
                    horizontalAlignment: Text.AlignRight
                    color: PopupStyle.foreground
                    font.pixelSize: Style.primarySize
                }
            }
            Copy {
                objectName: "nearbyEmptyState"
                visible: !networkActions.ready || !networkActions.adapter.powered || nearbyModel.count === 0
                text: !root.wirelessCurrent ? qsTr("Unknown") : !networkActions.ready ? qsTr("Wi-Fi controls unavailable") : !networkActions.adapter.powered ? qsTr("%1 · Off").arg(networkActions.adapter.name) : qsTr("No networks found")
            }
            ColumnLayout {
                objectName: "nearbyContent"
                Layout.fillWidth: true
                spacing: 4
                visible: root.wirelessCurrent && !!networkActions.adapter && networkActions.adapter.powered && nearbyModel.count > 0
                Repeater {
                    id: nearbyNetworks
                    model: root.picking ? nearbyModel : null
                    onItemAdded: Qt.callLater(root.attachCredentials)
                    onItemRemoved: Qt.callLater(root.attachCredentials)
                    delegate: NearbyRow {}
                }
            }
            Copy {
                objectName: "networkFeedback"
                visible: text.length > 0 && !networkActions.displayedEntries.some(e => e.available !== false && JSON.stringify(e.path) === root.lastEntryKey)
                text: networkActions.localError || (root.controller ? root.controller.errorText : "") || (root.failure ? "" : root.errorText)
            }
        }
        ColumnLayout {
            objectName: "networkFooter"
            Layout.fillWidth: true
            visible: root.picking
            Layout.topMargin: root.picking ? -Style.popupSectionSpacing : -Style.popupTaskSpacing
            spacing: 0
            Action {
                id: refresh
                objectName: "refreshAction"
                visible: root.picking
                text: networkActions.scanning ? qsTr("Scanning…") : qsTr("Refresh")
                enabled: networkActions.idle && networkActions.adapter.powered && !networkActions.scanning
                onClicked: {
                    root.lastEntryKey = "";
                    networkActions.scan();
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
                visible: root.stationConnected || root.disconnectPending
                enabled: !root.powerOffPending
                minimumTargetHeight: Style.popupTrailingActionWidth
                paintVerticalInset: 2
                paintRadius: 14
                topPadding: 2
                bottomPadding: 2
                font.pixelSize: Style.quietSize
                text: qsTr("Disconnect")
                pendingText: qsTr("Disconnecting…")
                pending: root.disconnectPending
                Accessible.name: qsTr("Disconnect %1").arg(root.wifiSsid)
                Accessible.description: root.powerOffPending ? root.wifiPhase : pending ? label.text === pendingText ? pendingText : qsTr("Pending") : ""
                KeyNavigation.tab: chooseCommand
                onActiveFocusChanged: if (activeFocus || visible)
                    root.disconnectFocused = activeFocus
                onClicked: root.disconnectNetwork()
                Component.onCompleted: root.disconnectPill = pill
                Component.onDestruction: root.disconnectPill = null
            }
        }
    }
    ContentEntrance {
        id: credentialEntrance
        objectName: "credentialEntrance"
        animationsEnabled: root.animationsEnabled
        active: root.visible && root.enabled
        revision: root.credentialRevision
    }
    ColumnLayout {
        id: credentials
        opacity: credentialEntrance.amount
        objectName: "credentials"
        parent: root.credentialHost || root
        width: parent.width
        visible: !!root.credentialHost && (!!networkActions.prompt || networkActions.submitted)
        enabled: visible
        spacing: 8
        Copy {
            text: qsTr("Password")
        }
        TextField {
            id: password
            objectName: "passwordField"
            property string promptId: networkActions.prompt ? networkActions.prompt.id : ""
            Layout.fillWidth: true
            implicitHeight: 44
            leftPadding: 12
            rightPadding: 12
            topPadding: 8
            bottomPadding: 8
            selectByMouse: true
            color: PopupStyle.foreground
            font.pixelSize: Style.primarySize
            visible: networkActions.submitted || (!!networkActions.prompt && networkActions.prompt.kind === "RequestPassphrase")
            echoMode: TextInput.Password
            readOnly: networkActions.submitted && networkActions.connectionPending
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
            Accessible.name: qsTr("Wi-Fi password")
            background: Rectangle {
                radius: Style.popupInnerRadius * root.cornerScale
                color: PopupStyle.buttonColor(parent.enabled, false, parent.activeFocus, false, parent.activeFocus ? Math.max(0.8, PopupStyle.buttonFillOpacity) : PopupStyle.buttonFillOpacity)
            }
            onAccepted: if (text.length && !readOnly) {
                deselect();
                if (networkActions.prompt)
                    networkActions.respond(promptId, text);
                else
                    networkActions.joinDraft();
            }
        }
        Copy {
            visible: !!networkActions.prompt && networkActions.prompt.kind !== "RequestPassphrase"
            text: qsTr("Use advanced settings for this authentication.")
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Style.popupSectionSpacing
            Action {
                objectName: "cancelPassword"
                text: qsTr("Cancel")
                onClicked: {
                    networkActions.cancel();
                    root.focusSafe();
                }
            }
            Action {
                objectName: "submitPassword"
                text: qsTr("Join")
                visible: password.visible
                enabled: password.text.length > 0 && !password.readOnly
                onClicked: {
                    password.deselect();
                    if (networkActions.prompt)
                        networkActions.respond(password.promptId, password.text);
                    else
                        networkActions.joinDraft();
                }
            }
        }
    }
}
