pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    property bool animationsEnabled: true
    required property var controls
    required property var entry
    readonly property string entryPath: entry.path
    readonly property bool flatBluetooth: controls.flatBluetooth
    readonly property bool nearby: flatBluetooth && controls.showAvailable
    readonly property bool partialPair: nearby && "partialEntries" in controls && controls.partialEntries.some(item => item.path === entry.path)
    readonly property string nearbyName: entry.named === false ? "Unnamed device" : entry.name
    readonly property bool connectedReading: flatBluetooth && entry.connected && !entry.blocked && !!controls.controller && controls.controller.ready && controls.observedPower === true
    readonly property bool hasDeviceBattery: connectedReading && typeof entry.battery === "number" && Number.isFinite(entry.battery) && entry.battery >= 0 && entry.battery <= 100
    readonly property string connectedTail: connectedReading && typeof controls.collisionTail === "function" ? controls.collisionTail(entry, bluetoothRow.nameWidth) : ""
    readonly property string connectedDescription: "Connected" + (hasDeviceBattery ? ", battery " + entry.battery + "%" : "") + (connectedTail ? ", " + (entry.address || connectedTail) : "")
    readonly property string nearbyMetadata: nearby && typeof controls.nearbyStatus === "function" ? controls.nearbyStatus(entry) : ""
    readonly property bool nearbyHasStatus: !!nearbyMetadata || !!entry.blocked || connectedReading
    onNearbyHasStatusChanged: if (nearby && bluetoothRow)
        bluetoothRow.statusAtRest = nearbyHasStatus
    readonly property real nearbyBaseHeight: nearbyMetadata || entry.blocked || connectedReading ? Math.max(53.2, bluetoothRow.nameLabel.implicitHeight + Style.spaceAttached + bluetoothRow.statusLabel.implicitHeight + 2 * Style.spaceRelated) : Style.popupDeviceHeight
    readonly property var bluetoothPrimary: bluetoothRow.command
    readonly property var rowMore: bluetoothRow.menu
    readonly property alias credentialPrompt: credential
    readonly property bool credentialShowing: credential.showing
    property var credentialContext: null
    property var credentialBridge: null
    readonly property string credentialKind: credentialContext ? credentialContext.kind : ""
    readonly property bool credentialSourceCurrent: !!credentialContext && nearby && controls.controller === credentialContext.controller && controls.controller.ready && controls.ownsLease && controls.lease === credentialContext.lease && controls.adapterPath === credentialContext.adapter && entry.adapter === credentialContext.adapter && controls.observedPower === true && entry.path === credentialContext.target && controls.operationTarget === credentialContext.target && controls.operationAction === "pair"
    readonly property string credentialWait: credentialKind === "RequestPinCode" ? "Pairing: enter the PIN below" : credentialKind === "RequestPasskey" ? "Pairing: enter the code below" : credentialKind === "RequestConfirmation" ? "Pairing: check the code below" : "Pairing: enter the code on the device"
    onPromptChanged: scheduleCredential()
    onCredentialSourceCurrentChanged: {
        if (credentialContext && !credentialSourceCurrent)
            credential.clearDraft();
        scheduleCredential();
    }
    function scheduleCredential() {
        Qt.callLater(() => {
            if (root)
                root.settleCredential();
        });
    }
    onCredentialShowingChanged: {
        if (credentialShowing)
            controls.credentialOwner = root;
        else if (controls.credentialOwner === root)
            controls.credentialOwner = null;
    }
    function closeCredential(reason) {
        credentialBridge = null;
        if (reason === "success")
            credential.success();
        else if (reason === "back")
            credential.back();
        else if (reason === "withdraw")
            credential.withdraw();
        else
            credential.closed();
        credentialContext = null;
        if (controls.credentialOwner === root)
            controls.credentialOwner = null;
    }
    function handleCredentialEscape() {
        return credentialShowing && credential.cancel();
    }
    function matchingCredential(candidate, requestId) {
        return credentialSourceCurrent && controls.operationRequestId === requestId && controls.controller.requestId === requestId && candidate && candidate.lease === credentialContext.lease && candidate.requestId === requestId;
    }
    function settleCredential() {
        const candidate = prompt;
        if (credentialContext) {
            if (!credentialSourceCurrent) {
                closeCredential("withdraw");
                return;
            }
            if (("promptWithdrawal" in controls.controller ? controls.controller.promptWithdrawal : 0) !== credentialContext.withdrawal) {
                closeCredential("withdraw");
                return;
            }
            const expected = credentialBridge ? credentialBridge.requestId : credentialContext.requestId;
            if (controls.controller.requestId !== expected || controls.operationRequestId !== expected) {
                closeCredential("withdraw");
                return;
            }
            if (controls.controller.prompt && !candidate) {
                closeCredential("withdraw");
                return;
            }
            if (controls.controller.phase === "connecting") {
                closeCredential("success");
                return;
            }
            if (candidate) {
                if (!matchingCredential(candidate, expected)) {
                    closeCredential("withdraw");
                    return;
                }
                if (credentialBridge) {
                    if (candidate.kind !== "RequestPinCode") {
                        closeCredential("withdraw");
                    } else {
                        credentialContext = Object.assign({}, credentialContext, {
                            requestId: expected,
                            responseId: candidate.id
                        });
                        credentialBridge = null;
                        controls.controller.respond(controls.lease, candidate.id, credential.field.text);
                    }
                    return;
                }
                if (candidate.id === credentialContext.responseId && candidate.kind === credentialContext.kind) {
                    credential.code = candidate.code || "";
                    return;
                }
                closeCredential("withdraw");
            } else if (credential.submitted && credential.variant === "pin") {
                if (controls.controller.busy || controls.controller.pending)
                    return;
                if (controls.controller.errorCode === "AuthenticationFailed" && controls.controller.codeSent) {
                    credential.failed("");
                    return;
                }
                closeCredential(controls.controller.errorCode ? "withdraw" : "success");
                return;
            } else if (credential.retry && !credentialBridge) {
                return;
            } else if (credentialBridge && (controls.controller.busy || controls.controller.pending)) {
                return;
            } else {
                closeCredential("withdraw");
                return;
            }
        }
        if (!nearby || !candidate || !controls.controller || !controls.controller.ready || !controls.ownsLease || controls.observedPower !== true || candidate.lease !== controls.lease || candidate.requestId !== controls.operationRequestId || controls.controller.requestId !== candidate.requestId)
            return;
        const variant = ({
                RequestPinCode: "pin",
                RequestPasskey: "passkey",
                RequestConfirmation: "confirm-code",
                DisplayPinCode: "display",
                DisplayPasskey: "display"
            })[candidate.kind];
        if (!variant)
            return;
        credentialContext = {
            controller: controls.controller,
            lease: controls.lease,
            adapter: controls.adapterPath,
            target: entry.path,
            requestId: candidate.requestId,
            originalRequestId: candidate.requestId,
            withdrawal: "promptWithdrawal" in controls.controller ? controls.controller.promptWithdrawal : 0,
            promptId: candidate.id,
            responseId: candidate.id,
            kind: candidate.kind
        };
        credential.variant = variant;
        controls.credentialKind = variant;
        credential.code = candidate.code || "";
        credential.open();
    }
    function respondCredential(value, retry) {
        if (!credentialSourceCurrent)
            return closeCredential("withdraw");
        if (retry) {
            if (credential.variant !== "pin" || !controls.backendActionable || controls.controller.requestId !== credentialContext.requestId)
                return closeCredential("withdraw");
            const next = controls.controller.requestId + 1;
            credentialBridge = {
                requestId: next
            };
            controls.request("pair", entry.path, null, true);
            if (controls.controller.requestId !== next || controls.operationRequestId !== next)
                closeCredential("withdraw");
            else
                credentialContext = Object.assign({}, credentialContext, {
                    requestId: next
                });
            return;
        }
        if (!matchingCredential(prompt, credentialContext.requestId) || prompt.id !== credentialContext.responseId || prompt.kind !== credentialContext.kind)
            return closeCredential("withdraw");
        controls.controller.respond(controls.lease, prompt.id, credential.variant === "passkey" ? String(value) : value);
    }
    readonly property real cornerRadius: controls.cornerRadius
    objectName: "wirelessCard-" + entry.path
    opacity: nearby && entry.departed ? 0 : 1
    focusPolicy: nearby ? Qt.StrongFocus : Qt.NoFocus
    Accessible.ignored: !nearby || !!entry.departed
    Accessible.role: nearby ? Accessible.Button : Accessible.NoRole
    Accessible.name: nearby && !entry.blocked && !prompt && !credentialShowing ? primaryText + " " + nearbyName : nearby ? nearbyName : ""
    Accessible.description: nearby ? [connectedReading ? connectedDescription : bluetoothRow.statusText, connectedReading ? failureText : "", credentialShowing ? credentialWait : rowPending ? primaryAccessibleDescription : ""].filter(Boolean).join(" · ") : ""
    Keys.onPressed: event => {
        event.accepted = nearby && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key);
        if (event.accepted && !event.isAutoRepeat)
            bluetoothRow.activate();
    }
    TapHandler {
        enabled: root.nearby
        onPressedChanged: if (pressed)
            root.forceActiveFocus(Qt.MouseFocusReason)
    }
    readonly property bool current: !controls.bluetooth && entry.connected && controls.overview
    readonly property bool wifiChoice: !controls.bluetooth && !entry.connected
    readonly property var connectionDetails: {
        if (!current || !controls.powered)
            return [];
        const details = controls.details;
        const matches = controls.adapter && details.some(row => row.label === "Interface" && row.value === controls.adapter.name) && details.some(row => row.label === "SSID" && (row.rawValue !== undefined ? row.rawValue : row.value) === entry.name);
        const rows = [];
        // Show one complete address per family; retain all diagnostics in the model.
        if (matches) {
            for (const label of ["IPv4", "IPv6"]) {
                const address = details.find(row => row.label === label && row.value && row.value !== "—");
                if (address)
                    rows.push(Object.assign({}, address, {
                        monospace: false
                    }));
            }
        }
        const security = {
            open: "Open",
            psk: "Personal",
            "8021x": "Enterprise"
        }[entry.security];
        if (security)
            rows.push({
                label: "Security",
                value: security
            });
        return rows;
    }
    readonly property bool selected: controls.selectedPath === entry.path
    readonly property bool confirming: !!controls.confirmation && controls.confirmation.target === entry.path
    readonly property var prompt: controls.operationTarget === entry.path ? controls.prompt : null
    readonly property bool working: controls.queuedConnect === entry.path || (!!controls.controller && controls.controller.busy && controls.operationTarget === entry.path)
    readonly property bool rowPending: flatBluetooth && !!controls.controller && (controls.controller.busy || controls.controller.pending || nearby && controls.hasCredential)
    readonly property bool primaryPending: working && ["connect", "disconnect", "pair"].includes(controls.operationAction)
    readonly property bool trustPending: working && controls.operationAction === "trust"
    readonly property string failureText: nearby ? controls.pairingFailure(entry) : partialPair && !working ? "Paired. Could not connect." : flatBluetooth && controls.operationTarget === entry.path && controls.actionError ? ({
            connect: "Could not connect.",
            disconnect: "Could not disconnect.",
            trust: "Could not change trust."
        }[controls.operationAction] || controls.actionError) : ""
    readonly property string primaryText: working && !flatBluetooth ? (!controls.bluetooth && !entry.connected ? "Connecting…" : "Working…") : entry.blocked && !flatBluetooth ? "Blocked" : entry.connected ? "Disconnect" : controls.bluetooth && !entry.saved ? "Pair" : "Connect"
    readonly property string primaryAccessibleName: (entry.connected ? "Disconnect" : controls.bluetooth && !entry.saved ? "Pair" : "Connect") + " " + entry.name
    readonly property string primaryAccessibleDescription: controls.bluetooth && controls.powerChanging ? "Waiting: " + controls.powerStatus : rowPending ? controls.waitingReason : working ? primaryText + " Operation pending" : connectedReading ? connectedDescription : entry.blocked ? "Blocked" : ""
    readonly property bool canConnect: (controls.bluetooth || entry.connected ? controls.actionable : controls.connectionActionable) && controls.powered && entry.available !== false && !entry.blocked && (controls.bluetooth || ["open", "psk"].includes(entry.security) || (entry.security === "8021x" && entry.saved))
    TextMetrics {
        id: nameMetrics
        font: deviceName.font
        text: root.entry.name
    }
    padding: Style.innerInset
    leftPadding: flatBluetooth ? 0 : Style.innerInset
    rightPadding: flatBluetooth ? 0 : Style.innerInset
    topPadding: flatBluetooth || wifiChoice ? 0 : current ? Style.smallSpacing : Style.innerInset
    bottomPadding: flatBluetooth ? 0 : wifiChoice ? (selected || confirming || prompt || working ? Style.compactSpacing : 0) : current && !selected && !confirming && !prompt && !working ? Style.smallSpacing : Style.innerInset
    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding
    background: Rectangle {
        radius: root.cornerRadius
        color: root.flatBluetooth || (root.wifiChoice && !root.selected && !root.confirming && !root.prompt && !root.working) ? "transparent" : PopupStyle.translucent(PopupStyle.palette.list.color, PopupStyle.palette.list.opacity)
    }
    Connections {
        target: root.controls
        function onClearSecrets() {
            password.clear();
        }
    }
    Connections {
        target: root.rowMore
        function onOpenedChanged() {
            if (root.rowMore.opened) {
                root.controls.selectedPath = root.entry.path;
                root.controls.selectedAnchor = root.rowMore;
            } else if (root.selected) {
                root.controls.selectedPath = "";
                root.controls.selectedAnchor = null;
            }
        }
    }
    TapHandler {
        parent: bluetoothRow.command
        onPressedChanged: if (pressed)
            root.controls.recordPointer(root.bluetoothPrimary, point.position)
    }
    PopupTooltip {
        target: bluetoothRow.errorLabel
        text: root.failureText
        textElided: bluetoothRow.errorLabel.truncated
        animationsEnabled: root.animationsEnabled
    }
    PopupTooltip {
        target: bluetoothRow.statusLabel
        text: root.failureText
        textElided: root.nearby && !!root.failureText && bluetoothRow.statusLabel.truncated
        animationsEnabled: root.animationsEnabled
    }
    PopupFocusRing {
        parent: bluetoothRow
        active: root.nearby && root.visualFocus
        inset: true
        targetRadius: Style.popupInnerRadius * root.controls.detailCornerScale
    }
    onSelectedChanged: if (!selected && rowMore.opened)
        rowMore.closeDropdown()
    onTrustPendingChanged: if (!trustPending && rowMore.opened && !controls.actionError)
        rowMore.closeDropdown()
    function activate(anchor) {
        if (!canConnect)
            return;
        controls.operationAnchor = flatBluetooth ? (anchor || bluetoothPrimary) : nameButton;
        if (wifiChoice)
            controls.activate(entry, nameButton);
        else if (flatBluetooth) {
            const fresh = controls.entries.find(item => item.path === entry.path) || (partialPair ? entry : null);
            if (!fresh || fresh.adapter !== entry.adapter || fresh.available === false || fresh.blocked)
                return;
            controls.request(fresh.connected ? "disconnect" : controls.bluetooth && !fresh.saved ? "pair" : "connect", fresh.path, null);
        } else
            controls.request(entry.connected ? "disconnect" : controls.bluetooth && !entry.saved ? "pair" : "connect", entry.path, null);
    }
    ContentEntrance {
        id: confirmationEntrance
        objectName: "wirelessConfirmationEntrance"
        animationsEnabled: root.animationsEnabled
        active: root.visible && root.enabled
        revision: root.confirming ? JSON.stringify(root.controls.confirmation) : ""
    }
    ContentEntrance {
        id: promptEntrance
        objectName: "wirelessPromptEntrance"
        animationsEnabled: root.animationsEnabled
        active: root.visible && root.enabled
        revision: root.prompt ? root.prompt.lease + ":" + root.prompt.id : ""
    }
    contentItem: Column {
        spacing: Style.spacing
        PopupListRow {
            id: bluetoothRow
            objectName: "wirelessListRow-" + root.entry.path
            visible: root.flatBluetooth
            width: parent.width
            variant: "action"
            lane: root.entry.blocked ? "none" : root.nearby ? "command" : root.entry.saved || root.entry.connected ? "menu" : "command"
            text: root.nearby ? root.nearbyName : root.entry.name
            statusText: root.connectedReading ? "Connected" : root.nearby ? root.entry.blocked ? root.deviceStatus() : root.failureText || root.nearbyMetadata : root.deviceStatus()
            statusSource: root.nearby ? "initial" : "observation"
            statusAtRest: root.nearby ? root.nearbyHasStatus : !!statusText
            errorText: root.nearby && !root.connectedReading ? "" : root.failureText
            implicitHeight: root.nearby ? root.nearbyBaseHeight + (root.connectedReading && errorText ? errorLabel.implicitHeight : !root.nearbyMetadata && !root.entry.blocked && root.failureText ? statusLabel.implicitHeight : 0) : baseHeight + (errorText ? errorLabel.implicitHeight : 0) + (!statusAtRest && statusText ? statusLabel.implicitHeight : 0)
            inert: root.nearby && (root.entry.blocked || root.entry.available === false)
            blocked: root.nearby && root.rowPending && root.controls.operationTarget !== root.entry.path && root.controls.operationMarked
            blockedReason: root.nearby ? root.primaryAccessibleDescription : ""
            animationsEnabled: root.animationsEnabled
            cornerScale: root.controls.detailCornerScale
            pending: root.rowPending
            commandText: root.primaryText
            commandPendingText: root.primaryPending ? root.controls.runningVerb + "…" : ""
            commandWidth: command.visible ? Math.max(root.controls.pillWidth, command.reservedLabelWidth + command.leftPadding + command.rightPadding) : 0
            focusPolicy: Qt.NoFocus
            Accessible.role: Accessible.StaticText
            Accessible.name: root.entry.name
            Accessible.description: [root.connectedReading ? root.connectedDescription : statusText, errorText].filter(Boolean).join(" · ")
            Accessible.ignored: root.nearby
            nameArea.objectName: (root.flatBluetooth ? "wirelessEntry-" : "wirelessUnusedEntry-") + root.entry.path
            nameArea.y: ((root.nearby ? root.nearbyBaseHeight : baseHeight) - nameArea.height - (statusAtRest ? Style.spaceAttached + statusLabel.implicitHeight : 0)) / 2
            nameArea.Accessible.ignored: root.nearby
            nameArea.Accessible.name: root.entry.name
            nameArea.Accessible.description: (root.connectedReading ? root.connectedDescription : root.deviceStatus()) + (root.working ? " · Operation pending" : "")
            nameLabel.objectName: (root.flatBluetooth ? "wirelessNameLabel-" : "wirelessUnusedName-") + root.entry.path
            nameLabel.Accessible.ignored: root.nearby
            statusLabel.objectName: (root.flatBluetooth ? "wirelessMetadata-" : "wirelessUnusedMetadata-") + root.entry.path
            statusLabel.visible: !root.connectedReading && !!statusLabel.text
            statusLabel.Accessible.ignored: root.connectedReading
            statusLabel.y: statusAtRest ? nameArea.y + nameArea.height + Style.spaceAttached : root.nearby ? root.nearbyBaseHeight : baseHeight
            statusLabel.color: root.nearby && root.failureText && !root.entry.blocked ? PopupStyle.error : blocked ? PopupStyle.disabledText : PopupStyle.secondary
            errorLabel.objectName: (root.flatBluetooth ? "bluetoothRowError-" : "wirelessUnusedError-") + root.entry.path
            errorLabel.Accessible.name: root.failureText
            command.objectName: "bluetoothPrimary-" + root.entry.path
            command.y: ((root.nearby ? root.nearbyBaseHeight : baseHeight) - command.height) / 2
            command.focusPolicy: root.nearby ? Qt.NoFocus : Qt.StrongFocus
            command.Accessible.ignored: root.nearby
            tooltip.keyboardFocus: root.nearby ? root.visualFocus : visualFocus
            command.Accessible.name: root.primaryAccessibleName
            command.Accessible.description: root.primaryAccessibleDescription
            command.visible: root.flatBluetooth && !root.entry.blocked && root.controls.observedPower !== null && !root.confirming && !root.prompt && !root.credentialShowing
            command.enabled: !!root.controls.controller && root.controls.controller.ready && root.controls.powered && root.entry.available !== false && !root.entry.blocked
            command.label.color: root.rowPending && !root.primaryPending && root.controls.operationMarked ? PopupStyle.disabledText : command.textColor
            menu.objectName: (root.flatBluetooth ? "wirelessMore-" : "wirelessUnusedMore-") + root.entry.path
            menu.name: "Actions for " + root.entry.name
            menu.description: menu.name
            menu.enabled: !root.entry.blocked && !root.prompt && !root.confirming
            onActivated: root.activate()
            Row {
                objectName: "bluetoothConnectedLine-" + root.entry.path
                parent: bluetoothRow.statusLabel.parent
                y: bluetoothRow.statusLabel.y
                width: bluetoothRow.nameWidth
                visible: root.connectedReading
                Text {
                    id: connectedPrefix
                    objectName: "bluetoothConnectedPrefix-" + root.entry.path
                    text: root.hasDeviceBattery ? "Connected · " : "Connected"
                    width: prefixMetrics.advanceWidth
                    font.pixelSize: Style.quietSize
                    color: PopupStyle.secondary
                    Accessible.ignored: true
                    TextMetrics {
                        id: prefixMetrics
                        font: connectedPrefix.font
                        text: connectedPrefix.text
                    }
                }
                BatteryIcon {
                    objectName: "bluetoothBattery-" + root.entry.path
                    width: 19.5
                    height: 13.5
                    y: connectedPrefix.baselineOffset - 11.25
                    visible: root.hasDeviceBattery
                    available: root.hasDeviceBattery
                    percentage: root.hasDeviceBattery ? root.entry.battery : 0
                    iconProfile: root.controls.iconProfile || "ripple"
                    fontScale: 0.75
                    color: PopupStyle.secondary
                    fillColor: PopupStyle.secondary
                    charging: false
                    holding: false
                }
                Text {
                    id: connectedTailLabel
                    objectName: "bluetoothConnectedTail-" + root.entry.path
                    width: Math.max(0, parent.width - x)
                    text: root.connectedTail ? " · " + root.connectedTail : ""
                    font.pixelSize: Style.quietSize
                    color: PopupStyle.secondary
                    elide: Text.ElideRight
                    Accessible.ignored: true
                    PopupTooltip {
                        target: connectedTailLabel
                        text: root.entry.address || root.connectedTail
                        textElided: connectedTailLabel.truncated
                        animationsEnabled: root.animationsEnabled
                    }
                }
            }
            actions: root.nearby || !(root.entry.saved || root.entry.connected) ? [] : [
                {
                    text: () => root && root.entry.trusted ? "Remove trust" : "Trust",
                    objectName: "wirelessTrust-" + root.entryPath,
                    pending: () => !!root && root.trustPending,
                    enabled: () => !!root && !!root.controls.controller && root.controls.controller.ready && root.controls.observedPower !== null,
                    pendingText: () => root && root.trustPending ? root.entry.trusted ? "Removing trust…" : "Trusting…" : "",
                    refusesPresses: () => !root || !root.controls.actionable,
                    blocked: () => !!root && root.rowPending && !root.trustPending && root.controls.operationMarked,
                    description: () => root && root.rowPending ? root.controls.waitingReason : "",
                    keepOpen: true,
                    action: function () {
                        root.controls.request("trust", root.entry.path, !root.entry.trusted);
                    }
                },
                {
                    text: "Forget device",
                    objectName: "wirelessForget-" + root.entryPath,
                    enabled: () => !!root && !!root.controls.controller && root.controls.controller.ready && root.controls.observedPower !== null,
                    refusesPresses: () => !root || !root.controls.actionable,
                    blocked: () => !!root && root.rowPending && root.controls.operationMarked,
                    description: () => root && root.rowPending ? root.controls.waitingReason : "",
                    action: function (command) {
                        root.controls.ask("forget", root.entry, null, root.rowMore, command.mapToItem(null, Qt.rect(0, 0, command.width, command.height)));
                    }
                }
            ]
        }
        Row {
            visible: !root.flatBluetooth
            // The header owns its highlight inset; the card must not indent it twice.
            x: root.wifiChoice || root.current ? -root.leftPadding : 0
            width: parent.width + (root.wifiChoice || root.current ? root.leftPadding + root.rightPadding : 0)
            spacing: root.wifiChoice ? Style.smallSpacing : Style.compactSpacing
            PopupActionRow {
                id: nameButton
                objectName: (root.flatBluetooth ? "wirelessLegacyEntry-" : "wirelessEntry-") + root.entry.path
                width: parent.width - (more.visible ? more.width + parent.spacing : 0)
                height: Math.max(root.flatBluetooth ? 44 : root.wifiChoice ? 52 : 36, labels.implicitHeight + topPadding + bottomPadding) + (rowFailure.visible ? rowFailure.height : 0)
                compact: true
                padding: 0
                horizontalPadding: root.wifiChoice || root.current ? Style.innerInset : 0
                verticalPadding: root.wifiChoice || root.current ? Style.compactSpacing : 0
                cornerRadius: root.cornerRadius
                animationsEnabled: root.animationsEnabled
                disclosure: root.current
                expanded: root.selected
                text: root.entry.name
                Accessible.name: root.flatBluetooth || root.current ? text : root.primaryAccessibleName
                Accessible.role: root.flatBluetooth ? Accessible.StaticText : Accessible.Button
                Accessible.description: [batteryMetadata.text, metadata.text].filter(text => !!text).join(" · ") + (root.current ? (root.selected ? " · Expanded" : " · Collapsed") : root.working ? " · Operation pending" : root.wifiChoice && root.canConnect ? " · Connect" : "")
                enabled: root.flatBluetooth || (!root.confirming && !root.prompt && (root.current || root.canConnect))
                focusPolicy: root.flatBluetooth ? Qt.NoFocus : Qt.StrongFocus
                background.visible: !root.flatBluetooth
                Keys.onPressed: event => {
                    if ((root.current || root.wifiChoice) && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                        event.accepted = true;
                        if (!event.isAutoRepeat)
                            nameButton.clicked();
                    } else {
                        event.accepted = false;
                    }
                }
                contentItem: Item {
                    implicitHeight: labels.implicitHeight
                    Column {
                        id: labels
                        width: parent.width - (root.current ? 28 + Style.compactSpacing : 0)
                        spacing: root.wifiChoice ? 2 : Style.smallSpacing
                        y: (parent.height - (rowFailure.visible ? rowFailure.height : 0) - height) / 2
                        Row {
                            width: parent.width
                            spacing: Style.smallSpacing
                            Controls.Label {
                                id: deviceName
                                width: batteryMetadata.visible ? Math.min(Math.ceil(Math.max(nameMetrics.width, nameMetrics.advanceWidth)), parent.width - batteryMetadata.width - parent.spacing) : parent.width
                                objectName: (root.flatBluetooth ? "wirelessLegacyName-" : "wirelessNameLabel-") + root.entry.path
                                text: root.entry.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                wrapMode: Text.NoWrap
                                font.pixelSize: Style.primarySize
                                color: root.flatBluetooth ? PopupStyle.foreground : Style.foreground
                            }
                            Controls.Label {
                                id: batteryMetadata
                                objectName: "wirelessLegacyBattery-" + root.entry.path
                                visible: root.flatBluetooth && root.controls.observedPower === true && root.controls.controller && root.controls.controller.ready && root.entry.battery !== undefined && root.entry.battery !== null
                                text: visible ? "· " + root.entry.battery + "%" : ""
                                y: deviceName.baselineOffset - baselineOffset
                                font.pixelSize: Style.secondarySize
                                color: PopupStyle.secondary
                            }
                        }
                        Controls.Label {
                            id: metadata
                            objectName: (root.flatBluetooth ? "wirelessLegacyMetadata-" : "wirelessMetadata-") + root.entry.path
                            width: parent.width
                            visible: !!text
                            text: root.flatBluetooth ? root.deviceStatus() : root.wifiChoice && root.working ? "Connecting…" : root.entry.connected ? "Connected" + (!root.controls.bluetooth && root.entry.signal !== undefined ? " · " + root.entry.signal + "%" : "") : root.controls.bluetooth ? (root.working ? "Pairing" : "") : root.entry.available === false ? "Out of range" : (root.entry.security === "psk" ? "Secured" : root.entry.security === "open" ? "Open" : "Enterprise") + (root.entry.signal !== undefined ? " · " + root.entry.signal + "%" : "") + (!root.controls.bluetooth && root.entry.security === "8021x" && !root.entry.saved ? " · Use external Wi-Fi controls" : "")
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            font.pixelSize: root.controls.bluetooth || root.wifiChoice ? Style.secondarySize : 14
                            color: root.flatBluetooth ? PopupStyle.secondary : Style.secondary
                        }
                    }
                    Controls.Label {
                        id: rowFailure
                        objectName: "wirelessLegacyError-" + root.entry.path
                        width: parent.width
                        y: parent.height - height
                        visible: !!root.failureText
                        text: root.failureText
                        textFormat: Text.PlainText
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                        Accessible.name: text
                        font.pixelSize: Style.secondarySize
                        color: PopupStyle.error
                        PopupTooltip {
                            target: rowFailure
                            text: root.failureText
                            textElided: rowFailure.truncated
                            animationsEnabled: root.animationsEnabled
                        }
                    }
                    Item {
                        width: 28
                        height: parent.height
                        anchors.right: parent.right
                        visible: root.current
                        UtilityIcon {
                            objectName: "wirelessEntryChevron"
                            anchors.centerIn: parent
                            kind: root.selected ? "up" : "down"
                            color: nameButton.textColor
                        }
                    }
                }
                onClicked: {
                    if (root.flatBluetooth)
                        return;
                    if (root.current)
                        root.controls.selectEntry(root.entry.path, nameButton);
                    else
                        root.activate();
                }
            }
            PopupActionRow {
                id: more
                circularHover: true
                cornerRadius: root.cornerRadius
                animationsEnabled: root.animationsEnabled
                objectName: (root.flatBluetooth ? "wirelessLegacyMore-" : "wirelessMore-") + root.entry.path
                compact: true
                width: root.flatBluetooth ? 32 : root.wifiChoice ? 36 : 28
                font.pixelSize: root.flatBluetooth ? Style.popupDetailTextSize : Style.secondarySize
                implicitHeight: root.flatBluetooth ? 32 : 36
                horizontalPadding: Style.smallSpacing
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.flatBluetooth && !root.current && root.entry.saved
                text: root.current ? "" : "⋮"
                contentItem: Item {
                    UtilityIcon {
                        objectName: "wirelessEntryChevron"
                        anchors.centerIn: parent
                        visible: root.current
                        kind: root.selected ? "up" : "down"
                        color: more.textColor
                    }
                    Controls.Label {
                        objectName: "wirelessMoreGlyph"
                        anchors.fill: parent
                        visible: !root.current
                        text: more.text
                        font: more.font
                        color: more.textColor
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
                Accessible.name: "Actions for " + root.entry.name
                disclosure: true
                expanded: root.selected
                enabled: !root.prompt && !root.confirming
                onClicked: root.controls.selectEntry(root.entry.path, more)
            }
        }
        PopupActionRow {
            id: primary
            cornerRadius: root.cornerRadius
            font.pixelSize: Style.primarySize
            animationsEnabled: root.animationsEnabled
            objectName: "wirelessPrimary-" + root.entry.path
            x: -Style.innerInset
            width: parent.width + 2 * Style.innerInset
            compact: true
            tonal: true
            fillOpacity: Math.max(0.8, PopupStyle.buttonFillOpacity)
            implicitHeight: Math.max(36, contentItem.implicitHeight + topPadding + bottomPadding)
            visible: !root.flatBluetooth && !root.current && !root.wifiChoice && !root.confirming && !root.prompt
            text: root.primaryText
            Accessible.name: root.primaryAccessibleName
            Accessible.description: root.primaryAccessibleDescription
            enabled: root.canConnect
            onClicked: root.activate()
        }
        ExpandingSection {
            animationsEnabled: root.animationsEnabled
            objectName: "wirelessActions-" + root.entry.path
            x: 0
            width: parent.width - 2 * x
            spacing: Style.compactSpacing
            expanded: !root.flatBluetooth && root.selected && !root.confirming && !root.prompt
            focusTarget: root.current ? nameButton : more
            Rectangle {
                objectName: "wirelessActionsSeparator"
                width: parent.width
                height: 1
                color: PopupStyle.popupEdge
            }
            PropertyList {
                objectName: "wirelessConnectionDetails"
                width: parent.width
                visible: rows.length > 0
                background: null
                horizontalPadding: 0
                rows: root.connectionDetails
            }
            PopupActionRow {
                animationsEnabled: root.animationsEnabled
                width: parent.width
                compact: true
                fillOpacity: Math.max(0.8, PopupStyle.buttonFillOpacity)
                implicitHeight: Math.max(36, contentItem.implicitHeight + topPadding + bottomPadding)
                visible: root.controls.bluetooth && root.entry.saved
                tonal: true
                cornerRadius: root.cornerRadius
                objectName: root.flatBluetooth ? "wirelessLegacyTrust-" + root.entry.path : "wirelessTrust-" + root.entry.path
                text: root.entry.trusted ? "Remove trust" : "Trust"
                enabled: root.controls.actionable
                onClicked: root.controls.ask("trust", root.entry, !root.entry.trusted, more)
            }
            Row {
                objectName: "wirelessCommandFooter"
                width: parent.width
                spacing: Style.compactSpacing
                visible: root.current || root.entry.saved
                PopupActionRow {
                    id: disconnect
                    animationsEnabled: root.animationsEnabled
                    objectName: "wirelessDisconnect"
                    cornerRadius: root.cornerRadius
                    font.pixelSize: Style.primarySize
                    width: root.entry.saved ? (parent.width - parent.spacing) / 2 : parent.width
                    height: Math.max(36, implicitHeight, forget.implicitHeight)
                    compact: true
                    tonal: true
                    visible: root.current
                    text: root.primaryText
                    Accessible.name: root.primaryAccessibleName
                    Accessible.description: root.primaryAccessibleDescription
                    enabled: root.canConnect
                    onClicked: root.activate()
                }
                PopupActionRow {
                    id: forget
                    animationsEnabled: root.animationsEnabled
                    objectName: root.flatBluetooth ? "wirelessLegacyForget-" + root.entry.path : "wirelessForget-" + root.entry.path
                    cornerRadius: root.cornerRadius
                    font.pixelSize: Style.primarySize
                    width: root.current ? (parent.width - parent.spacing) / 2 : parent.width
                    height: Math.max(36, implicitHeight, disconnect.implicitHeight)
                    compact: true
                    tonal: true
                    visible: root.entry.saved
                    text: "Forget"
                    enabled: root.controls.actionable
                    onClicked: root.controls.ask("forget", root.entry, null, root.current ? nameButton : more)
                }
            }
        }
        Column {
            x: 0
            width: parent.width - 2 * x
            visible: root.confirming
            opacity: confirmationEntrance.amount
            spacing: Style.spacing
            onVisibleChanged: {
                if (visible)
                    (root.flatBluetooth ? cancelConfirmation : legacyCancelConfirmation).forceActiveFocus(Qt.TabFocusReason);
            }
            SelectableLabel {
                id: confirmationQuestion
                objectName: "wirelessConfirmationText"
                width: parent.width
                text: !root.confirming ? "" : root.flatBluetooth ? "Forget " + root.entry.name + "? Pair it again to reconnect." : root.controls.confirmation.action === "forget" ? (root.controls.bluetooth ? "Forget device?" : "Forget network?") : root.controls.confirmation.value ? "Trust device?" : "Remove trust?"
                wrapMode: Text.Wrap
                color: root.flatBluetooth ? PopupStyle.foreground : Style.foreground
                font.pixelSize: Style.primarySize
            }
            Item {
                width: parent.width
                visible: root.flatBluetooth
                height: root.confirming && root.controls.confirmation.triggerRect ? Math.max(0, root.controls.confirmation.triggerRect.y + root.controls.confirmation.triggerRect.height - parent.mapToItem(null, 0, 0).y - confirmationQuestion.height - 2 * parent.spacing) : 0
            }
            Row {
                id: confirmationPair
                width: parent.width
                visible: root.flatBluetooth
                spacing: Style.compactSpacing
                PopupFocusGroup {
                    members: root.flatBluetooth ? [cancelConfirmation, confirmForget] : []
                    axis: "horizontal"
                    tabWalk: true
                }
                PopupCommand {
                    id: cancelConfirmation
                    cornerScale: root.controls.detailCornerScale
                    animationsEnabled: root.animationsEnabled
                    objectName: root.flatBluetooth ? "wirelessCancelConfirmation" : "wirelessUnusedCancelConfirmation"
                    width: (parent.width - parent.spacing) / 2
                    text: "Cancel"
                    tier: root.flatBluetooth ? "quiet" : "direct"
                    onClicked: root.controls.cancelConfirmation(cancelConfirmation.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason)
                }
                PopupDetailCommand {
                    id: confirmForget
                    animationsEnabled: root.animationsEnabled
                    objectName: root.flatBluetooth ? "wirelessConfirm" : "wirelessUnusedConfirm"
                    cornerScale: root.controls.detailCornerScale
                    width: (parent.width - parent.spacing) / 2
                    text: !root.confirming ? "Confirm" : root.controls.confirmation.action === "forget" ? "Forget" : root.controls.confirmation.value ? "Trust" : "Remove trust"
                    enabled: !!root.controls.controller && root.controls.controller.ready && root.controls.observedPower !== null
                    pending: root.rowPending
                    label.color: root.rowPending && root.controls.operationMarked ? PopupStyle.disabledText : textColor
                    Accessible.description: root.rowPending ? root.controls.waitingReason : ""
                    onClicked: {
                        if (!root.controls.actionable)
                            return;
                        const value = root.controls.confirmation;
                        root.controls.confirmation = null;
                        root.controls.request(value.action, value.target, value.value);
                    }
                }
            }
            Row {
                width: parent.width
                visible: !root.flatBluetooth
                spacing: Style.compactSpacing
                PopupActionRow {
                    id: legacyCancelConfirmation
                    objectName: root.flatBluetooth ? "wirelessLegacyCancelConfirmation" : "wirelessCancelConfirmation"
                    cornerRadius: root.cornerRadius
                    animationsEnabled: root.animationsEnabled
                    width: (parent.width - parent.spacing) / 2
                    grouped: true
                    tonal: true
                    fillOpacity: Math.max(0.8, PopupStyle.buttonFillOpacity)
                    text: "Cancel"
                    onClicked: root.controls.cancelConfirmation(visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason)
                }
                PopupActionRow {
                    objectName: root.flatBluetooth ? "wirelessLegacyConfirm" : "wirelessConfirm"
                    cornerRadius: root.cornerRadius
                    animationsEnabled: root.animationsEnabled
                    width: (parent.width - parent.spacing) / 2
                    grouped: true
                    tonal: true
                    fillOpacity: Math.max(0.8, PopupStyle.buttonFillOpacity)
                    text: !root.confirming ? "Confirm" : root.controls.confirmation.action === "forget" ? "Forget" : root.controls.confirmation.value ? "Trust" : "Remove trust"
                    enabled: root.controls.actionable
                    onClicked: {
                        const value = root.controls.confirmation;
                        root.controls.confirmation = null;
                        root.controls.request(value.action, value.target, value.value);
                    }
                }
            }
        }
        PopupCredentialPrompt {
            id: credential
            objectName: "wirelessCredential-" + root.entry.path
            width: parent.width
            active: false
            visible: showing || departureHeight > 0
            lease: root.credentialContext ? root.credentialContext.lease : ""
            requestId: root.credentialContext ? root.credentialContext.originalRequestId : 0
            target: root.credentialContext ? root.credentialContext.target : ""
            promptId: root.credentialContext ? root.credentialContext.promptId : ""
            contextCurrent: root.credentialContext !== null
            controllerReady: !!root.controls.controller && root.controls.controller.ready
            pointerInFreezeZone: root.controls.pointerInInventory
            animationsEnabled: root.animationsEnabled
            returnFocus: root
            displayText: root.credentialKind === "DisplayPinCode" || root.entry.icon === "input-keyboard" ? "Type this code on the keyboard, then press Enter." : "Enter this code on the device."
            onResponseRequested: (value, retry) => root.respondCredential(value, retry)
            onCancelled: {
                root.closeCredential("cancel");
                root.controls.cancelOperation();
                root.forceActiveFocus(Qt.OtherFocusReason);
                Qt.callLater(() => {
                    if (root && root.nearby && root.visible && root.enabled)
                        root.forceActiveFocus(Qt.OtherFocusReason);
                });
            }
            onRevealRequested: bottom => root.controls.revealCredential(credential, bottom)
            onImplicitHeightChanged: if (showing)
                root.controls.revealCredential(credential, implicitHeight + validationRoom)
        }
        Column {
            x: 0
            width: parent.width - 2 * x
            visible: !root.nearby && !!root.prompt
            opacity: promptEntrance.amount
            spacing: Style.spacing
            SelectableLabel {
                objectName: root.nearby ? "wirelessLegacyPrompt" : "wirelessPrompt"
                width: parent.width
                text: !root.prompt ? "" : root.prompt.kind === "RequestConfirmation" ? "Confirm code" : root.prompt.display ? "Enter on device" : root.prompt.kind === "RequestPassphrase" ? "Password" : "PIN / passkey"
                color: root.flatBluetooth ? PopupStyle.foreground : Style.foreground
                font.pixelSize: Style.secondarySize
            }
            SelectableLabel {
                width: parent.width
                visible: !!root.prompt && !!root.prompt.code
                objectName: root.nearby ? "wirelessLegacyCode" : "wirelessCode"
                text: root.prompt ? root.prompt.code || "" : ""
                color: root.flatBluetooth ? PopupStyle.foreground : Style.foreground
                font.family: root.flatBluetooth ? root.font.family : Style.monospaceFontFamily
                font.pixelSize: Style.headingSize
            }
            Controls.TextField {
                id: password
                objectName: root.nearby ? "wirelessLegacyPassword" : "wirelessPassword"
                width: parent.width
                visible: !!root.prompt && !root.prompt.display && root.prompt.kind !== "RequestConfirmation"
                onVisibleChanged: {
                    if (visible && (root.wifiChoice || root.flatBluetooth))
                        forceActiveFocus(Qt.TabFocusReason);
                }
                echoMode: TextInput.Password
                maximumLength: 63
                selectByMouse: false
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                placeholderText: root.controls.bluetooth ? "PIN / passkey" : "Password"
                placeholderTextColor: root.flatBluetooth ? PopupStyle.secondary : Style.secondary
                Accessible.name: placeholderText
                color: root.flatBluetooth ? PopupStyle.foreground : Style.foreground
                font.pixelSize: Style.primarySize
                padding: Style.innerInset
                background: Rectangle {
                    radius: root.cornerRadius
                    color: root.flatBluetooth ? PopupStyle.popupSurface : Style.surface
                    PopupFocusRing {
                        active: password.activeFocus
                        targetRadius: root.cornerRadius
                    }
                }
            }
            Row {
                width: parent.width
                spacing: Style.compactSpacing
                PopupActionRow {
                    id: cancelPrompt
                    objectName: root.nearby ? "wirelessLegacyCancelPrompt" : "wirelessCancelPrompt"
                    animationsEnabled: root.animationsEnabled
                    width: (parent.width - parent.spacing) / 2
                    grouped: true
                    tonal: true
                    fillOpacity: Math.max(0.8, PopupStyle.buttonFillOpacity)
                    text: "Cancel"
                    cornerRadius: root.cornerRadius
                    onClicked: root.controls.cancelOperation(cancelPrompt.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason)
                }
                PopupActionRow {
                    animationsEnabled: root.animationsEnabled
                    objectName: root.nearby ? "wirelessLegacyRespond" : "wirelessRespond"
                    cornerRadius: root.cornerRadius
                    width: (parent.width - parent.spacing) / 2
                    grouped: true
                    tonal: true
                    fillOpacity: Math.max(0.8, PopupStyle.buttonFillOpacity)
                    visible: !!root.prompt && !root.prompt.display
                    text: root.prompt && root.prompt.kind === "RequestConfirmation" ? "Confirm" : root.controls.bluetooth ? "Pair" : "Connect"
                    onClicked: {
                        if (root.prompt)
                            root.controls.controller.respond(root.controls.lease, root.prompt.id, root.prompt.kind === "RequestConfirmation" ? true : password.text);
                        password.clear();
                    }
                }
            }
        }
        PopupActionRow {
            animationsEnabled: root.animationsEnabled
            objectName: root.nearby ? "wirelessLegacyCancel" : "wirelessCancel"
            cornerRadius: root.cornerRadius
            font.pixelSize: Style.primarySize
            width: parent.width
            compact: true
            tonal: true
            fillOpacity: Math.max(0.8, PopupStyle.buttonFillOpacity)
            implicitHeight: Math.max(36, contentItem.implicitHeight + topPadding + bottomPadding)
            visible: !root.nearby && root.working && !root.prompt && !(root.flatBluetooth && ["connect", "disconnect", "forget", "trust"].includes(root.controls.operationAction))
            text: root.controls.cancelRequested ? "Cancelling…" : "Cancel"
            enabled: !root.controls.cancelRequested
            onClicked: root.controls.cancelOperation()
        }
        SelectableLabel {
            objectName: "wirelessEntryError"
            width: parent.width
            visible: !root.flatBluetooth && !!text && root.controls.operationTarget === root.entry.path
            text: root.controls.actionError
            wrapMode: Text.Wrap
            font.pixelSize: Style.secondarySize
            color: root.flatBluetooth ? PopupStyle.error : Style.foreground
        }
    }
    function deviceStatus() {
        const stale = !controls.controller || !controls.controller.ready;
        if (stale || !flatBluetooth && controls.observedPower === null)
            return "Unknown";
        if (working && !flatBluetooth)
            return controls.operationAction === "pair" ? "Pairing…" : "Working…";
        if (entry.blocked)
            return flatBluetooth ? "Blocked · Unblock with bluetoothctl" : "Blocked";
        if (entry.available === false)
            return "Out of range";
        return "";
    }
}
