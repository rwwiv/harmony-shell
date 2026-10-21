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
    readonly property string controllerHealthError: controller && !wirelessCurrent && typeof controller.errorText === "string" && controller.errorText.indexOf("Wireless controller ") === 0 ? controller.errorText : ""
    readonly property var wifiConnection: observationsCurrent && wirelessCurrent && networkActions.adapter && networkActions.adapter.powered && networkActions.adapter.connected !== false ? connections.find(c => c.kind === "wifi" && c.interface === networkActions.adapter.name) || null : null
    readonly property int connectionCount: connections.filter(c => c.kind === "ethernet").length + (wifiConnection ? 1 : 0)
    readonly property string connectionKey: JSON.stringify(connections.filter(c => c.kind === "ethernet").map(c => JSON.stringify([c.kind, c.interface])).sort())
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
    function reset() {
        closeDropdown();
        advancedDispatched = false;
        lastEntryKey = "";
        password.text = "";
        networkActions.open();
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
            target = picking ? (refresh.enabled ? refresh : backCommand) : chooseCommand;
        target.forceActiveFocus(navigationFocusReason);
    }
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
        if (!observationsCurrent || (connection.kind === "wifi" && !wifiConnection))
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
        spacing: Style.popupTaskSpacing
        CompactPopupTitle {
            id: header
            Layout.fillWidth: true
            title: qsTr("Network")
            trailingComponent: Component {
                PopupOverflow {
                    id: overflow
                    objectName: "networkOverflow"
                    description: qsTr("Network settings")
                    popupHost: root.popupHost
                    animationsEnabled: root.animationsEnabled
                    cornerScale: root.cornerScale
                    actions: [
                        {
                            text: qsTr("Network settings"),
                            objectName: "advancedAction",
                            description: qsTr("Open Impala for advanced Wi-Fi management"),
                            action: () => root.advanced()
                        }
                    ]
                }
            }
            subtitleLabel.objectName: "networkStatus"
            subtitle: !root.observationsCurrent || !root.wirelessCurrent ? qsTr("Unknown") : root.connectionCount === 1 ? qsTr("1 connection") : root.connectionCount ? qsTr("%1 connections").arg(root.connectionCount) : qsTr("No active connections")
            iconComponent: Component {
                NetworkIcon {
                    networkState: root.observationsCurrent && root.wirelessCurrent && root.networkState.primaryInterface ? root.networkState : ({
                            available: false,
                            connected: false,
                            kind: "other"
                        })
                    iconProfile: root.iconProfile
                }
            }
        }
        ColumnLayout {
            objectName: "connectionSummaries"
            Layout.fillWidth: true
            visible: !root.picking && connectionModel.count > 0
            spacing: Style.popupTaskSpacing
            Repeater {
                model: connectionModel
                NetworkConnection {
                    required property string identityKey
                    readonly property var identity: JSON.parse(identityKey)
                    objectName: "connectionCard"
                    Layout.fillWidth: true
                    connection: root.connections.find(c => c.kind === identity[0] && c.interface === identity[1]) || ({})
                    primaryLabel: root.badge(connection)
                    current: root.networkState.available !== false
                    animationsEnabled: root.animationsEnabled
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            visible: !root.picking
            spacing: Style.popupSectionSpacing
            RowLayout {
                Layout.fillWidth: true
                Label {
                    objectName: "wifiHeading"
                    text: qsTr("Wi-Fi")
                    color: PopupStyle.foreground
                    font.pixelSize: Style.primarySize
                    font.weight: Font.DemiBold
                }
                Label {
                    objectName: "wifiPrimaryBadge"
                    text: root.wifiConnection ? root.badge(root.wifiConnection) : ""
                    visible: text.length > 0
                    color: PopupStyle.secondary
                    font.pixelSize: Style.secondarySize
                }
                Item {
                    Layout.fillWidth: true
                }
                NetworkPower {
                    objectName: "wifiPower"
                    interfaceName: networkActions.adapter ? networkActions.adapter.name : ""
                    powered: networkActions.shownPower
                    pending: networkActions.pending
                    enabled: networkActions.ready
                    animationsEnabled: root.animationsEnabled
                    onClicked: networkActions.power(networkActions.adapterPath)
                }
            }
            NetworkConnection {
                objectName: "wifiConnection"
                Layout.fillWidth: true
                visible: !!root.wifiConnection
                showHeading: false
                connection: root.wifiConnection || ({
                        kind: "wifi"
                    })
                current: root.networkState.available !== false && !!root.controller && root.controller.ready
                animationsEnabled: root.animationsEnabled
            }
            Copy {
                objectName: "wifiState"
                visible: !root.wifiConnection
                text: !root.observationsCurrent || !root.wirelessCurrent ? qsTr("Unknown") : !networkActions.adapter ? qsTr("No Wi-Fi adapter available") : !networkActions.adapter.powered ? qsTr("%1 · Off").arg(networkActions.adapter.name) : networkActions.adapter.connected === false ? qsTr("%1 · Disconnected").arg(networkActions.adapter.name) : networkActions.adapter.connected === true ? qsTr("%1 · Connected, details unavailable").arg(networkActions.adapter.name) : qsTr("Unknown")
            }
            Copy {
                objectName: "overviewFeedback"
                text: networkActions.powerError || root.controllerHealthError || root.errorText
                visible: text.length > 0
            }
            Action {
                id: chooseCommand
                objectName: "chooseNetworkAction"
                Layout.fillWidth: false
                Layout.maximumWidth: parent.width
                implicitWidth: label.implicitWidth + leftPadding + rightPadding
                flat: true
                text: qsTr("Choose network")
                onClicked: root.chooseNetwork()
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
                text: networkActions.localError || (root.controller ? root.controller.errorText : "") || root.errorText
            }
        }
        ColumnLayout {
            objectName: "networkFooter"
            Layout.fillWidth: true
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
