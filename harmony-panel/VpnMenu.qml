pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style
import "Vpn.js" as Vpn

Controls.Control {
    id: root
    property var controller: null
    readonly property var snapshot: controller && controller.available ? controller.snapshot : null
    property var vpnState: Vpn.view(snapshot)
    property string iconProfile: "ripple"
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property Item popupHost: Controls.Overlay.overlay
    readonly property Item dropdownSurface: exitChoice.dropdownSurface || accountChoice.dropdownSurface
    property alias choosingExit: exitChoice.dropdown.visible
    property alias choosingAccount: accountChoice.dropdown.visible
    property bool advanced: false
    property bool detailsExpanded: false
    onDetailsExpandedChanged: {
        // Preserve input modality before hiding the selectable text clears its focus reason.
        if (!detailsExpanded && detailsSection.activeFocus) {
            const reason = detailsSection.focusedItem ? detailsSection.focusedItem.focusReason : Qt.OtherFocusReason;
            const keyboard = [Qt.TabFocusReason, Qt.BacktabFocusReason, Qt.ShortcutFocusReason].includes(reason);
            detailsButton.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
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
    readonly property bool clientOff: !!snapshot && snapshot.canToggle && snapshot.tailscale === "disconnected"
    onClientOffChanged: if (clientOff && choosingExit) {
        exitChoice.closeDropdown();
        root.forceActiveFocus(Qt.OtherFocusReason);
    }
    signal copyRequested(string value)
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0
    // The frame supplies real ancestor bounds for native targets in its gutter.
    property real frameFeedbackGutter: 0
    onHealthWarningChanged: {
        if (healthWarning)
            console.warn("harmony-panel: Tailscale reports a health warning; check Tailscale diagnostics");
    }
    function closeDropdown() {
        if (choosingExit)
            exitChoice.closeDropdown();
        if (choosingAccount)
            accountChoice.closeDropdown();
    }
    function reset() {
        closeDropdown();
        advanced = false;
        detailsExpanded = false;
        forceActiveFocus();
    }
    function handleEscape() {
        if (!choosingExit && !choosingAccount)
            return false;
        const trigger = choosingExit ? exitChoice : accountChoice;
        closeDropdown();
        trigger.field.forceActiveFocus(Qt.TabFocusReason);
        return true;
    }
    function selectedExit(row) {
        return !!snapshot && !!exitSelection && !!exitSelection.selected && row.id === exitSelection.selected.id && row.address === exitSelection.selected.address;
    }

    component Choice: PopupSelector {
        id: choice
        commit: "request"
        identityRole: "identity"
        optionEnabledRole: "enabled"
        refusesWhilePending: false
        popupHost: root.popupHost
        Layout.fillWidth: true
        animationsEnabled: root.animationsEnabled
        cornerScale: root.cornerScale
        iconProfile: root.iconProfile
        onVisibleChanged: if (!visible)
            dropdown.close()
        Connections {
            target: choice.dropdown
            function onOpened() {
                const peer = choice === exitChoice ? accountChoice : exitChoice;
                if (peer.dropdown.visible)
                    peer.dropdown.close();
            }
        }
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
            color: PopupStyle.foreground
            wrapMode: Text.Wrap
            font.pixelSize: Style.primarySize
        }
        PopupSwitch {
            objectName: preference.field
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
        spacing: Style.popupGroupSpacing
        Column {
            objectName: "vpnConnectionGroup"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            spacing: Style.popupSectionSpacing
            CompactPopupTitle {
                id: header
                objectName: "popupHeader"
                width: parent.width
                title: "Tailscale"
                status: root.statusWord
                titleLabel.objectName: "vpnTitle"
                subtitleLabel.objectName: "vpnStatus"
                subtitleLabel.leftPadding: statusDot.width + Style.spaceAttached
                Rectangle {
                    id: statusDot
                    parent: header.subtitleLabel
                    objectName: "vpnStatusDot"
                    // Retain the established status mark, independent of artwork.
                    width: 5
                    height: width
                    radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.statusWord === "Connected" && PopupStyle.accentEnabled ? PopupStyle.palette.accent.color : PopupStyle.secondary
                }
                iconComponent: Component {
                    VpnIcon {
                        objectName: "vpnHeaderIcon"
                        vpnState: root.vpnState
                        iconProfile: root.iconProfile
                        color: PopupStyle.foreground
                        animationsEnabled: root.animationsEnabled
                    }
                }
                stateControlComponent: Component {
                    PopupSwitch {
                        objectName: "tailscaleConnect"
                        animationsEnabled: root.animationsEnabled
                        pending: !!root.controller && root.controller.pending("enabled")
                        value: root.statusWord === "Unknown" ? null : root.snapshot ? root.controller.shownValue("enabled") : false
                        Accessible.name: "Tailscale connection"
                        enabled: root.writable && ["Connected", "Disconnected", "Connecting…", "Disconnecting…"].includes(root.statusWord)
                        onClicked: root.controller.toggle()
                    }
                }
            }
            SelectableLabel {
                objectName: "vpnSetup"
                width: parent.width
                visible: !!text
                text: ({
                        "Signed out": "Sign in with the Tailscale app to connect.",
                        "Not running": "Start the tailscaled service to connect.",
                        "Needs approval": "Approve this device in the Tailscale admin console.",
                        "In use by another user": "Another user on this computer is signed in to Tailscale."
                    })[root.statusWord] || ""
                font.pixelSize: Style.secondarySize
                color: PopupStyle.secondary
                wrapMode: Text.Wrap
            }
        }
        Choice {
            id: accountChoice
            objectName: "accountChooser"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            visible: !!root.snapshot && !["Not running", "Unknown"].includes(root.statusWord)
            label: "Account"
            pending: !!root.controller && root.controller.pending("switch")
            inFlight: !!root.controller && !!root.controller.inFlight && root.controller.inFlight.action === "switch"
            displayText: !root.snapshot ? "Unknown" : (root.snapshot.accounts.find(row => row.selected) || {}).label || "None"
            accessibleName: "Saved account: " + displayText
            enabled: model.length > 0
            currentIndex: model.findIndex(row => row.selected)
            field.Accessible.description: "Switching accounts changes this device's network connection"
            labelItem.objectName: "accountLabel"
            model: !root.snapshot ? [] : root.snapshot.accounts.map(row => ({
                        identity: JSON.stringify(["account", row.id]),
                        label: row.label + " · " + row.tailnet,
                        value: row.id,
                        selected: row.selected,
                        enabled: root.accountWritable && (!row.selected || root.controller.pending("switch"))
                    }))
            onChosen: index => root.controller.request("switch", model[index].value)
        }
        Rectangle {
            objectName: "vpnRoutingDivider"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            height: 1
            color: PopupStyle.popupEdge
            visible: root.vpnState.connected
        }
        Column {
            objectName: "vpnRoutingGroup"
            visible: root.vpnState.connected
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            spacing: Style.smallSpacing
            Text {
                objectName: "exitNodeLabel"
                width: parent.width
                text: "Exit node"
                font.pixelSize: Style.quietSize
                color: PopupStyle.secondary
            }
            RowLayout {
                width: parent.width
                spacing: Style.compactSpacing
                Choice {
                    id: exitChoice
                    objectName: "exitNodeChooser"
                    pending: !!root.controller && root.controller.pending("exit-node")
                    inFlight: !!root.controller && !!root.controller.inFlight && root.controller.inFlight.action === "exit-node"
                    displayText: !root.snapshot ? "Unknown" : root.exitSelection && root.exitSelection.selected ? (root.exitSelection.target || root.exitSelection.selected).label : "Select a node"
                    accessibleName: "Exit node: " + displayText
                    currentIndex: model.findIndex(row => row.selected)
                    model: !root.snapshot ? [] : root.snapshot.exits.map(row => ({
                                identity: JSON.stringify(["exit", row.id, row.address]),
                                id: row.id,
                                label: row.label + (row.online ? "" : " · Offline"),
                                value: row.address,
                                selected: root.selectedExit(row),
                                enabled: !!root.exitSelection && root.exitSelection.writable && row.online
                            }))
                    enabled: model.length > 0
                    blocked: root.disconnecting
                    blockedPaintDelayed: false
                    blockedReason: root.disconnecting ? "Disconnecting…" : ""
                    onChosen: index => root.exitSelection.choose(model[index].value, model[index].id)
                }
                PopupSwitch {
                    objectName: "exitNodeEnabled"
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: -inkInsetEnd
                    animationsEnabled: root.animationsEnabled
                    pending: !!root.controller && root.controller.pending("exit-node")
                    value: root.exitSelection ? root.exitSelection.shownRouting : null
                    enabled: !!root.exitSelection && root.exitSelection.writable && (value || root.exitSelection.canEnable)
                    Accessible.name: "Use exit node"
                    Accessible.description: root.disconnecting ? "Disconnecting…" : !known ? qsTr("Unknown") : value ? qsTr("On") : qsTr("Off")
                    onClicked: {
                        root.exitSelection.toggle();
                    }
                }
            }
        }
        Column {
            id: detailsGroup
            objectName: "vpnDetailsGroup"
            width: parent.width
            spacing: Style.popupDisclosureSpacing
            PopupDisclosure {
                id: detailsButton
                objectName: "tailscaleDetails"
                x: root.frameFeedbackGutter
                width: Math.min(implicitWidth, parent.width - 2 * root.frameFeedbackGutter)
                text: "Connection details"
                flat: true
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                iconProfile: root.iconProfile
                expanded: root.detailsExpanded
                onClicked: root.detailsExpanded = !root.detailsExpanded
            }
            ExpandingSection {
                id: detailsSection
                objectName: "vpnDetailsSection"
                x: root.frameFeedbackGutter
                width: parent.width - 2 * x
                expanded: root.detailsExpanded
                animationsEnabled: root.animationsEnabled
                focusTarget: detailsButton
                Column {
                    objectName: "vpnIdentityDetails"
                    width: parent.width
                    spacing: Style.popupSectionSpacing
                    SelectableLabel {
                        objectName: "vpnTailnet"
                        width: parent.width
                        text: root.snapshot && root.snapshot.tailnet ? root.snapshot.tailnet : "Unavailable"
                        font.pixelSize: Style.primarySize
                        color: PopupStyle.foreground
                        wrapMode: Text.WrapAnywhere
                    }
                    Column {
                        objectName: "vpnAddressDetails"
                        width: parent.width
                        spacing: Style.compactSpacing
                        TextMetrics {
                            id: addressLabelMetrics
                            text: "IPv6"
                            font.family: root.font.family
                            font.pixelSize: Style.secondarySize
                        }
                        Repeater {
                            model: ["IPv4", "IPv6"]
                            RowLayout {
                                id: addressRow
                                required property string modelData
                                objectName: modelData === "IPv4" ? "vpnIPv4Row" : "vpnIPv6Row"
                                width: parent.width
                                spacing: Style.compactSpacing
                                SelectableLabel {
                                    objectName: addressRow.modelData === "IPv4" ? "vpnIPv4Label" : "vpnIPv6Label"
                                    Layout.preferredWidth: Math.ceil(addressLabelMetrics.advanceWidth)
                                    Layout.alignment: Qt.AlignTop
                                    text: addressRow.modelData
                                    font.pixelSize: Style.secondarySize
                                    color: PopupStyle.secondary
                                }
                                SelectableLabel {
                                    objectName: addressRow.modelData === "IPv4" ? "vpnIPv4" : "vpnIPv6"
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignTop
                                    text: !root.snapshot ? "Unknown" : root.snapshot.ips.filter(ip => (ip.includes(":")) === (addressRow.modelData === "IPv6")).join("\n") || "No address"
                                    font.pixelSize: Style.secondarySize
                                    color: PopupStyle.foreground
                                    wrapMode: Text.WrapAnywhere
                                }
                            }
                        }
                    }
                }
            }
        }
        Column {
            objectName: "vpnOptionsGroup"
            width: parent.width
            spacing: Style.compactSpacing
            PopupDisclosure {
                id: advancedButton
                objectName: "tailscaleAdvanced"
                flat: true
                x: root.frameFeedbackGutter
                width: Math.min(implicitWidth, parent.width - 2 * root.frameFeedbackGutter)
                text: "Preferences"
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                iconProfile: root.iconProfile
                expanded: root.advanced
                onClicked: root.advanced = !root.advanced
            }
            ExpandingSection {
                x: root.frameFeedbackGutter
                width: parent.width - 2 * x
                expanded: root.advanced
                animationsEnabled: root.animationsEnabled
                focusTarget: advancedButton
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
        }
        SelectableLabel {
            objectName: "vpnError"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            visible: !!text
            text: root.actionError
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.foreground
            wrapMode: Text.Wrap
        }
    }
}
