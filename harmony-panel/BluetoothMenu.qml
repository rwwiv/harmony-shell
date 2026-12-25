pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "Bluetooth.js" as BluetoothView

Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property var adwaita: null
    readonly property color foreground: adwaita?.foreground ?? PopupStyle.foreground
    readonly property color secondary: adwaita?.secondary ?? PopupStyle.secondary
    property bool animationsEnabled: true
    readonly property int frameContentPadding: adwaita ? Style.wirelessFrameInset : Style.outerInset
    // The extra lane for a device command plus ⋮ still leaves room for the battery reading.
    readonly property int popupWidth: Style.popupWidth + (adwaita ? 2 * Style.wirelessHeadingGap : 0)
    readonly property real frameBottomPadding: !adwaita && powerRow.visible && powerRow.powered && !controller?.powerError ? Style.popupFooterInset : frameContentPadding
    readonly property string contentTransitionKey: "bluetooth"
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    readonly property alias actions: wireless
    property bool presentationActive: false
    property var bluetoothState: BluetoothView.view(null)
    property var controller: null
    property Item popupHost: Controls.Overlay.overlay
    readonly property bool controllerCurrent: !!controller && controller.ready
    readonly property bool controlsUnavailable: !controller || controller.unavailable === true
    readonly property bool serviceAbsent: !!controller && controller.service === "absent"
    readonly property bool controllerBody: controllerCurrent && !!wireless.adapter && !wireless.confirmedOff
    readonly property var authorization: presentationActive && controllerCurrent && wireless.ownsLease ? controller.authorization : null
    readonly property string authorizationId: authorization?.id ?? ""
    onAuthorizationIdChanged: if (authorizationId)
        Qt.callLater(() => {
            if (root.authorizationId && declineAuthorization.visible)
                declineAuthorization.forceActiveFocus(Qt.TabFocusReason);
        })
    onControllerBodyChanged: if (!controllerBody && presentationActive)
        Qt.callLater(focusBodyFallback)
    readonly property bool readFailed: !controllerCurrent && !!controller?.errorText
    readonly property bool waiting: presentationActive && !controllerCurrent && !controlsUnavailable && !serviceAbsent && !readFailed && !fallbackHeading.visible
    onWaitingChanged: coldRead.elapsed = false
    Timer {
        id: coldRead
        property bool elapsed: false
        interval: 1000
        running: root.waiting && !elapsed
        onTriggered: elapsed = true
    }
    readonly property Item dropdownSurface: wireless.rowMenuSurface
    signal viewChanged
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0

    function reset() {
        presentationActive = false;
        closeDropdown();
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
        if (authorization) {
            controller.authorizeService(authorization.id, false);
            root.forceActiveFocus();
            return true;
        }
        return wireless.handleEscape();
    }
    function closeDropdown() {
        const rowMenu = wireless.selectedAnchor as PopupOverflow;
        if (rowMenu)
            rowMenu.closeDropdown();
    }
    function focusBodyFallback(reason = Qt.OtherFocusReason) {
        if (!presentationActive || controllerBody)
            return;
        if (powerRow.visible && powerRow.enabled && wireless.observedPower === false)
            powerRow.action.forceActiveFocus(reason);
        else
            root.forceActiveFocus(reason);
    }
    // A confirmed change may move a device between groups.
    MouseArea {
        id: regroupShield
        anchors.fill: parent
        z: 100
        enabled: wireless.pointerGuardActive
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => mouse.accepted = wireless.guardsPointer(regroupShield, Qt.point(mouse.x, mouse.y))
    }
    contentItem: Column {
        id: contents
        spacing: root.adwaita ? 0 : Style.spaceRelated
        Item {
            visible: root.waiting
            width: parent.width
            height: 2 * Style.popupDeviceHeight
            PopupWaitingMark {
                objectName: "bluetoothWaiting"
                anchors.centerIn: parent
                visible: root.waiting && coldRead.elapsed
                color: root.secondary
                Accessible.role: Accessible.StaticText
                Accessible.name: "Waiting for Bluetooth"
            }
        }
        Column {
            width: parent.width
            spacing: Style.spaceAttached
            visible: !!root.authorization
            SelectableLabel {
                width: parent.width
                text: "Trust this Bluetooth input device?"
                font.pixelSize: Style.primarySize
                color: root.foreground
            }
            Text {
                width: parent.width
                text: root.authorization?.name ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.secondary
                font.pixelSize: Style.secondarySize
            }
            SelectableLabel {
                width: parent.width
                text: root.authorization ? root.authorization.address + " · Input device" : ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: root.secondary
                font.pixelSize: Style.secondarySize
            }
            Row {
                width: parent.width
                layoutDirection: Qt.RightToLeft
                spacing: Style.spaceGroup
                PopupFocusGroup {
                    members: [declineAuthorization, allowAuthorization]
                    axis: "horizontal"
                    tabWalk: true
                }
                PopupDetailCommand {
                    adwaita: root.adwaita
                    id: allowAuthorization
                    text: "Trust & connect"
                    tier: "priority"
                    cornerScale: root.cornerScale
                    animationsEnabled: root.animationsEnabled
                    onClicked: {
                        if (root.authorization)
                            root.controller.authorizeService(root.authorization.id, true);
                        root.forceActiveFocus();
                    }
                }
                PopupDetailCommand {
                    adwaita: root.adwaita
                    id: declineAuthorization
                    text: "Decline"
                    tier: "quiet"
                    cornerScale: root.cornerScale
                    animationsEnabled: root.animationsEnabled
                    onClicked: {
                        if (root.authorization)
                            root.controller.authorizeService(root.authorization.id, false);
                        root.forceActiveFocus();
                    }
                }
            }
        }
        WirelessControls {
            id: wireless
            adwaita: root.adwaita
            popupHost: root.popupHost
            animationsEnabled: root.animationsEnabled
            width: parent.width
            controller: root.controller
            visible: root.controllerCurrent && (!confirmedOff || adapters.length > 1)
            flatPresentation: true
            detailCornerScale: root.cornerScale
            cornerRadius: Style.popupInnerRadius * root.cornerScale
            onViewChanged: {
                if (!root)
                    return;
                if (!root.controllerBody && root.presentationActive)
                    Qt.callLater(() => {
                        if (root)
                            root.focusBodyFallback();
                    });
                root.viewChanged();
            }
        }
        Item {
            id: fallbackHeading
            objectName: "bluetoothFallbackHeading"
            width: parent.width
            implicitHeight: Math.max(32, fallbackLabel.implicitHeight)
            visible: !root.controllerCurrent && !root.serviceAbsent && root.bluetoothState.available && root.bluetoothState.devices.length > 0
            SelectableLabel {
                id: fallbackLabel
                objectName: "bluetoothFallbackDevicesHeading"
                width: parent.width
                anchors.verticalCenter: parent.verticalCenter
                text: "Devices" + (root.bluetoothState.available ? " · " + (root.bluetoothState.devices || []).filter(device => device.state === "connected").length + " connected" : "")
                font.pixelSize: Style.groupHeadingSize
                font.weight: Style.groupHeadingWeight
                color: root.foreground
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
                    adwaita: root.adwaita
                    boxed: !!root.adwaita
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
                            color: root.secondary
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
                            color: root.secondary
                            fillColor: root.secondary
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
            text: {
                if (root.serviceAbsent)
                    return "Start the bluetooth service to use Bluetooth.";
                if (root.controlsUnavailable)
                    return "Bluetooth controls unavailable";
                if (root.controllerCurrent && wireless.powerBlocked) {
                    if (wireless.adapter.blocked === "hard")
                        return "Use the Bluetooth hardware switch or key.";
                    if (wireless.adapter.blocked === "soft")
                        return "Bluetooth is blocked by software.";
                    return "Bluetooth is blocked.";
                }
                if (root.readFailed)
                    return root.controller.errorText;
                if (root.controllerCurrent && wireless.adapter && wireless.observedPower === null)
                    return "Bluetooth status unknown";
                return "";
            }
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: root.secondary
            wrapMode: Text.Wrap
        }
        Rectangle {
            width: parent.width
            height: 1
            color: root.adwaita?.separator ?? PopupStyle.popupEdge
            visible: !root.adwaita && powerRow.visible && wireless.powered
        }
        Item {
            width: parent.width
            height: Style.wirelessFooterGap
            visible: !!root.adwaita && powerRow.visible && wireless.visible
        }
        RadioPower {
            id: powerRow
            adwaita: root.adwaita
            width: parent.width
            visible: !root.controlsUnavailable && !root.serviceAbsent && wireless.powerReady
            action.objectName: "wirelessPower"
            radio: "Bluetooth"
            adapterName: wireless.adapter?.name ?? ""
            animationsEnabled: root.animationsEnabled
            powered: wireless.powered
            shownPower: wireless.shownPower === true
            pending: wireless.powerChanging
            onRequested: wireless.togglePower()
        }
        SelectableLabel {
            objectName: "bluetoothPowerError"
            width: parent.width
            visible: !!text
            text: root.controllerCurrent && !wireless.powerBlocked && root.controller.powerError ? root.controller.powerError : ""
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: root.adwaita?.error ?? PopupStyle.error
            wrapMode: Text.Wrap
        }
        SelectableLabel {
            width: parent.width
            visible: root.presentationActive && wireless.ownsLease && root.controller?.defaultAgent === "unavailable"
            text: "Incoming Bluetooth authorization unavailable."
            color: root.secondary
            font.pixelSize: Style.secondarySize
            wrapMode: Text.Wrap
        }
    }
}
