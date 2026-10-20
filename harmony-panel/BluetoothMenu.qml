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
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    readonly property alias actions: wireless
    property bool advancedDispatched: false
    property var bluetoothState: BluetoothView.view(null)
    property string iconProfile: "ripple"
    property string errorText: ""
    property var controller: null
    property bool detailsExpanded: false
    property Item popupHost: Controls.Overlay.overlay
    readonly property var headerActions: header.loadedTrailing
    readonly property var overflow: headerActions ? headerActions.overflow : null
    readonly property Item dropdownSurface: overflow ? overflow.dropdownSurface : null
    signal actionRequested
    signal viewChanged
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0

    function reset() {
        closeDropdown();
        advancedDispatched = false;
        detailsExpanded = false;
        wireless.reset();
        root.forceActiveFocus();
    }
    function closed() {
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

    contentItem: Column {
        id: contents
        spacing: Style.popupInventoryHeaderBodySpacing
        CompactPopupTitle {
            id: header
            objectName: "popupHeader"
            width: parent.width
            title: "Bluetooth"
            subtitle: root.controller ? wireless.powerChanging ? wireless.powerStatus : wireless.observedPower === true || wireless.observedPower === false ? "" : wireless.status : root.bluetoothState.available ? root.bluetoothState.power === "on" ? "" : root.bluetoothState.status : "Unavailable"
            trailingComponent: Component {
                Row {
                    property alias overflow: menuOverflow
                    spacing: Style.smallSpacing
                    Loader {
                        sourceComponent: root.controller ? powerControl : null
                    }
                    PopupOverflow {
                        id: menuOverflow
                        anchors.verticalCenter: parent.verticalCenter
                        objectName: "bluetoothOverflow"
                        description: qsTr("Bluetooth settings")
                        popupHost: root.popupHost
                        animationsEnabled: root.animationsEnabled
                        cornerScale: root.cornerScale
                        actions: [
                            {
                                text: "Bluetooth settings",
                                objectName: "detailsAction",
                                description: "Open external Bluetooth controls",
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
                    bluetoothState: root.controller && !root.controller.ready ? BluetoothView.view(null) : root.bluetoothState
                    iconProfile: root.iconProfile
                }
            }
        }
        SelectableLabel {
            objectName: "bluetoothPowerError"
            width: parent.width
            visible: !!text
            text: root.controller && root.controller.powerError ? root.controller.powerError : ""
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.error
            wrapMode: Text.Wrap
        }
        WirelessControls {
            id: wireless
            animationsEnabled: root.animationsEnabled
            width: parent.width
            controller: root.controller
            flatPresentation: true
            detailCornerScale: root.cornerScale
            cornerRadius: Style.popupInnerRadius * root.cornerScale
            onViewChanged: {
                root.detailsExpanded = false;
                if (wireless.confirmedOff && root.overflow)
                    root.overflow.forceActiveFocus(Qt.OtherFocusReason);
                root.viewChanged();
            }
        }
        PropertyList {
            objectName: "bluetoothDevices"
            horizontalPadding: 0
            background: null
            width: parent.width
            rows: (root.bluetoothState.devices || []).map(device => ({
                        label: device.name || "Unnamed device",
                        value: device.status || "Status unavailable"
                    }))
            visible: !root.controller && root.bluetoothState.power !== "off" && rows.length > 0
        }
        PropertyList {
            objectName: "bluetoothAdapters"
            horizontalPadding: 0
            background: null
            width: parent.width
            rows: root.bluetoothState.adapterRows || []
            visible: !root.controller && root.bluetoothState.power !== "off" && rows.length > 0
        }
        SelectableLabel {
            objectName: "bluetoothError"
            width: parent.width
            visible: !!text
            text: root.errorText
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.error
            wrapMode: Text.Wrap
        }
    }
    Component {
        id: powerControl
        PopupSwitch {
            animationsEnabled: root.animationsEnabled
            objectName: "wirelessPower"
            value: wireless.shownPower
            pending: wireless.powerChanging
            enabled: wireless.powerReady
            Accessible.name: "Bluetooth power" + (wireless.adapter ? " · " + wireless.adapter.name : "")
            onClicked: wireless.togglePower()
        }
    }
}
