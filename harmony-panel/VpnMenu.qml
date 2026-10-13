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
    readonly property Item dropdownSurface: exitChoice.surface || accountChoice.surface
    property alias choosingExit: exitChoice.opened
    property alias choosingAccount: accountChoice.opened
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
        exitChoice.opened = false;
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
    onAdvancedChanged: if (!advanced)
        accountChoice.opened = false
    function closeDropdown() {
        exitChoice.opened = false;
        accountChoice.opened = false;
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
        trigger.forceActiveFocus(Qt.TabFocusReason);
        return true;
    }
    function selectedExit(row) {
        return !!snapshot && !!exitSelection && !!exitSelection.selected && row.id === exitSelection.selected.id && row.address === exitSelection.selected.address;
    }

    component Choice: PopupCommand {
        id: choice
        required property var rows
        property alias opened: dropdown.visible
        readonly property Item surface: dropdown.surface
        readonly property bool marked: choicePending.marked
        signal chosen(var row)
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        animationsEnabled: root.animationsEnabled
        cornerScale: root.cornerScale
        disclosure: true
        expanded: opened
        onClicked: opened = !opened
        onRowsChanged: {
            list.replaceRows();
            if (!rows.length)
                opened = false;
        }
        function identity(row) {
            return choice === exitChoice ? "exit:" + row.id + ":" + row.value : "account:" + row.value;
        }
        PopupPending {
            id: choicePending
            animationsEnabled: root.animationsEnabled
            pending: choice.pending
            inFlight: choice.inFlight
        }
        trailingComponent: Item {
            implicitWidth: 16
            implicitHeight: 16
            UtilityIcon {
                visible: !choicePending.marked
                profile: root.iconProfile
                kind: choice.opened ? "up" : "down"
            }
            PopupWaitingMark {
                objectName: choice.objectName + "PendingMark"
                anchors.fill: parent
                visible: choicePending.marked
                color: choice.textColor
            }
        }
        FloatingDropdown {
            id: dropdown
            trigger: choice
            host: root.popupHost
            font: root.font
            animationsEnabled: root.animationsEnabled
            background: PopupSurface {
                radius: Style.popupOuterRadius * root.cornerScale
            }
            onOpened: {
                if (choice === exitChoice)
                    accountChoice.opened = false;
                else
                    exitChoice.opened = false;
                list.currentIndex = Math.max(0, choice.rows.findIndex(row => row.selected));
                list.rememberCurrent();
                list.keyboardMode = choice.visualFocus;
                list.positionViewAtIndex(list.currentIndex, ListView.Contain);
                list.forceActiveFocus(Qt.PopupFocusReason);
            }
            contentItem: ListView {
                id: list
                // A select draws no ramp (rule 16); C4.3b swaps this list for PopupSelector, which peeks.
                objectName: choice.objectName + "List"
                implicitHeight: Math.min(contentHeight, 180)
                clip: true
                property var highlightedIdentity: null
                property bool keyboardMode: false
                Component.onCompleted: replaceRows()
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                keyNavigationWraps: true
                highlightMoveDuration: 0
                highlight: Rectangle {
                    color: "transparent"
                    visible: list.keyboardMode && list.currentIndex >= 0
                }
                // Passive observation covers disabled delegates and the scrollbar too.
                TapHandler {
                    onPressedChanged: if (pressed)
                        list.keyboardMode = false
                }
                Keys.onReturnPressed: event => chooseCurrent(event)
                Keys.onEnterPressed: event => chooseCurrent(event)
                Keys.onSpacePressed: event => chooseCurrent(event)
                Keys.onDownPressed: navigate(1)
                Keys.onUpPressed: navigate(-1)
                Keys.onTabPressed: navigate(1)
                Keys.onBacktabPressed: navigate(-1)
                function rememberCurrent() {
                    const row = choice.rows[currentIndex];
                    highlightedIdentity = row ? choice.identity(row) : null;
                }
                function replaceRows() {
                    // A JS-array model reset changes currentIndex. Retain only identity,
                    // never the reset index; disappearance requires explicit navigation.
                    const retained = highlightedIdentity;
                    model = choice.rows;
                    currentIndex = choice.rows.findIndex(row => choice.identity(row) === retained);
                    if (currentIndex < 0)
                        highlightedIdentity = null;
                }
                function navigate(step) {
                    keyboardMode = true;
                    forceActiveFocus(Qt.TabFocusReason);
                    if (!choice.rows.length)
                        return;
                    currentIndex = currentIndex < 0 ? (step > 0 ? 0 : choice.rows.length - 1) : (currentIndex + step + choice.rows.length) % choice.rows.length;
                    rememberCurrent();
                    positionViewAtIndex(currentIndex, ListView.Contain);
                }
                function chooseCurrent(event) {
                    event.accepted = true;
                    if (!event.isAutoRepeat)
                        choose(highlightedIdentity);
                }
                function choose(identity) {
                    const row = choice.rows.find(row => choice.identity(row) === identity);
                    if (row && row.enabled) {
                        choice.chosen(row);
                        dropdown.close();
                    }
                }
                Controls.ScrollBar.vertical: PopupScrollIndicator {
                    view: list
                    objectName: choice.objectName + "ScrollBar"
                    TapHandler {
                        onPressedChanged: if (pressed)
                            list.keyboardMode = false
                    }
                }
                delegate: PopupChoiceRow {
                    required property var modelData
                    objectName: modelData.name
                    width: list.width
                    cornerScale: root.cornerScale
                    height: Math.max(Style.popupChoiceRowHeight, label.implicitHeight + topPadding + bottomPadding)
                    label.wrapMode: Text.Wrap
                    label.elide: Text.ElideNone
                    keyboardHighlighted: list.keyboardMode && list.highlightedIdentity === choice.identity(modelData)
                    animationsEnabled: root.animationsEnabled
                    focusPolicy: Qt.NoFocus
                    // ListView can focus a delegate while resetting its model.
                    // Route keys through the retained identity, never that delegate.
                    Keys.forwardTo: [list]
                    text: modelData.label
                    enabled: modelData.enabled
                    selectionIndicator: true
                    selectionMarked: modelData.selected
                    onClicked: {
                        list.choose(choice.identity(modelData));
                    }
                }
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
            Item {
                objectName: "popupHeader"
                width: parent.width
                implicitHeight: 32
                RowLayout {
                    width: parent.width
                    height: 44
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.smallSpacing
                    Item {
                        Layout.preferredWidth: headerIcon.headerOpticalBounds.width > 0 ? headerIcon.headerOpticalBounds.width * headerIcon.scale : Style.popupCompactHeaderIconSize
                        Layout.preferredHeight: Style.popupCompactHeaderIconSize
                        VpnIcon {
                            id: headerIcon
                            objectName: "vpnHeaderIcon"
                            anchors.centerIn: parent
                            scale: Style.popupCompactHeaderIconSize / Math.max(implicitWidth, implicitHeight)
                            transform: Translate {
                                x: headerIcon.headerOpticalBounds.width > 0 ? -headerIcon.x - headerIcon.width / 2 - (headerIcon.headerOpticalBounds.x - headerIcon.width / 2) * headerIcon.scale : 0
                            }
                            vpnState: root.vpnState
                            iconProfile: root.iconProfile
                            animationsEnabled: root.animationsEnabled
                        }
                    }
                    SelectableLabel {
                        objectName: "vpnTitle"
                        text: "Tailscale"
                        font.pixelSize: Style.popupCompactHeaderTextSize
                        color: PopupStyle.foreground
                    }
                    Item {
                        id: statusGroup
                        objectName: "vpnStatusGroup"
                        implicitWidth: statusLabel.implicitWidth + 9
                        implicitHeight: statusLabel.implicitHeight
                        Layout.preferredWidth: implicitWidth
                        Layout.maximumWidth: root.width / 2
                        Row {
                            anchors.fill: parent
                            spacing: 4
                            Rectangle {
                                objectName: "vpnStatusDot"
                                width: 5
                                height: 5
                                radius: width / 2
                                anchors.verticalCenter: statusLabel.verticalCenter
                                color: root.vpnState.connected && PopupStyle.accentEnabled ? PopupStyle.palette.accent.color : PopupStyle.secondary
                            }
                            Text {
                                id: statusLabel
                                objectName: "vpnStatus"
                                width: parent.width - 9
                                text: root.statusWord
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.pixelSize: Style.secondarySize
                                color: PopupStyle.secondary
                            }
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                    }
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
                visible: !!root.snapshot && !root.snapshot.canToggle
                text: root.snapshot && ["connected", "disconnected"].includes(root.snapshot.tailscale) ? "Complete Tailscale setup outside Harmony" : root.vpnState.title
                font.pixelSize: Style.secondarySize
                color: PopupStyle.secondary
                wrapMode: Text.Wrap
            }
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
            RowLayout {
                width: parent.width
                spacing: Style.compactSpacing
                Choice {
                    id: exitChoice
                    objectName: "exitNodeChooser"
                    flat: true
                    pending: !!root.controller && root.controller.pending("exit-node")
                    inFlight: !!root.controller && !!root.controller.inFlight && root.controller.inFlight.action === "exit-node"
                    refusesWhilePending: false
                    leftPadding: 0
                    rightPadding: Style.smallSpacing
                    text: !root.snapshot ? "Unknown" : root.exitSelection && root.exitSelection.selected ? (root.exitSelection.target || root.exitSelection.selected).label : "Select a node"
                    Accessible.name: "Exit node: " + text
                    contentItem: Column {
                        spacing: Style.smallSpacing
                        SelectableLabel {
                            id: exitLabel
                            objectName: "exitNodeLabel"
                            text: "Exit node"
                            font.pixelSize: Style.secondarySize
                            color: PopupStyle.secondary
                        }
                        Row {
                            id: nameRow
                            width: parent.width
                            spacing: Style.smallSpacing
                            Text {
                                width: Math.min(implicitWidth, parent.width - exitCaret.width - parent.spacing)
                                text: exitChoice.text
                                textFormat: Text.PlainText
                                font: exitChoice.font
                                color: exitChoice.textColor
                                wrapMode: Text.Wrap
                            }
                            UtilityIcon {
                                id: exitCaret
                                visible: !exitChoice.marked
                                anchors.verticalCenter: parent.verticalCenter
                                profile: root.iconProfile
                                kind: exitChoice.opened ? "up" : "down"
                                color: exitChoice.textColor
                            }
                            PopupWaitingMark {
                                objectName: "exitNodeChooserPendingMark"
                                visible: exitChoice.marked
                                width: 16
                                height: 16
                                anchors.verticalCenter: parent.verticalCenter
                                color: exitChoice.textColor
                            }
                        }
                    }
                    rows: !root.snapshot ? [] : root.snapshot.exits.map(row => ({
                                name: "exitNode-" + row.id,
                                id: row.id,
                                label: row.label + (row.online ? "" : " · Offline"),
                                value: row.address,
                                selected: root.selectedExit(row),
                                enabled: !!root.exitSelection && root.exitSelection.writable && row.online
                            }))
                    enabled: rows.length > 0 && !root.disconnecting
                    Accessible.description: root.disconnecting ? "Disconnecting…" : ""
                    onChosen: row => root.exitSelection.choose(row.value, row.id)
                }
                PopupSwitch {
                    objectName: "exitNodeEnabled"
                    Layout.alignment: Qt.AlignVCenter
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
            PopupDetailCommand {
                id: detailsButton
                objectName: "tailscaleDetails"
                leftPadding: Style.popupDetailInset
                rightPadding: Style.popupDetailInset
                // Align text with the details; retain the padded target in the frame gutter.
                x: root.frameFeedbackGutter - leftPadding
                width: Math.min(implicitWidth, parent.width - 2 * root.frameFeedbackGutter + leftPadding)
                text: "Connection details"
                flat: true
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                disclosure: true
                expanded: root.detailsExpanded
                onClicked: root.detailsExpanded = !root.detailsExpanded
                trailingComponent: UtilityIcon {
                    profile: root.iconProfile
                    kind: root.detailsExpanded ? "up" : "down"
                    color: detailsButton.textColor
                }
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
            PopupDetailCommand {
                id: advancedButton
                objectName: "tailscaleAdvanced"
                flat: true
                leftPadding: Style.popupDetailInset
                rightPadding: Style.popupDetailInset
                // Keep the label on the shared content edge, not the pill edge.
                x: root.frameFeedbackGutter - leftPadding
                width: Math.min(implicitWidth, parent.width - 2 * root.frameFeedbackGutter + leftPadding)
                text: "More options"
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                disclosure: true
                expanded: root.advanced
                onClicked: root.advanced = !root.advanced
                trailingComponent: UtilityIcon {
                    profile: root.iconProfile
                    kind: root.advanced ? "up" : "down"
                    color: advancedButton.textColor
                }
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
                RowLayout {
                    width: parent.width
                    spacing: Style.compactSpacing
                    SelectableLabel {
                        objectName: "accountLabel"
                        Layout.leftMargin: 0
                        Layout.preferredWidth: Math.min(92, parent.width * 0.35)
                        text: "Account"
                        font.pixelSize: Style.secondarySize
                        color: PopupStyle.secondary
                        wrapMode: Text.Wrap
                    }
                    Choice {
                        id: accountChoice
                        objectName: "accountChooser"
                        pending: !!root.controller && root.controller.pending("switch")
                        inFlight: !!root.controller && !!root.controller.inFlight && root.controller.inFlight.action === "switch"
                        refusesWhilePending: false
                        text: !root.snapshot ? "Unknown" : (root.snapshot.accounts.find(row => row.selected) || {}).label || "None"
                        Accessible.name: "Saved account: " + text
                        enabled: rows.length > 0
                        Accessible.description: "Switching accounts changes this device's network connection"
                        rows: !root.snapshot ? [] : root.snapshot.accounts.map(row => ({
                                    name: "tailscaleAccount-" + row.id,
                                    label: row.label + " · " + row.tailnet,
                                    value: row.id,
                                    selected: row.selected,
                                    enabled: root.accountWritable && (!row.selected || root.controller.pending("switch"))
                                }))
                        onChosen: row => root.controller.request("switch", row.value)
                    }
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
