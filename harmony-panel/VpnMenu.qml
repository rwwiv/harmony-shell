pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import QtQuick.Shapes
import "components"
import "components/PanelStyle.js" as Style
import "Vpn.js" as Vpn

Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property var adwaita: null
    readonly property int frameContentPadding: adwaita ? 18 : Style.outerInset
    readonly property color secondary: adwaita?.secondary ?? PopupStyle.secondary
    property var controller: null
    readonly property var snapshot: controller && controller.available ? controller.snapshot : null
    readonly property bool firstRead: !!controller && !controller.snapshot && !controller.statusCode && !controller.statusError && !controller.failed
    PopupPending {
        id: observation
        pending: root.visible && root.firstRead
        delay.interval: 1000
    }
    property var vpnState: Vpn.view(snapshot)
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property Item popupHost: Controls.Overlay.overlay
    readonly property PopupSelector openSelector: [accountChoice, exitChoice, countryChoice, cityChoice].find(selector => selector.dropdown.visible) || null
    readonly property Item dropdownSurface: openSelector ? openSelector.dropdownSurface : null
    property bool advanced: false
    property bool detailsExpanded: false
    onDetailsExpandedChanged: {
        // Preserve input modality before hiding the selectable text clears its focus reason.
        if (!detailsExpanded && detailsSection.activeFocus) {
            const reason = detailsSection.focusedItem ? detailsSection.focusedItem.focusReason : Qt.OtherFocusReason;
            const keyboard = [Qt.TabFocusReason, Qt.BacktabFocusReason, Qt.ShortcutFocusReason].includes(reason);
            deviceRow.focusControl.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
        }
    }
    property string errorText: ""
    readonly property string actionError: controller ? controller.actionError || "" : errorText
    readonly property bool healthWarning: !!snapshot && snapshot.health
    readonly property bool writable: !!controller && controller.available && !!snapshot && snapshot.canToggle
    readonly property bool accountWritable: !!controller && controller.available && !!snapshot
    readonly property string statusWord: controller && controller.statusWord !== undefined ? controller.statusWord : Vpn.statusWord(snapshot, controller ? controller.statusCode || "" : "")
    readonly property bool disconnecting: !!controller && !!controller.disconnecting
    readonly property var exitSelection: controller ? controller.exitSelection : null
    readonly property bool otherUser: statusWord === "In use by another user"
    readonly property bool identityKnown: !!snapshot && !otherUser && !["Not running", "Unknown"].includes(statusWord)
    readonly property var selectedAccount: snapshot ? snapshot.accounts.find(row => row.selected) || null : null
    readonly property bool routing: !!snapshot && !!snapshot.exitNode
    readonly property string exitDisplay: !snapshot ? "" : activeExit ? activeExit.label : snapshot.exitNode || qsTr("None")
    readonly property string exitWarning: !vpnState.exitNode ? ""
        : vpnState.exitOffline || activeExit?.online === false ? qsTr("Exit node offline")
        : !activeExit ? qsTr("Exit node unavailable") : ""
    readonly property string statusText: {
        if (firstRead)
            return "";
        if (statusWord === "Unknown" && controller?.statusError)
            return controller.statusError;
        if (!identityKnown)
            return qsTr("Tailscale · %1").arg(statusWord);
        if (exitWarning && !adwaita)
            return qsTr("%1 · %2").arg(statusWord).arg(exitWarning);
        return statusWord;
    }
    signal copyRequested(string value)
    signal closePopupRequested
    property var urlLauncher: url => Qt.openUrlExternally(url)
    property string browserError: ""
    // Tailscale's local web client, which the systray's "More settings" opens.
    readonly property string webClientUrl: "http://100.100.100.100/"
    readonly property string deviceAddress: snapshot ? snapshot.ips.find(ip => !ip.includes(":")) || snapshot.ips[0] || "" : ""
    property bool addressCopied: false
    // Choosing "Mullvad VPN" reveals Country before any routing change.
    property bool mullvadDraft: false
    readonly property string routeOwner: snapshot ? JSON.stringify([snapshot.profile, snapshot.tailnet]) : ""
    onRouteOwnerChanged: {
        mullvadDraft = false;
        addressCopied = false;
        closeDropdown();
    }
    readonly property bool exitWritable: !!exitSelection && exitSelection.writable
    readonly property var tailnetExits: snapshot ? snapshot.exits.filter(row => !row.location) : []
    readonly property var mullvadCountries: snapshot ? Vpn.countries(snapshot.exits) : []
    readonly property var activeExit: routing && exitSelection ? exitSelection.selected : null
    readonly property var activeCountry: activeExit && activeExit.location ? mullvadCountries.find(c => c.code === activeExit.location.countryCode) || null : null
    readonly property bool mullvadShown: mullvadCountries.length > 0 && (!!activeCountry || mullvadDraft)
    onSnapshotChanged: if (!vpnState.connected || !mullvadCountries.length)
        mullvadDraft = false
    function pendingIntent(action) {
        return controller.queued?.[action] || (controller.inFlight?.action === action ? controller.inFlight : null);
    }
    function chooseExit(row) {
        if (!exitWritable || !row?.enabled)
            return;
        if (row.value)
            exitSelection.use(row.value, row.id, pendingIntent("exit-node"));
        else
            exitSelection.stop();
    }
    function exitRow(row, label, extra) {
        return Object.assign({
            identity: JSON.stringify(["exit", row.id, row.address]),
            id: row.id,
            label: label,
            value: row.address,
            selected: !!activeExit && activeExit.id === row.id,
            enabled: exitWritable && row.online
        }, extra || {});
    }
    // None, Recommended (only where the tailnet enables it), tailnet nodes, then one
    // "Mullvad VPN" entry; countries and cities live in their own fields.
    function exitModel() {
        if (!snapshot)
            return [];
        const rows = [{identity: "none", id: "", label: qsTr("None"), value: "", selected: !routing && !mullvadDraft, enabled: exitWritable}];
        const suggested = snapshot.suggested ? snapshot.exits.find(row => row.id === snapshot.suggested) : null;
        if (suggested)
            rows.push(exitRow(suggested, qsTr("Recommended: ") + (suggested.location ? (Vpn.flag(suggested.location.countryCode) + " " + suggested.location.country + ": " + suggested.location.city).trim() : suggested.label), {identity: JSON.stringify(["suggested", suggested.id, suggested.address]), selected: false}));
        for (const row of tailnetExits)
            rows.push(exitRow(row, row.label + (row.online ? "" : qsTr(" · Offline")), {selected: !mullvadDraft && !!activeExit && activeExit.id === row.id}));
        if (mullvadCountries.length)
            rows.push({identity: "mullvad", label: qsTr("Mullvad VPN"), mullvad: true, selected: mullvadShown, enabled: exitWritable});
        return rows;
    }
    function copyAddress() {
        if (!deviceAddress)
            return;
        copyRequested(deviceAddress);
        addressCopied = true;
        copiedReset.restart();
    }
    function openWebClient() {
        if (!urlLauncher(webClientUrl)) {
            browserError = qsTr("Could not open Tailscale settings in the browser.");
            return;
        }
        browserError = "";
        closePopupRequested();
    }
    Timer {
        id: copiedReset
        interval: 1500
        onTriggered: root.addressCopied = false
    }
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0
    // The frame supplies real ancestor bounds for native targets in its gutter.
    property real frameFeedbackGutter: 0
    readonly property real frameBottomPadding: adwaita || otherUser || actionError || browserError ? frameContentPadding : Style.popupFooterInset
    onHealthWarningChanged: {
        if (healthWarning)
            console.warn("harmony-panel: Tailscale reports a health warning; check Tailscale diagnostics");
    }
    function closeDropdown() {
        if (openSelector)
            openSelector.closeDropdown();
    }
    function reset() {
        closeDropdown();
        mullvadDraft = false;
        browserError = "";
        advanced = false;
        detailsExpanded = false;
        forceActiveFocus();
    }
    function handleEscape() {
        if (!openSelector)
            return false;
        openSelector.closeDropdown(Qt.TabFocusReason);
        return true;
    }
    component Preference: RowLayout {
        id: preference
        required property string title
        required property string action
        required property string field
        width: parent.width
        spacing: Style.compactSpacing
        SelectableLabel {
            Layout.fillWidth: true
            Layout.leftMargin: 0
            text: preference.title
            color: root.adwaita?.foreground ?? PopupStyle.foreground
            wrapMode: Text.Wrap
            font.pixelSize: Style.primarySize
        }
        PopupSwitch {
            adwaita: root.adwaita
            objectName: preference.field
            size: "compact"
            Layout.rightMargin: -inkInsetEnd
            animationsEnabled: root.animationsEnabled
            pending: !!root.controller && root.controller.pending(preference.action)
            value: root.snapshot ? root.controller.shownValue(preference.action) : null
            enabled: root.writable && known && (preference.field !== "allowLan" || (root.vpnState.connected && !!root.snapshot.exitNode && !root.disconnecting))
            Accessible.name: preference.title
            onClicked: root.controller.request(preference.action, !value)
        }
    }
    contentItem: Column {
        id: contents
        spacing: root.adwaita ? 12 : Style.popupSectionSpacing
        // Reserve the ordinary connected layout without exposing unobserved controls.
        Item {
            visible: root.firstRead
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            implicitHeight: accountChoice.implicitHeight + exitChoice.implicitHeight + 2 * Style.popupFieldLabelGap
                            + Style.popupDetailTargetHeight + 3 * contents.spacing
                            + 1 + deviceRow.implicitHeight + preferencesRow.implicitHeight + moreSettings.implicitHeight
            PopupWaitingMark {
                objectName: "vpnReadMark"
                visible: observation.marked
                y: (Style.popupDetailTargetHeight - height) / 2
                color: root.secondary
                Accessible.role: Accessible.StaticText
                Accessible.name: visible ? qsTr("Waiting for Tailscale") : ""
            }
        }
        RowLayout {
            objectName: "vpnConnectionGroup"
            visible: !root.firstRead && !root.otherUser
            x: root.frameFeedbackGutter + (root.adwaita ? 6 : 0)
            width: parent.width - 2 * x
            spacing: Style.spaceRelated
            Rectangle {
                objectName: "vpnStatusDot"
                implicitWidth: 5
                implicitHeight: 5
                radius: width / 2
                color: root.statusWord === "Connected" ? root.adwaita?.accent ?? PopupStyle.activeBackground : root.secondary
            }
            Controls.Label {
                objectName: "vpnStatus"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.statusText
                textFormat: Text.PlainText
                font.pixelSize: root.adwaita ? Style.contentSize : Style.secondarySize
                font.weight: root.adwaita ? Font.DemiBold : Font.Normal
                color: root.adwaita?.foreground ?? PopupStyle.secondary
                wrapMode: Text.Wrap
            }
            PopupCommand {
                adwaita: root.adwaita
                objectName: "tailscaleConnect"
                visible: root.writable && ["Connected", "Disconnected", "Connecting…", "Disconnecting…"].includes(root.statusWord)
                animationsEnabled: root.animationsEnabled
                pending: !!root.controller && root.controller.pending("enabled")
                refusesWhilePending: false
                text: root.controller?.shownValue("enabled") ? qsTr("Disconnect") : qsTr("Connect")
                Accessible.name: qsTr("%1 Tailscale").arg(text)
                minimumTargetHeight: Style.popupDetailTargetHeight
                paintVerticalInset: root.adwaita ? 0 : (Style.popupDetailTargetHeight - Style.popupDetailPaintHeight) / 2
                paintRadius: Style.popupDetailRadius
                font.pixelSize: Style.quietSize
                onClicked: root.controller.toggle()
            }
        }
        SelectableLabel {
            objectName: "vpnSetup"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            visible: !!text
            text: ({
                    "Signed out": "Sign in with the Tailscale app to connect.",
                    "Not running": "Start the tailscaled service to connect.",
                    "Needs approval": "Approve this device in the Tailscale admin console.",
                    "In use by another user": "Another user on this computer is signed in to Tailscale."
                })[root.statusWord] || ""
            font.pixelSize: Style.secondarySize
            color: root.secondary
            wrapMode: Text.Wrap
        }
        AdwaitaGroup {
            adwaita: root.adwaita
            visible: root.identityKnown || root.vpnState.connected
            x: root.frameFeedbackGutter
            width: contents.width - 2 * x
            padding: 0
            spacing: root.adwaita ? 0 : contents.spacing
            outline: adwaita?.light ? adwaita.ink(0.12) : "transparent"
        PopupSelector {
            id: accountChoice
            adwaita: root.adwaita
            fullWidthRow: true
            groupedRow: true
            objectName: "accountChooser"
            width: parent.width
            visible: root.identityKnown
            label: root.adwaita ? qsTr("Account") : qsTr("Tailscale account")
            commit: "request"
            identityRole: "identity"
            optionEnabledRole: "enabled"
            refusesWhilePending: false
            popupHost: root.popupHost
            animationsEnabled: root.animationsEnabled
            cornerScale: root.cornerScale
            pending: !!root.controller && root.controller.pending("switch")
            inFlight: !!root.controller && !!root.controller.inFlight && root.controller.inFlight.action === "switch"
            displayText: !root.snapshot ? qsTr("Unknown") : root.selectedAccount ? root.selectedAccount.tailnet || root.selectedAccount.label : qsTr("None")
            accessibleName: qsTr("Saved account: ") + displayText
            enabled: model.length > 0
            currentIndex: model.findIndex(row => row.selected)
            field.Accessible.description: qsTr("Switching accounts changes this device's network connection")
            labelItem.objectName: "accountLabel"
            model: !root.snapshot ? [] : root.snapshot.accounts.map(row => ({
                        identity: JSON.stringify(["account", row.id]),
                        label: row.tailnet || row.label,
                        value: row.id,
                        selected: row.selected,
                        enabled: root.accountWritable && (!row.selected || root.controller.pending("switch"))
                    }))
            onChosen: index => {
                const account = model[index].value;
                if (root.pendingIntent("switch")?.value !== account)
                    root.controller.request("switch", account);
            }
            onVisibleChanged: if (!visible)
                dropdown.close()
        }
        Column {
            objectName: "vpnRoutingGroup"
            visible: root.vpnState.connected
            width: parent.width
            spacing: root.adwaita ? 0 : Style.spaceRelated
            Rectangle {
                visible: !!root.adwaita && accountChoice.visible
                width: parent.width
                height: 1
                color: root.adwaita?.separator ?? PopupStyle.popupEdge
            }
            // One selector with None, as in Tailscale's own clients: no separate switch.
            PopupSelector {
                id: exitChoice
                adwaita: root.adwaita
                fullWidthRow: true
                groupedRow: true
                objectName: "exitNodeChooser"
                width: parent.width
                label: qsTr("Exit node")
                commit: "request"
                identityRole: "identity"
                optionEnabledRole: "enabled"
                refusesWhilePending: false
                popupHost: root.popupHost
                animationsEnabled: root.animationsEnabled
                cornerScale: root.cornerScale
                pending: !!root.controller && root.controller.pending("exit-node")
                inFlight: !!root.controller && !!root.controller.inFlight && root.controller.inFlight.action === "exit-node"
                readonly property bool routingShown: !!root.exitSelection && root.exitSelection.shownRouting === true
                displayText: root.activeCountry || root.mullvadDraft ? qsTr("Mullvad VPN") : root.exitDisplay
                currentIndex: model.findIndex(row => row.selected)
                model: root.exitModel()
                enabled: model.length > 1 || routingShown
                blocked: root.disconnecting
                blockedPaintDelayed: false
                blockedReason: root.disconnecting ? qsTr("Disconnecting…") : ""
                onChosen: index => {
                    const row = model[index];
                    if (row.mullvad) {
                        root.mullvadDraft = true;
                        return;
                    }
                    root.mullvadDraft = false;
                    root.chooseExit(row);
                }
                onVisibleChanged: if (!visible)
                    dropdown.close()
            }
            SelectableLabel {
                objectName: "vpnExitWarning"
                visible: !!root.adwaita && !!text
                width: parent.width
                leftPadding: Style.wirelessRowInset
                rightPadding: leftPadding
                bottomPadding: visible ? 9 : 0
                text: root.exitWarning
                textFormat: Text.PlainText
                font.pixelSize: Style.secondarySize
                color: root.adwaita?.error ?? PopupStyle.error
                wrapMode: Text.Wrap
            }
            Rectangle {
                visible: !!root.adwaita && countryChoice.visible
                width: parent.width
                height: 1
                color: root.adwaita?.separator ?? PopupStyle.popupEdge
            }
            PopupSelector {
                id: countryChoice
                adwaita: root.adwaita
                fullWidthRow: true
                groupedRow: true
                objectName: "mullvadCountryChooser"
                width: parent.width
                visible: root.mullvadShown
                label: qsTr("Country")
                commit: "request"
                identityRole: "identity"
                optionEnabledRole: "enabled"
                refusesWhilePending: false
                popupHost: root.popupHost
                animationsEnabled: root.animationsEnabled
                cornerScale: root.cornerScale
                pending: exitChoice.pending
                inFlight: exitChoice.inFlight
                blocked: root.disconnecting
                blockedPaintDelayed: false
                model: root.mullvadCountries.map(c => root.exitRow(c.best, (c.flag + " " + c.name).trim(), {identity: c.code, selected: root.activeCountry === c}))
                currentIndex: model.findIndex(row => row.selected)
                displayText: root.activeCountry ? (root.activeCountry.flag + " " + root.activeCountry.name).trim() : qsTr("Choose a country")
                onChosen: index => root.chooseExit(model[index])
                onVisibleChanged: if (!visible)
                    dropdown.close()
            }
            Rectangle {
                visible: !!root.adwaita && cityChoice.visible
                width: parent.width
                height: 1
                color: root.adwaita?.separator ?? PopupStyle.popupEdge
            }
            PopupSelector {
                id: cityChoice
                adwaita: root.adwaita
                fullWidthRow: true
                groupedRow: true
                objectName: "mullvadCityChooser"
                width: parent.width
                // Single-city countries have no city choice, as in the systray.
                visible: countryChoice.visible && !!root.activeCountry && root.activeCountry.cities.length > 1
                label: qsTr("City")
                commit: "request"
                identityRole: "identity"
                optionEnabledRole: "enabled"
                refusesWhilePending: false
                popupHost: root.popupHost
                animationsEnabled: root.animationsEnabled
                cornerScale: root.cornerScale
                pending: exitChoice.pending
                inFlight: exitChoice.inFlight
                blocked: root.disconnecting
                blockedPaintDelayed: false
                model: !root.activeCountry ? [] : [root.exitRow(root.activeCountry.best, qsTr("Best available"), {
                        identity: JSON.stringify(["best", root.activeCountry.code]),
                        selected: false
                    })].concat(root.activeCountry.cities.map(city => root.exitRow(city.best, city.name, {
                        identity: JSON.stringify(["city", root.activeCountry.code, city.code]),
                        selected: city.peers.includes(root.activeExit)
                    })))
                currentIndex: model.findIndex(row => row.selected)
                displayText: currentIndex >= 0 ? model[currentIndex].label : qsTr("Best available")
                onChosen: index => root.chooseExit(model[index])
                onVisibleChanged: if (!visible)
                    dropdown.close()
            }
        }
        }
        Column {
            objectName: "vpnOptionsGroup"
            visible: !root.firstRead && !root.otherUser
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            spacing: 0
            Rectangle {
                width: parent.width
                height: 1
                color: PopupStyle.popupEdge
                visible: !root.adwaita && root.identityKnown
            }
            PopupDisclosureRow {
                id: deviceRow
                adwaita: root.adwaita
                objectName: "vpnDetailsRow"
                width: parent.width
                visible: root.identityKnown
                text: qsTr("Connection details")
                expanded: root.detailsExpanded
                animationsEnabled: root.animationsEnabled
                focusControl.objectName: "tailscaleDetails"
                focusControl.name: root.detailsExpanded ? qsTr("Hide connection details") : qsTr("Show connection details")
                onClicked: root.detailsExpanded = !root.detailsExpanded
            }
            ExpandingSection {
                id: detailsSection
                objectName: "vpnDetailsSection"
                // A slight inset from the row title, ending at the caret's centre line.
                x: Style.spaceAttached
                width: parent.width - x - Style.popupTrailingActionWidth / 2
                expanded: root.detailsExpanded && root.identityKnown
                animationsEnabled: root.animationsEnabled
                focusTarget: deviceRow.focusControl
                Column {
                    objectName: "vpnAddressDetails"
                    width: parent.width
                    topPadding: Style.spaceRelated
                    bottomPadding: Style.spaceRelated
                    spacing: Style.spaceAttached
                    RowLayout {
                        objectName: "vpnDeviceRow"
                        width: parent.width
                        spacing: Style.compactSpacing
                        PropertyRow {
                            adwaita: root.adwaita
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            horizontalPadding: 0
                            label: qsTr("This device")
                            value: root.snapshot && root.snapshot.hostName ? root.snapshot.hostName : qsTr("Unknown")
                            valueItem.objectName: "vpnHostName"
                            valueItem.wrapMode: Text.WrapAnywhere
                        }
                        // An icon control: its circular hover paints inside its own bounds,
                        // which the clipping details section requires.
                        PopupIconButton {
                            id: copyAddress
                            adwaita: root.adwaita
                            objectName: "vpnCopyAddress"
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 24
                            implicitHeight: 24
                            minimumTargetHeight: 24
                            animationsEnabled: root.animationsEnabled
                            tooltipHost: root.popupHost
                            enabled: !!root.deviceAddress
                            name: root.addressCopied ? qsTr("Copied") : qsTr("Copy IP address")
                            description: root.deviceAddress
                            onClicked: root.copyAddress()
                            iconComponent: Component {
                                Item {
                                    implicitWidth: 16
                                    implicitHeight: 16
                                    CustomIcon {
                                        anchors.fill: parent
                                        visible: root.addressCopied
                                        kind: "check"
                                        color: copyAddress.textColor
                                    }
                                    Shape {
                                        anchors.fill: parent
                                        visible: !root.addressCopied
                                        preferredRendererType: Shape.CurveRenderer
                                        ShapePath {
                                            strokeColor: copyAddress.textColor
                                            strokeWidth: 1.5
                                            fillColor: "transparent"
                                            joinStyle: ShapePath.RoundJoin
                                            capStyle: ShapePath.RoundCap
                                            PathSvg {
                                                // Front sheet, and the back sheet's visible corner.
                                                path: "M 7,5.75 H 12.5 A 1.25,1.25 0 0 1 13.75,7 V 12.5 A 1.25,1.25 0 0 1 12.5,13.75 H 7 A 1.25,1.25 0 0 1 5.75,12.5 V 7 A 1.25,1.25 0 0 1 7,5.75 Z M 10.25,3.25 V 3.5 A 1.25,1.25 0 0 0 9,2.25 H 3.5 A 1.25,1.25 0 0 0 2.25,3.5 V 9 A 1.25,1.25 0 0 0 3.5,10.25 H 3.75"
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    PropertyRow {
                        adwaita: root.adwaita
                        objectName: "vpnTailnetRow"
                        width: parent.width
                        horizontalPadding: 0
                        label: qsTr("Tailnet")
                        value: root.snapshot && root.snapshot.tailnet ? root.snapshot.tailnet : qsTr("Unavailable")
                        valueItem.objectName: "vpnTailnet"
                        valueItem.wrapMode: Text.WrapAnywhere
                    }
                    Repeater {
                        model: ["IPv4", "IPv6"]
                        PropertyRow {
                            adwaita: root.adwaita
                            required property string modelData
                            objectName: modelData === "IPv4" ? "vpnIPv4Row" : "vpnIPv6Row"
                            width: parent.width
                            horizontalPadding: 0
                            label: modelData
                            value: !root.snapshot ? qsTr("Unknown") : root.snapshot.ips.filter(ip => (ip.includes(":")) === (modelData === "IPv6")).join("\n") || qsTr("No address")
                            labelItem.objectName: modelData === "IPv4" ? "vpnIPv4Label" : "vpnIPv6Label"
                            valueItem.objectName: modelData === "IPv4" ? "vpnIPv4" : "vpnIPv6"
                            valueItem.wrapMode: Text.WrapAnywhere
                        }
                    }
                }
            }
            PopupDisclosureRow {
                id: preferencesRow
                adwaita: root.adwaita
                objectName: "vpnPreferencesRow"
                width: parent.width
                text: qsTr("Preferences")
                expanded: root.advanced
                animationsEnabled: root.animationsEnabled
                focusControl.objectName: "tailscaleAdvanced"
                focusControl.name: root.advanced ? qsTr("Hide preferences") : qsTr("Show preferences")
                onClicked: root.advanced = !root.advanced
            }
            ExpandingSection {
                objectName: "vpnPreferencesSection"
                // Shares the details section's inset: off the row title, ending at the caret's centre line.
                x: Style.spaceAttached
                width: parent.width - x - Style.popupTrailingActionWidth / 2
                expanded: root.advanced
                animationsEnabled: root.animationsEnabled
                focusTarget: preferencesRow.focusControl
                spacing: Style.compactSpacing
                Preference {
                    visible: root.vpnState.connected && !!root.snapshot && !!root.snapshot.exitNode
                    title: "Local network access"
                    field: "allowLan"
                    action: "exit-node-allow-lan-access"
                }
                Preference {
                    title: "Tailscale DNS"
                    field: "acceptDns"
                    action: "accept-dns"
                }
                Preference {
                    title: "Accept subnet routes"
                    field: "acceptRoutes"
                    action: "accept-routes"
                }
            }
            // A peer of the section rows, sharing their band highlight; it leaves for the browser.
            PopupDisclosureRow {
                id: moreSettings
                adwaita: root.adwaita
                objectName: "vpnMoreSettings"
                width: parent.width
                text: qsTr("More settings")
                animationsEnabled: root.animationsEnabled
                // The web client is served only while the backend runs.
                enabled: root.vpnState.connected
                focusControl.objectName: "tailscaleMoreSettings"
                focusControl.name: qsTr("More settings")
                focusControl.description: qsTr("Opens Tailscale's web settings in the browser")
                onClicked: root.openWebClient()
            }
        }
        SelectableLabel {
            objectName: "vpnError"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            visible: !!text
            text: [root.actionError, root.browserError].filter(Boolean).join("\n")
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: root.adwaita?.error ?? PopupStyle.foreground
            wrapMode: Text.Wrap
        }
    }
}
