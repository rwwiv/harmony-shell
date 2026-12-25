pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    readonly property var adwaita: controls.adwaita
    readonly property color secondary: adwaita?.secondary ?? PopupStyle.secondary
    readonly property color disabledInk: adwaita?.disabled ?? PopupStyle.disabledText
    property bool animationsEnabled: true
    property int credentialFocusReason: Qt.OtherFocusReason
    required property var controls
    required property var entry
    readonly property string entryPath: entry.path
    readonly property bool flatBluetooth: controls.flatBluetooth
    readonly property bool nearby: flatBluetooth && entry.nearby === true
    readonly property bool hasDeviceActions: !nearby && (entry.saved || entry.connected)
    readonly property bool partialPair: flatBluetooth && entry.saved && !entry.connected && controls.partialEntries.some(item => item.path === entry.path)
    readonly property string nearbyName: entry.named === false ? "Unnamed device" : entry.name
    readonly property bool connectedReading: flatBluetooth && entry.connected && !entry.blocked && !!controls.controller && controls.controller.ready && controls.observedPower === true
    readonly property bool hasDeviceBattery: connectedReading && typeof entry.battery === "number" && Number.isFinite(entry.battery) && entry.battery >= 0 && entry.battery <= 100
    readonly property string connectedTail: connectedReading && typeof controls.collisionTail === "function" ? controls.collisionTail(entry, bluetoothRow.nameWidth) : ""
    readonly property string connectedDescription: "Connected" + (hasDeviceBattery ? ", battery " + entry.battery + "%" : "") + (connectedTail ? ", " + (entry.address || connectedTail) : "")
    readonly property string nearbyMetadata: nearby && typeof controls.nearbyStatus === "function" ? controls.nearbyStatus(entry) : ""
    readonly property bool nearbyHasStatus: !!nearbyMetadata || !!entry.blocked || connectedReading
    onNearbyHasStatusChanged: if (nearby && bluetoothRow)
        bluetoothRow.statusAtRest = nearbyHasStatus
    readonly property real nearbyBaseHeight: adwaita ? bluetoothRow.baseHeight
        : nearbyMetadata || entry.blocked || connectedReading ? Math.max(53.2, bluetoothRow.nameLabel.implicitHeight + Style.spaceAttached + bluetoothRow.statusLabel.implicitHeight + 2 * Style.spaceRelated) : Style.popupDeviceHeight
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
            if (["trusting", "connecting"].includes(controls.controller.phase)) {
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
        credential.open(credentialFocusReason);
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
    opacity: entry.departed ? 0 : 1
    enabled: !entry.departed
    focusPolicy: nearby ? Qt.StrongFocus : Qt.NoFocus
    Accessible.ignored: !nearby || !!entry.departed
    readonly property bool nearbyAction: nearby && !entry.departed && !bluetoothRow.inert && bluetoothPrimary.visible
    Accessible.role: nearbyAction ? Accessible.Button : nearby ? Accessible.StaticText : Accessible.NoRole
    Accessible.name: nearbyAction ? primaryText + " " + nearbyName : nearby ? nearbyName : ""
    Accessible.onPressAction: if (nearbyAction)
        bluetoothRow.activate()
    Accessible.description: nearby ? [connectedReading ? connectedDescription : bluetoothRow.statusText, connectedReading ? failureText : "", credentialShowing ? credentialWait : rowPending ? primaryAccessibleDescription : ""].filter(Boolean).join(" · ") : ""
    Keys.onPressed: event => {
        event.accepted = nearby && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key);
        if (event.accepted && !event.isAutoRepeat && nearbyAction)
            bluetoothRow.activate();
    }
    TapHandler {
        enabled: root.nearby
        onPressedChanged: if (pressed)
            root.forceActiveFocus(Qt.MouseFocusReason)
    }
    readonly property bool selected: controls.selectedPath === entry.path
    readonly property bool confirming: !!controls.confirmation && controls.confirmation.target === entry.path
    readonly property var prompt: controls.operationTarget === entry.path ? controls.prompt : null
    readonly property bool working: !!controls.controller && controls.controller.busy && controls.operationTarget === entry.path
    readonly property bool rowPending: flatBluetooth && !!controls.controller && (controls.controller.busy || controls.controller.pending || controls.hasCredential)
    readonly property bool primaryPending: working && ["connect", "disconnect", "pair"].includes(controls.operationAction)
    readonly property bool trustPending: working && controls.operationAction === "trust"
    readonly property string failureText: {
        const target = controls.operationTarget === entry.path;
        if (nearby || partialPair && !working && (!target || ["pair", "connect"].includes(controls.operationAction)))
            return controls.pairingFailure(entry);
        if (!flatBluetooth || !target || !controls.actionError)
            return "";
        return ({
                connect: "Could not connect.",
                disconnect: "Could not disconnect.",
                trust: "Could not change trust."
            }[controls.operationAction] || controls.actionError);
    }
    readonly property string primaryText: working && !flatBluetooth ? "Working…" : entry.blocked && !flatBluetooth ? "Blocked" : entry.connected ? "Disconnect" : !entry.saved ? "Pair" : "Connect"
    readonly property string primaryAccessibleName: (entry.connected ? "Disconnect" : !entry.saved ? "Pair" : "Connect") + " " + entry.name
    readonly property string primaryAccessibleDescription: controls.powerChanging ? "Waiting: " + controls.powerStatus : rowPending ? controls.waitingReason : working ? primaryText + " Operation pending" : connectedReading ? connectedDescription : entry.blocked ? "Blocked" : ""
    readonly property bool canConnect: controls.actionable && controls.powered && entry.available !== false && !entry.blocked
    TextMetrics {
        id: nameMetrics
        font: deviceName.font
        text: root.entry.name
    }
    padding: Style.innerInset
    leftPadding: flatBluetooth ? 0 : Style.innerInset
    rightPadding: flatBluetooth ? 0 : Style.innerInset
    topPadding: flatBluetooth ? 0 : Style.innerInset
    bottomPadding: flatBluetooth ? 0 : Style.innerInset
    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding
    background: Rectangle {
        radius: root.cornerRadius
        color: root.flatBluetooth ? "transparent" : PopupStyle.translucent(PopupStyle.palette.list.color, PopupStyle.palette.list.opacity)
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
        adwaita: root.adwaita
        target: bluetoothRow.errorLabel
        text: root.failureText
        textElided: bluetoothRow.errorLabel.truncated
        animationsEnabled: root.animationsEnabled
    }
    PopupTooltip {
        adwaita: root.adwaita
        target: bluetoothRow.statusLabel
        text: root.failureText
        textElided: root.nearby && !!root.failureText && bluetoothRow.statusLabel.truncated
        animationsEnabled: root.animationsEnabled
    }
    PopupFocusRing {
        parent: bluetoothRow
        active: root.nearby && root.visualFocus
        inset: true
        targetRadius: root.adwaita?.controlRadius ?? (Style.popupInnerRadius * root.controls.detailCornerScale)
        ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
    }
    onSelectedChanged: if (!selected && rowMore.opened)
        rowMore.closeDropdown()
    onTrustPendingChanged: if (!trustPending && rowMore.opened && !controls.actionError)
        rowMore.closeDropdown()
    function activate(anchor) {
        if (!canConnect)
            return;
        controls.operationAnchor = flatBluetooth ? (anchor || bluetoothPrimary) : nameButton;
        credentialFocusReason = visualFocus || controls.operationAnchor.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason;
        if (flatBluetooth) {
            const fresh = controls.entries.find(item => item.path === entry.path);
            if (!fresh || fresh.adapter !== entry.adapter || fresh.available === false || fresh.blocked)
                return;
            controls.request(fresh.connected ? "disconnect" : !fresh.saved ? "pair" : "connect", fresh.path, null);
        } else
            controls.request(entry.connected ? "disconnect" : !entry.saved ? "pair" : "connect", entry.path, null);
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
            adwaita: root.adwaita
            wirelessSpacing: root.flatBluetooth || !!root.adwaita
            boxed: !root.nearby
            objectName: "wirelessListRow-" + root.entry.path
            visible: root.flatBluetooth
            width: parent.width
            variant: "action"
            lane: root.entry.blocked ? "none" : root.nearby ? "command" : root.entry.saved || root.entry.connected ? "menu" : "command"
            text: root.nearby ? root.nearbyName : root.entry.name
            statusText: root.connectedReading ? "Connected" : root.nearby ? root.entry.blocked ? root.deviceStatus() : root.failureText || root.nearbyMetadata
                : root.deviceStatus() || (root.adwaita && root.entry.saved ? qsTr("Saved") : "")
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
            nameArea.y: ((root.nearby ? root.nearbyBaseHeight : baseHeight) - nameArea.height - (statusAtRest ? titleGap + statusLabel.implicitHeight : 0)) / 2
            nameArea.Accessible.ignored: root.nearby
            nameArea.Accessible.name: root.entry.name
            nameArea.Accessible.description: (root.connectedReading ? root.connectedDescription : root.deviceStatus()) + (root.working ? " · Operation pending" : "")
            nameLabel.objectName: (root.flatBluetooth ? "wirelessNameLabel-" : "wirelessUnusedName-") + root.entry.path
            nameLabel.Accessible.ignored: root.nearby
            statusLabel.objectName: (root.flatBluetooth ? "wirelessMetadata-" : "wirelessUnusedMetadata-") + root.entry.path
            statusLabel.visible: !root.connectedReading && !!statusLabel.text
            statusLabel.Accessible.ignored: root.connectedReading
            statusLabel.y: statusAtRest ? nameArea.y + nameArea.height + titleGap : root.nearby ? root.nearbyBaseHeight : baseHeight
            statusLabel.color: root.nearby && root.failureText && !root.entry.blocked ? root.adwaita?.error ?? PopupStyle.error : blocked ? root.disabledInk : root.secondary
            errorLabel.objectName: (root.flatBluetooth ? "bluetoothRowError-" : "wirelessUnusedError-") + root.entry.path
            errorLabel.Accessible.name: root.failureText
            readingLeading: root.flatBluetooth
            // While pairing asks for input or a confirmation is open, the row shares one quiet card the width of the row highlight.
            Rectangle {
                objectName: "pairingCard-" + root.entry.path
                z: -2
                x: -bluetoothRow.feedbackInset
                width: bluetoothRow.width + 2 * bluetoothRow.feedbackInset
                height: root.contentItem.height
                radius: root.adwaita?.groupRadius ?? (Style.popupInnerRadius * root.controls.detailCornerScale)
                color: root.adwaita?.group ?? PopupStyle.translucent(PopupStyle.foreground, 0.04)
                border.width: root.adwaita?.light ? 1 : 0
                border.color: root.adwaita?.light ? root.adwaita.ink(0.12) : "transparent"
                visible: root.flatBluetooth && (root.nearby && credential.visible || root.confirming && !root.adwaita)
            }
            readingSlot.y: ((root.nearby ? root.nearbyBaseHeight : baseHeight) - Style.popupListReadingSize) / 2
            readingComponent: Component {
                GlyphIcon {
                    objectName: "bluetoothDeviceGlyph-" + root.entry.path
                    text: root.controls.deviceGlyph(root.entry)
                    fontSize: Style.popupListReadingSize
                    verticalInkCentered: true
                    color: root.connectedReading ? root.adwaita?.accent ?? PopupStyle.activeBackground : root.secondary
                }
            }
            command.objectName: "bluetoothPrimary-" + root.entry.path
            popupHost: root.controls.popupHost
            // The Network Disconnect pill's compact geometry, independent of filled buttons.
            command.minimumTargetHeight: Style.popupTrailingActionWidth
            command.paintVerticalInset: root.adwaita ? 0 : 2
            command.paintRadius: Style.popupDetailRadius
            command.topPadding: 2
            command.bottomPadding: 2
            command.font.pixelSize: Style.quietSize
            command.leftPadding: Style.spaceAttached
            command.rightPadding: Style.spaceAttached
            command.y: ((root.nearby ? root.nearbyBaseHeight : baseHeight) - command.height) / 2
            command.focusPolicy: root.nearby ? Qt.NoFocus : Qt.StrongFocus
            command.Accessible.ignored: root.nearby
            tooltip.keyboardFocus: root.nearby ? root.visualFocus : visualFocus
            command.Accessible.name: root.primaryAccessibleName
            command.Accessible.description: root.primaryAccessibleDescription
            command.visible: root.flatBluetooth && !root.entry.blocked && root.controls.observedPower !== null && !root.confirming && !root.prompt && !root.credentialShowing
            command.enabled: !!root.controls.controller && root.controls.controller.ready && root.controls.powered && root.entry.available !== false && !root.entry.blocked
            command.label.color: root.rowPending && !root.primaryPending && root.controls.operationMarked ? root.disabledInk : command.textColor
            menu.objectName: (root.flatBluetooth ? "wirelessMore-" : "wirelessUnusedMore-") + root.entry.path
            menu.name: "Actions for " + root.entry.name
            menu.description: menu.name
            menu.enabled: !root.entry.blocked && !root.prompt && !root.confirming
            onActivated: root.activate()
            Text {
                id: connectedLine
                objectName: "bluetoothConnectedLine-" + root.entry.path
                parent: bluetoothRow.statusLabel.parent
                x: bluetoothRow.textX
                y: bluetoothRow.statusLabel.y
                width: Math.max(0, bluetoothRow.nameWidth - (root.hasDeviceBattery ? root.controls.batteryColumnWidth + Style.spaceRelated : 0))
                visible: root.connectedReading
                text: ["Connected", root.connectedTail].filter(Boolean).join(" · ")
                font.pixelSize: Style.quietSize
                color: root.secondary
                elide: Text.ElideRight
                Accessible.ignored: true
                PopupTooltip {
                    adwaita: root.adwaita
                    target: connectedLine
                    text: root.entry.address || root.connectedTail
                    textElided: connectedLine.truncated && !!root.connectedTail
                    animationsEnabled: root.animationsEnabled
                }
            }
            // Battery ends the text column on the status line, so every row shares one column.
            Row {
                objectName: "bluetoothBattery-" + root.entry.path
                parent: bluetoothRow.statusLabel.parent
                x: bluetoothRow.textX + bluetoothRow.nameWidth - width
                y: bluetoothRow.statusLabel.y
                layoutDirection: Qt.RightToLeft
                spacing: Style.spaceAttached
                visible: root.hasDeviceBattery
                Text {
                    id: batteryText
                    objectName: "bluetoothBatteryText-" + root.entry.path
                    text: root.hasDeviceBattery ? root.entry.battery + "%" : ""
                    font.pixelSize: Style.quietSize
                    font.features: {
                        "tnum": 1
                    }
                    color: root.secondary
                    Accessible.ignored: true
                }
                BatteryIcon {
                    width: 19.5
                    height: 13.5
                    y: batteryText.baselineOffset - 11.25
                    available: root.hasDeviceBattery
                    percentage: root.hasDeviceBattery ? root.entry.battery : 0
                    color: root.secondary
                    fillColor: root.secondary
                    charging: false
                    holding: false
                }
            }
            // PopupOverflow closes when its action list changes. Keep the list
            // stable across snapshots; the callbacks read the current entry.
            actions: !root.hasDeviceActions ? [] : [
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
                        root.controls.confirmationFocusReason = command && command.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason;
                        root.controls.ask("forget", root.entry, null, root.rowMore, command.mapToItem(null, Qt.rect(0, 0, command.width, command.height)));
                    }
                }
            ]
        }
        Row {
            visible: !root.flatBluetooth
            width: parent.width
            spacing: Style.compactSpacing
            PopupActionRow {
                id: nameButton
                objectName: (root.flatBluetooth ? "wirelessLegacyEntry-" : "wirelessEntry-") + root.entry.path
                width: parent.width - (more.visible ? more.width + parent.spacing : 0)
                height: Math.max(root.flatBluetooth ? 44 : 36, labels.implicitHeight + topPadding + bottomPadding) + (rowFailure.visible ? rowFailure.height : 0)
                compact: true
                padding: 0
                horizontalPadding: 0
                verticalPadding: 0
                cornerRadius: root.cornerRadius
                animationsEnabled: root.animationsEnabled
                text: root.entry.name
                Accessible.name: root.flatBluetooth ? text : root.primaryAccessibleName
                Accessible.role: root.flatBluetooth ? Accessible.StaticText : Accessible.Button
                Accessible.description: [batteryMetadata.text, metadata.text].filter(text => !!text).join(" · ") + (root.working ? " · Operation pending" : "")
                enabled: root.flatBluetooth || (!root.confirming && !root.prompt && root.canConnect)
                focusPolicy: root.flatBluetooth ? Qt.NoFocus : Qt.StrongFocus
                background.visible: !root.flatBluetooth
                contentItem: Item {
                    implicitHeight: labels.implicitHeight
                    Column {
                        id: labels
                        width: parent.width
                        spacing: Style.smallSpacing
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
                                color: root.flatBluetooth ? PopupStyle.foreground : PopupStyle.foreground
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
                            text: root.flatBluetooth ? root.deviceStatus() : root.entry.connected ? "Connected" : root.working ? "Pairing" : ""
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            font.pixelSize: Style.secondarySize
                            color: root.flatBluetooth ? PopupStyle.secondary : PopupStyle.secondary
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
                }
                onClicked: {
                    if (root.flatBluetooth)
                        return;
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
                width: root.flatBluetooth ? 32 : 28
                font.pixelSize: root.flatBluetooth ? Style.popupDetailTextSize : Style.secondarySize
                implicitHeight: root.flatBluetooth ? 32 : 36
                horizontalPadding: Style.smallSpacing
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.flatBluetooth && root.entry.saved
                text: "⋮"
                contentItem: Item {
                    Controls.Label {
                        objectName: "wirelessMoreGlyph"
                        anchors.fill: parent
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
            visible: !root.flatBluetooth && !root.confirming && !root.prompt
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
            focusTarget: more
            Rectangle {
                objectName: "wirelessActionsSeparator"
                width: parent.width
                height: 1
                color: PopupStyle.popupEdge
            }
            PopupActionRow {
                animationsEnabled: root.animationsEnabled
                width: parent.width
                compact: true
                fillOpacity: Math.max(0.8, PopupStyle.buttonFillOpacity)
                implicitHeight: Math.max(36, contentItem.implicitHeight + topPadding + bottomPadding)
                visible: root.entry.saved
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
                visible: root.entry.saved
                PopupActionRow {
                    id: forget
                    animationsEnabled: root.animationsEnabled
                    objectName: root.flatBluetooth ? "wirelessLegacyForget-" + root.entry.path : "wirelessForget-" + root.entry.path
                    cornerRadius: root.cornerRadius
                    font.pixelSize: Style.primarySize
                    width: parent.width
                    height: Math.max(36, implicitHeight)
                    compact: true
                    tonal: true
                    visible: root.entry.saved
                    text: "Forget"
                    enabled: root.controls.actionable
                    onClicked: root.controls.ask("forget", root.entry, null, more)
                }
            }
        }
        Column {
            // Like the pairing prompt: on the row's text column, 8px off the card edge.
            x: root.flatBluetooth ? bluetoothRow.textX : 0
            width: parent.width - x - (root.flatBluetooth ? bluetoothRow.trailingInset : 0)
            visible: root.confirming
            opacity: confirmationEntrance.amount
            spacing: Style.innerInset
            // The card's bottom matches the prompt's group gap below its buttons.
            bottomPadding: root.flatBluetooth ? Style.spaceGroup : 0
            onVisibleChanged: {
                if (visible)
                    (root.flatBluetooth ? cancelConfirmation : legacyCancelConfirmation).forceActiveFocus(root.flatBluetooth ? root.controls.confirmationFocusReason : Qt.TabFocusReason);
            }
            SelectableLabel {
                id: confirmationQuestion
                objectName: "wirelessConfirmationText"
                width: parent.width
                text: !root.confirming ? "" : root.flatBluetooth ? "Forget " + root.entry.name + "? Pair it again to reconnect." : root.controls.confirmation.action === "forget" ? "Forget device?" : root.controls.confirmation.value ? "Trust device?" : "Remove trust?"
                wrapMode: Text.Wrap
                color: root.adwaita?.foreground ?? PopupStyle.foreground
                font.pixelSize: Style.primarySize
            }
            Row {
                id: confirmationPair
                width: parent.width
                visible: root.flatBluetooth
                spacing: Style.spaceGroup
                // Right-aligned pair, as in the pairing prompt: the verb ends on the column edge.
                layoutDirection: Qt.RightToLeft
                PopupFocusGroup {
                    members: root.flatBluetooth ? [cancelConfirmation, confirmForget] : []
                    axis: "horizontal"
                    tabWalk: true
                }
                PopupDetailCommand {
                    id: confirmForget
                    adwaita: root.adwaita
                    animationsEnabled: root.animationsEnabled
                    objectName: root.flatBluetooth ? "wirelessConfirm" : "wirelessUnusedConfirm"
                    cornerScale: root.controls.detailCornerScale
                    // Fully round compact pill, matching the prompt's verb.
                    minimumTargetHeight: Style.popupDetailTargetHeight
                    paintVerticalInset: (Style.popupDetailTargetHeight - Style.popupDetailPaintHeight) / 2
                    paintRadius: Style.popupDetailRadius
                    leftPadding: Style.popupDetailInset
                    rightPadding: Style.popupDetailInset
                    text: !root.confirming ? "Confirm" : root.controls.confirmation.action === "forget" ? "Forget" : root.controls.confirmation.value ? "Trust" : "Remove trust"
                    enabled: !!root.controls.controller && root.controls.controller.ready && root.controls.observedPower !== null
                    pending: root.rowPending
                    label.color: root.rowPending && root.controls.operationMarked ? root.disabledInk : textColor
                    Accessible.description: root.rowPending ? root.controls.waitingReason : ""
                    onClicked: {
                        if (!root.controls.actionable)
                            return;
                        const value = root.controls.confirmation;
                        root.controls.confirmation = null;
                        root.controls.request(value.action, value.target, value.value);
                    }
                }
                PopupDetailCommand {
                    id: cancelConfirmation
                    adwaita: root.adwaita
                    cornerScale: root.controls.detailCornerScale
                    animationsEnabled: root.animationsEnabled
                    objectName: root.flatBluetooth ? "wirelessCancelConfirmation" : "wirelessUnusedCancelConfirmation"
                    text: "Cancel"
                    tier: "quiet"
                    onClicked: root.controls.cancelConfirmation(cancelConfirmation.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason)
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
            adwaita: root.adwaita
            id: credential
            objectName: "wirelessCredential-" + root.entry.path
            // The prompt belongs to its row: it starts in the row's text column.
            // Field on the row's text column, 8px off the card edge; the prompt's own ring room is inside.
            x: root.flatBluetooth ? bluetoothRow.textX - Style.focusRingWidth - Style.focusRingOffset : 0
            width: parent.width - x - (root.flatBluetooth ? bluetoothRow.trailingInset - Style.focusRingWidth - Style.focusRingOffset : 0)
            active: false
            visible: showing || departureHeight > 0 || implicitHeight > 0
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
                const reason = root.credentialFocusReason;
                root.controls.cancelOperation(reason);
                root.forceActiveFocus(reason);
                Qt.callLater(() => {
                    if (root && root.nearby && root.visible && root.enabled)
                        root.forceActiveFocus(reason);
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
                text: !root.prompt ? "" : root.prompt.kind === "RequestConfirmation" ? "Confirm code" : root.prompt.display ? "Enter on device" : "PIN / passkey"
                color: root.flatBluetooth ? PopupStyle.foreground : PopupStyle.foreground
                font.pixelSize: Style.secondarySize
            }
            SelectableLabel {
                width: parent.width
                visible: !!root.prompt && !!root.prompt.code
                objectName: root.nearby ? "wirelessLegacyCode" : "wirelessCode"
                text: root.prompt ? root.prompt.code || "" : ""
                color: root.flatBluetooth ? PopupStyle.foreground : PopupStyle.foreground
                font.family: root.flatBluetooth ? root.font.family : PopupStyle.monospaceFontFamily
                font.pixelSize: Style.headingSize
            }
            Controls.TextField {
                id: password
                objectName: root.nearby ? "wirelessLegacyPassword" : "wirelessPassword"
                width: parent.width
                visible: !!root.prompt && !root.prompt.display && root.prompt.kind !== "RequestConfirmation"
                onVisibleChanged: {
                    if (visible && root.flatBluetooth)
                        forceActiveFocus(Qt.TabFocusReason);
                }
                echoMode: TextInput.Password
                maximumLength: 63
                selectByMouse: false
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                placeholderText: "PIN / passkey"
                placeholderTextColor: root.flatBluetooth ? PopupStyle.secondary : PopupStyle.secondary
                Accessible.name: placeholderText
                color: root.flatBluetooth ? PopupStyle.foreground : PopupStyle.foreground
                font.pixelSize: Style.popupFieldTextSize
                implicitHeight: Style.popupButtonHeight
                topPadding: Style.popupButtonVerticalInset
                bottomPadding: topPadding
                leftPadding: Style.popupFieldInset
                rightPadding: Style.popupFieldInset
                background: Rectangle {
                    radius: Style.popupButtonRadius * PopupStyle.cornerScale
                    color: PopupStyle.buttonFill
                    PopupFocusRing {
                        active: password.activeFocus
                        targetRadius: parent.radius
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
                    text: root.prompt && root.prompt.kind === "RequestConfirmation" ? "Confirm" : "Pair"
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
            color: root.flatBluetooth ? PopupStyle.error : PopupStyle.foreground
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
