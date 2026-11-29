pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "Bluetooth.js" as BluetoothView

Controls.Control {
    id: root
    property bool animationsEnabled: true
    readonly property string contentTransitionKey: wireless.showAvailable ? "discovery" : wireless.showSaved ? "saved" : "overview"
    property string contentTransitionDirection: "replace"
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    readonly property alias actions: wireless
    property bool advancedDispatched: false
    property bool presentationActive: false
    property var bluetoothState: BluetoothView.view(null)
    property string iconProfile: "ripple"
    property string errorText: ""
    property string failure: ""
    property var controller: null
    property bool detailsExpanded: false
    property Item popupHost: Controls.Overlay.overlay
    readonly property var headerActions: header.loadedTrailing
    readonly property var overflow: headerActions ? headerActions.overflow : null
    readonly property var powerSwitch: headerActions ? headerActions.powerSwitch : null
    readonly property bool controllerCurrent: !!controller && controller.ready
    readonly property bool controlsUnavailable: !!controller && controller.unavailable === true
    readonly property bool serviceAbsent: !!controller && controller.service === "absent"
    readonly property var headerState: serviceAbsent ? BluetoothView.controllerView(null, "") : controllerCurrent ? BluetoothView.controllerView(controller.snapshot, wireless.adapterPath) : bluetoothState
    readonly property bool controllerBody: controllerCurrent && !!wireless.adapter && !wireless.confirmedOff
    readonly property bool showPower: !wireless.showAvailable && !!controller && !controlsUnavailable && !(controllerCurrent && wireless.adapters.length === 0)
    readonly property string bodyCommand: serviceAbsent ? "" : wireless.powerBlocked && wireless.adapter.blocked === "soft" ? "Unblock in Bluetooth settings" : !controller || controlsUnavailable ? "Open Bluetooth settings" : ""
    readonly property string headerStatus: serviceAbsent ? "Not running" : controllerCurrent && !wireless.adapters.length ? "" : wireless.powerBlocked || headerState.power === "blocked" ? "Blocked" : controllerCurrent && wireless.powerChanging ? wireless.powerStatus : !headerState.available || controllerCurrent && wireless.observedPower === null ? "Unknown" : ""
    onControllerBodyChanged: if (!controllerBody && presentationActive)
        Qt.callLater(focusBodyFallback)
    onBodyCommandChanged: if (!controllerBody && presentationActive)
        Qt.callLater(focusBodyFallback)
    onControlsUnavailableChanged: if (controlsUnavailable)
        abandonUnavailableView()
    onServiceAbsentChanged: if (serviceAbsent)
        abandonUnavailableView()
    readonly property Item dropdownSurface: (overflow ? overflow.dropdownSurface : null) || wireless.rowMenuSurface
    signal actionRequested
    signal viewChanged
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0

    function reset() {
        presentationActive = false;
        closeDropdown();
        advancedDispatched = false;
        detailsExpanded = false;
        wireless.reset();
        root.forceActiveFocus();
        presentationActive = true;
    }
    function closed() {
        presentationActive = false;
        closeDropdown();
        wireless.closed();
    }
    function handleEscape() {
        if (overflow && overflow.handleEscape())
            return true;
        return wireless.handleEscape();
    }
    function closeDropdown() {
        if (overflow)
            overflow.closeDropdown();
    }
    function advanced() {
        if (advancedDispatched)
            return;
        advancedDispatched = true;
        closed();
        actionRequested();
    }
    function focusBodyFallback() {
        if (!presentationActive || controllerBody)
            return;
        if (wireless.showAvailable) {
            wireless.focusBack(Qt.OtherFocusReason);
            return;
        }
        if (bodyAction.visible)
            bodyAction.forceActiveFocus(Qt.OtherFocusReason);
        else if (fallbackAction.visible && bodyCommand)
            fallbackAction.forceActiveFocus(Qt.OtherFocusReason);
        else if (powerSwitch && powerSwitch.visible && powerSwitch.enabled && wireless.observedPower === false)
            powerSwitch.forceActiveFocus(Qt.OtherFocusReason);
        else if (overflow)
            overflow.forceActiveFocus(Qt.OtherFocusReason);
    }
    function abandonUnavailableView() {
        if (!wireless || wireless.overview)
            return;
        wireless.clearTarget();
        wireless.showAvailable = false;
        wireless.showSaved = false;
    }

    contentItem: Column {
        id: contents
        spacing: wireless.powerBlocked || root.serviceAbsent ? Style.spaceRelated : Style.popupInventoryHeaderBodySpacing
        CompactPopupTitle {
            id: header
            objectName: "popupHeader"
            width: parent.width
            title: wireless.showAvailable ? "Pair device" : "Bluetooth"
            subtitle: wireless.showAvailable ? "" : root.headerStatus
            navigation: wireless.showAvailable ? "back" : ""
            backName: "Back to Bluetooth"
            onBackRequested: wireless.leaveDiscovery(backControl && backControl.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason)
            Binding {
                target: header.backControl
                property: "objectName"
                value: "wirelessDiscoveryBack"
                when: header.backControl !== null
            }
            trailingComponent: Component {
                Row {
                    property alias overflow: menuOverflow
                    readonly property var powerSwitch: powerLoader.item
                    spacing: Style.smallSpacing
                    Loader {
                        id: powerLoader
                        sourceComponent: root.showPower ? powerControl : null
                    }
                    PopupOverflow {
                        id: menuOverflow
                        anchors.verticalCenter: parent.verticalCenter
                        objectName: "bluetoothOverflow"
                        description: wireless.showAvailable ? "Bluetooth settings. Devices in bluetui. Lifts a software block first." : qsTr("Bluetooth settings")
                        popupHost: root.popupHost
                        animationsEnabled: root.animationsEnabled
                        cornerScale: root.cornerScale
                        actions: [
                            {
                                text: "Bluetooth settings",
                                objectName: "detailsAction",
                                description: "Devices in bluetui. Lifts a software block first.",
                                action: function () {
                                    root.advanced();
                                }
                            }
                        ]
                    }
                }
            }
            titleLabel.objectName: "bluetoothTitle"
            subtitleLabel.objectName: "bluetoothStatus"
            iconComponent: Component {
                BluetoothIcon {
                    color: PopupStyle.foreground
                    bluetoothState: root.headerState
                    iconProfile: root.iconProfile
                }
            }
        }
        SelectableLabel {
            objectName: "bluetoothHandoffError"
            width: parent.width
            visible: !!text
            text: root.failure === "start" ? "Could not open Bluetooth settings." : root.failure === "exit" ? "Bluetooth settings exited with an error." : ""
            font.pixelSize: Style.quietSize
            color: PopupStyle.error
            wrapMode: Text.Wrap
        }
        SelectableLabel {
            objectName: "bluetoothPowerError"
            width: parent.width
            visible: !!text
            text: root.controllerCurrent && !wireless.powerBlocked && root.controller.powerError ? root.controller.powerError : ""
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.error
            wrapMode: Text.Wrap
        }
        WirelessControls {
            id: wireless
            popupHost: root.popupHost
            animationsEnabled: root.animationsEnabled
            iconProfile: root.iconProfile
            width: parent.width
            controller: root.controller
            visible: root.controllerCurrent && !confirmedOff || (!!root.controller && !root.controlsUnavailable && !root.serviceAbsent && showAvailable)
            flatPresentation: true
            detailCornerScale: root.cornerScale
            cornerRadius: Style.popupInnerRadius * root.cornerScale
            onViewChanged: {
                if (!root)
                    return;
                root.detailsExpanded = false;
                if (!root.controllerBody && root.presentationActive)
                    Qt.callLater(() => {
                        if (root)
                            root.focusBodyFallback();
                    });
                root.viewChanged();
            }
            onBackFocusRequested: reason => {
                if (header.backControl)
                    header.backControl.forceActiveFocus(reason);
            }
            onNavigationStarting: direction => {
                if (root)
                    root.contentTransitionDirection = direction;
            }
        }
        PopupDetailCommand {
            id: bodyAction
            objectName: "bluetoothBodyAction"
            visible: root.controllerCurrent && root.bodyCommand === "Unblock in Bluetooth settings"
            text: root.bodyCommand
            tier: "quiet"
            animationsEnabled: root.animationsEnabled
            cornerScale: root.cornerScale
            onClicked: root.advanced()
        }
        Item {
            id: fallbackHeading
            objectName: "bluetoothFallbackHeading"
            width: parent.width
            implicitHeight: Math.max(32, fallbackLabel.implicitHeight, fallbackAction.implicitHeight)
            visible: !root.controllerCurrent && !root.serviceAbsent && wireless.overview && (!!root.bodyCommand || root.bluetoothState.available)
            SelectableLabel {
                id: fallbackLabel
                objectName: "bluetoothFallbackDevicesHeading"
                width: parent.width - fallbackAction.width - Style.spaceRelated
                anchors.verticalCenter: parent.verticalCenter
                text: "Devices" + (root.bluetoothState.available ? " · " + (root.bluetoothState.devices || []).filter(device => device.state === "connected").length + " connected" : "")
                font.pixelSize: Style.groupHeadingSize
                font.weight: Style.groupHeadingWeight
                color: PopupStyle.foreground
            }
            PopupDetailCommand {
                id: fallbackAction
                objectName: "bluetoothFallbackAction"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.bodyCommand || "Pair device"
                tier: "quiet"
                animationsEnabled: root.animationsEnabled
                cornerScale: root.cornerScale
                onClicked: {
                    if (root.bodyCommand)
                        root.advanced();
                    else
                        wireless.discoveryFocusReason = fallbackAction.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason;
                    if (!root.bodyCommand)
                        wireless.showAvailable = true;
                }
            }
        }
        Column {
            objectName: "bluetoothReadings"
            width: parent.width
            visible: fallbackHeading.visible && !!root.bluetoothState.available && (root.bluetoothState.devices || []).length > 0
            Repeater {
                model: root.bluetoothState.devices || []
                PopupListRow {
                    id: readingRow
                    required property var modelData
                    readonly property bool connectedReading: modelData.state === "connected"
                    readonly property bool hasBattery: connectedReading && typeof modelData.battery === "number" && Number.isFinite(modelData.battery) && modelData.battery >= 0 && modelData.battery <= 100
                    width: parent.width
                    objectName: "bluetoothReading-" + modelData.name
                    variant: "action"
                    lane: "none"
                    focusPolicy: Qt.NoFocus
                    text: modelData.name
                    statusText: connectedReading ? "Connected" : (modelData.status || "").split(" · ")[0]
                    statusSource: "observation"
                    Accessible.role: Accessible.StaticText
                    Accessible.description: statusText + (hasBattery ? ", battery " + modelData.battery + "%" : "")
                    statusLabel.visible: !connectedReading && !!statusText
                    statusLabel.Accessible.ignored: connectedReading
                    Row {
                        parent: readingRow.statusLabel.parent
                        y: readingRow.statusLabel.y
                        visible: readingRow.connectedReading
                        Text {
                            id: readingPrefix
                            text: readingRow.hasBattery ? "Connected · " : "Connected"
                            width: readingMetrics.advanceWidth
                            font.pixelSize: Style.quietSize
                            color: PopupStyle.secondary
                            Accessible.ignored: true
                            TextMetrics {
                                id: readingMetrics
                                text: readingPrefix.text
                                font: readingPrefix.font
                            }
                        }
                        BatteryIcon {
                            objectName: "bluetoothReadingBattery-" + readingRow.modelData.name
                            width: 19.5
                            height: 13.5
                            y: readingPrefix.baselineOffset - 11.25
                            visible: readingRow.hasBattery
                            available: readingRow.hasBattery
                            percentage: readingRow.hasBattery ? readingRow.modelData.battery : 0
                            iconProfile: root.iconProfile
                            fontScale: 0.75
                            color: PopupStyle.secondary
                            fillColor: PopupStyle.secondary
                            charging: false
                            holding: false
                        }
                    }
                }
            }
        }
        SelectableLabel {
            objectName: "bluetoothStateExplanation"
            width: parent.width
            visible: !!text
            text: root.serviceAbsent ? "Start the bluetooth service to use Bluetooth." : wireless.powerBlocked && wireless.adapter.blocked === "hard" ? "Use the Bluetooth hardware switch or key." : root.controlsUnavailable ? "Bluetooth controls unavailable" : ""
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.secondary
            wrapMode: Text.Wrap
        }
    }
    Component {
        id: powerControl
        PopupSwitch {
            animationsEnabled: root.animationsEnabled
            objectName: "wirelessPower"
            size: "compact"
            value: root.serviceAbsent ? false : wireless.shownPower
            pending: wireless.powerChanging
            enabled: wireless.powerReady
            Accessible.name: "Bluetooth power" + (wireless.adapter ? " · " + wireless.adapter.name : "")
            onClicked: wireless.togglePower()
        }
    }
}
