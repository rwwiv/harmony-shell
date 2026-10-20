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
    readonly property bool flatBluetooth: controls.flatBluetooth
    readonly property real cornerRadius: controls.cornerRadius
    objectName: "wirelessCard-" + entry.path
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
    readonly property string primaryText: working ? (!controls.bluetooth && !entry.connected ? "Connecting…" : "Working…") : entry.blocked ? "Blocked" : entry.connected ? "Disconnect" : controls.bluetooth && !entry.saved ? "Pair" : "Connect"
    readonly property string primaryAccessibleName: (entry.connected ? "Disconnect" : controls.bluetooth && !entry.saved ? "Pair" : "Connect") + " " + entry.name
    readonly property string primaryAccessibleDescription: controls.bluetooth && controls.powerChanging ? "Waiting: " + controls.powerStatus : working ? primaryText + " Operation pending" : entry.blocked ? "Blocked" : ""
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
    function activate(anchor) {
        if (!canConnect)
            return;
        controls.operationAnchor = flatBluetooth ? (anchor || bluetoothPrimary) : nameButton;
        if (wifiChoice)
            controls.activate(entry, nameButton);
        else if (flatBluetooth) {
            const fresh = controls.entries.find(item => item.path === entry.path);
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
        Row {
            // The header owns its highlight inset; the card must not indent it twice.
            x: root.wifiChoice || root.current ? -root.leftPadding : 0
            width: parent.width + (root.wifiChoice || root.current ? root.leftPadding + root.rightPadding : 0)
            spacing: root.wifiChoice ? Style.smallSpacing : Style.compactSpacing
            PopupActionRow {
                id: nameButton
                objectName: "wirelessEntry-" + root.entry.path
                width: parent.width - (more.visible ? more.width + parent.spacing : 0) - (bluetoothPrimary.visible ? bluetoothPrimary.width + parent.spacing : 0)
                height: Math.max(root.flatBluetooth ? 44 : root.wifiChoice ? 52 : 36, labels.implicitHeight + topPadding + bottomPadding)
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
                        anchors.verticalCenter: parent.verticalCenter
                        Row {
                            width: parent.width
                            spacing: Style.smallSpacing
                            Controls.Label {
                                id: deviceName
                                width: batteryMetadata.visible ? Math.min(Math.ceil(Math.max(nameMetrics.width, nameMetrics.advanceWidth)), parent.width - batteryMetadata.width - parent.spacing) : parent.width
                                objectName: "wirelessNameLabel-" + root.entry.path
                                text: root.entry.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                wrapMode: Text.NoWrap
                                font.pixelSize: Style.primarySize
                                color: root.flatBluetooth ? PopupStyle.foreground : Style.foreground
                            }
                            Controls.Label {
                                id: batteryMetadata
                                objectName: "bluetoothBattery-" + root.entry.path
                                visible: root.flatBluetooth && root.controls.observedPower === true && root.controls.controller && root.controls.controller.ready && root.entry.battery !== undefined && root.entry.battery !== null
                                text: visible ? "· " + root.entry.battery + "%" : ""
                                y: deviceName.baselineOffset - baselineOffset
                                font.pixelSize: Style.secondarySize
                                color: PopupStyle.secondary
                            }
                        }
                        Controls.Label {
                            id: metadata
                            objectName: "wirelessMetadata-" + root.entry.path
                            width: parent.width
                            visible: !!text
                            text: root.flatBluetooth ? root.deviceStatus() : root.wifiChoice && root.working ? "Connecting…" : root.entry.connected ? "Connected" + (!root.controls.bluetooth && root.entry.signal !== undefined ? " · " + root.entry.signal + "%" : "") : root.controls.bluetooth ? (root.working ? "Pairing" : "") : root.entry.available === false ? "Out of range" : (root.entry.security === "psk" ? "Secured" : root.entry.security === "open" ? "Open" : "Enterprise") + (root.entry.signal !== undefined ? " · " + root.entry.signal + "%" : "") + (!root.controls.bluetooth && root.entry.security === "8021x" && !root.entry.saved ? " · Use external Wi-Fi controls" : "")
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            font.pixelSize: root.controls.bluetooth || root.wifiChoice ? Style.secondarySize : 14
                            color: root.flatBluetooth ? PopupStyle.secondary : Style.secondary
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
            PopupDetailCommand {
                id: bluetoothPrimary
                objectName: "bluetoothPrimary-" + root.entry.path
                width: Math.min(parent.width * 0.43, Math.ceil(label.implicitWidth) + leftPadding + rightPadding)
                anchors.verticalCenter: parent.verticalCenter
                cornerScale: root.controls.detailCornerScale
                animationsEnabled: root.animationsEnabled
                visible: root.flatBluetooth && root.controls.observedPower !== null && !root.confirming && !root.prompt
                text: root.primaryText
                Accessible.name: root.primaryAccessibleName
                Accessible.description: root.primaryAccessibleDescription
                enabled: root.canConnect
                onClicked: root.activate()
            }
            PopupActionRow {
                id: more
                circularHover: true
                cornerRadius: root.cornerRadius
                animationsEnabled: root.animationsEnabled
                objectName: "wirelessMore-" + root.entry.path
                compact: true
                width: root.flatBluetooth ? 32 : root.wifiChoice ? 36 : 28
                font.pixelSize: root.flatBluetooth ? Style.popupDetailTextSize : Style.secondarySize
                implicitHeight: root.flatBluetooth ? 32 : 36
                horizontalPadding: Style.smallSpacing
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.current && (root.entry.saved || (root.flatBluetooth && root.entry.connected))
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
            expanded: root.selected && !root.confirming && !root.prompt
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
                objectName: "wirelessTrust-" + root.entry.path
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
                    objectName: "wirelessForget-" + root.entry.path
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
                    cancelConfirmation.forceActiveFocus(Qt.TabFocusReason);
            }
            SelectableLabel {
                objectName: "wirelessConfirmationText"
                width: parent.width
                text: !root.confirming ? "" : root.controls.confirmation.action === "forget" ? (root.controls.bluetooth ? "Forget device?" : "Forget network?") : root.controls.confirmation.value ? "Trust device?" : "Remove trust?"
                color: root.flatBluetooth ? PopupStyle.foreground : Style.foreground
                font.pixelSize: Style.primarySize
            }
            Row {
                width: parent.width
                spacing: Style.compactSpacing
                PopupActionRow {
                    id: cancelConfirmation
                    cornerRadius: root.cornerRadius
                    animationsEnabled: root.animationsEnabled
                    objectName: "wirelessCancelConfirmation"
                    width: (parent.width - parent.spacing) / 2
                    grouped: true
                    tonal: true
                    fillOpacity: Math.max(0.8, PopupStyle.buttonFillOpacity)
                    text: "Cancel"
                    onClicked: root.controls.cancelConfirmation(cancelConfirmation.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason)
                }
                PopupActionRow {
                    animationsEnabled: root.animationsEnabled
                    objectName: "wirelessConfirm"
                    cornerRadius: root.cornerRadius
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
        Column {
            x: 0
            width: parent.width - 2 * x
            visible: !!root.prompt
            opacity: promptEntrance.amount
            spacing: Style.spacing
            SelectableLabel {
                objectName: "wirelessPrompt"
                width: parent.width
                text: !root.prompt ? "" : root.prompt.kind === "RequestConfirmation" ? "Confirm code" : root.prompt.display ? "Enter on device" : root.prompt.kind === "RequestPassphrase" ? "Password" : "PIN / passkey"
                color: root.flatBluetooth ? PopupStyle.foreground : Style.foreground
                font.pixelSize: Style.secondarySize
            }
            SelectableLabel {
                width: parent.width
                visible: !!root.prompt && !!root.prompt.code
                objectName: "wirelessCode"
                text: root.prompt ? root.prompt.code || "" : ""
                color: root.flatBluetooth ? PopupStyle.foreground : Style.foreground
                font.family: root.flatBluetooth ? root.font.family : Style.monospaceFontFamily
                font.pixelSize: Style.headingSize
            }
            Controls.TextField {
                id: password
                objectName: "wirelessPassword"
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
                    objectName: "wirelessCancelPrompt"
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
                    objectName: "wirelessRespond"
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
            objectName: "wirelessCancel"
            cornerRadius: root.cornerRadius
            font.pixelSize: Style.primarySize
            width: parent.width
            compact: true
            tonal: true
            fillOpacity: Math.max(0.8, PopupStyle.buttonFillOpacity)
            implicitHeight: Math.max(36, contentItem.implicitHeight + topPadding + bottomPadding)
            visible: root.working && !root.prompt
            text: root.controls.cancelRequested ? "Cancelling…" : "Cancel"
            enabled: !root.controls.cancelRequested
            onClicked: root.controls.cancelOperation()
        }
        SelectableLabel {
            objectName: "wirelessEntryError"
            width: parent.width
            visible: !!text && root.controls.operationTarget === root.entry.path
            text: root.controls.actionError
            wrapMode: Text.Wrap
            font.pixelSize: Style.secondarySize
            color: root.flatBluetooth ? PopupStyle.error : Style.foreground
        }
    }
    function deviceStatus() {
        const stale = !controls.controller || !controls.controller.ready;
        if (stale || controls.observedPower === null)
            return "Unknown";
        if (working)
            return controls.operationAction === "pair" ? "Pairing…" : "Working…";
        if (entry.blocked)
            return "Blocked";
        if (entry.available === false)
            return "Out of range";
        return "";
    }
}
