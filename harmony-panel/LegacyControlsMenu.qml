pragma ComponentBehavior: Bound
import QtQuick
import "assets/icons" as Icons
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "Bluetooth.js" as BluetoothView
import "Vpn.js" as Vpn

Controls.Control {
    id: root
    property string harmonySymbol: Icons.IconStyle.heavy ? "dela" : "mochiy"
    property var dndEnabled: null
    property bool dndOwnChange: false
    property bool idleOwnChange: false
    property var inhibited: null
    property bool dndBusy: false
    property bool idleBusy: false
    property string dndError: ""
    property string idleError: ""
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property bool connectivityEnabled: true
    property var trayItems: []
    property Component trayMenuSourceComponent
    property Item popupHost: null
    readonly property Item dropdownSurface: tray.dropdownSurface
    property var bluetoothController: null
    property var vpnController: null
    property string bluetoothActionError: ""
    readonly property var bluetoothState: BluetoothView.view(bluetoothController ? bluetoothController.snapshot : null)
    readonly property var vpnState: Vpn.view(vpnController && vpnController.available ? vpnController.snapshot : null)
    readonly property string bluetoothError: [bluetoothController ? bluetoothController.errorText || "" : "", bluetoothActionError].filter(Boolean).join(" · ")
    readonly property string vpnError: vpnController ? vpnController.actionError || "" : ""
    signal detailsRequested(string destination, Item origin)
    signal dndToggleRequested
    signal idleToggleRequested
    signal trayMenuRequested
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0
    function reset() {
        tray.reset();
        root.forceActiveFocus();
    }
    function closeDropdown() {
        tray.closeDropdown();
    }
    function handleEscape() {
        return tray.handleEscape();
    }
    function openDetails(destination) {
        closeDropdown();
        detailsRequested(destination, destination === "bluetooth" ? bluetooth.detailsButton : vpn.detailsButton);
    }
    contentItem: Column {
        id: contents
        spacing: Style.spacing
        Column {
            width: parent.width
            spacing: Style.spacing
            PopupTitle {
                objectName: "controlsTitle"
                width: parent.width
                iconSize: 40
                iconSlotHeight: 48
                title: "Controls"
                subtitle: "Quick settings"
                iconComponent: HarmonySymbolIcon {
                    symbol: root.harmonySymbol
                    implicitWidth: 40
                    implicitHeight: 40
                    color: PopupStyle.foreground
                }
            }
            Row {
                width: parent.width
                spacing: Style.compactSpacing
                visible: root.connectivityEnabled
                ConnectivityTile {
                    id: bluetooth
                    cornerRadius: Style.popupInnerRadius * root.cornerScale
                    animationsEnabled: root.animationsEnabled
                    objectName: "bluetoothTile"
                    width: (parent.width - parent.spacing) / 2
                    text: "Bluetooth"
                    modeEnabled: root.bluetoothController ? root.bluetoothController.enabled : null
                    busy: (root.bluetoothController ? root.bluetoothController.actionBusy : false) || ["enabling", "disabling"].includes(root.bluetoothState.power)
                    actionable: !!root.bluetoothController && root.bluetoothController.canToggle
                    description: root.bluetoothError || root.bluetoothState.status
                    iconComponent: BluetoothIcon {
                        bluetoothState: bluetooth.modeEnabled === null ? root.bluetoothState : Object.assign({}, root.bluetoothState, {
                            power: bluetooth.modeEnabled ? "on" : "off"
                        })
                        color: bluetooth.foregroundColor
                    }
                    onToggleRequested: root.bluetoothController.toggle()
                    onDetailsRequested: root.openDetails("bluetooth")
                }
                ConnectivityTile {
                    id: vpn
                    cornerRadius: Style.popupInnerRadius * root.cornerScale
                    animationsEnabled: root.animationsEnabled
                    objectName: "vpnTile"
                    width: (parent.width - parent.spacing) / 2
                    text: "Tailscale"
                    actionable: !!root.vpnController && root.vpnController.available && root.vpnController.canToggle
                    modeEnabled: root.vpnState.partial ? null : root.vpnState.connected
                    busy: root.vpnController ? root.vpnController.actionBusy : false
                    description: root.vpnError || root.vpnState.summary
                    iconComponent: VpnIcon {
                        animationsEnabled: root.animationsEnabled
                        vpnState: root.vpnState
                        color: vpn.foregroundColor
                    }
                    onToggleRequested: {
                        if (root.vpnController && root.vpnController.canToggle && typeof root.vpnController.toggle === "function")
                            root.vpnController.toggle();
                    }
                    onDetailsRequested: root.openDetails("vpn")
                }
            }
            Row {
                width: parent.width
                spacing: Style.compactSpacing
                ControlsTile {
                    id: dnd
                    cornerRadius: Style.popupInnerRadius * root.cornerScale
                    animationsEnabled: root.animationsEnabled
                    objectName: "dndToggle"
                    width: (parent.width - parent.spacing) / 2
                    text: "Do not disturb"
                    modeEnabled: root.dndEnabled
                    busy: root.dndBusy
                    ownChange: root.dndOwnChange
                    onClicked: root.dndToggleRequested()
                    iconComponent: DndIcon {
                        dndEnabled: root.dndEnabled
                        animationsEnabled: root.animationsEnabled
                        color: dnd.foregroundColor
                    }
                }
                ControlsTile {
                    id: idle
                    cornerRadius: Style.popupInnerRadius * root.cornerScale
                    animationsEnabled: root.animationsEnabled
                    objectName: "idleToggle"
                    width: (parent.width - parent.spacing) / 2
                    text: "Keep awake"
                    modeEnabled: root.inhibited
                    busy: root.idleBusy
                    ownChange: root.idleOwnChange
                    Accessible.description: statusText + ". Keep awake inhibits idle actions that honor logind idle inhibitors. Manual suspend remains available."
                    onClicked: {
                        root.idleOwnChange = true;
                        root.idleToggleRequested();
                        root.idleOwnChange = false;
                    }
                    iconComponent: IdleIcon {
                        inhibited: root.inhibited
                        animationsEnabled: root.animationsEnabled
                        color: idle.foregroundColor
                    }
                }
            }
            SelectableLabel {
                objectName: "dndError"
                width: parent.width
                visible: !!root.dndError
                text: root.dndError ? "Do not disturb: " + root.dndError : ""
                textFormat: Text.PlainText
                font.pixelSize: Style.secondarySize
                color: PopupStyle.foreground
                wrapMode: Text.Wrap
            }
        }
        SelectableLabel {
            objectName: "idleError"
            width: parent.width
            visible: !!root.idleError
            text: root.idleError ? "Keep awake: " + root.idleError : ""
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.foreground
            wrapMode: Text.Wrap
        }
        Rectangle {
            objectName: "controlsTraySeparator"
            visible: tray.visibleItems.length > 0
            x: Style.innerInset
            width: parent.width - 2 * Style.innerInset
            height: 1
            color: PopupStyle.popupEdge
        }
        TrayGrid {
            id: tray
            objectName: "controlsTrayGrid"
            width: parent.width
            items: root.trayItems
            menuSourceComponent: root.trayMenuSourceComponent
            popupHost: root.popupHost
            focusFallback: root
            cornerScale: root.cornerScale
            animationsEnabled: root.animationsEnabled
            onMenuRequested: root.trayMenuRequested()
        }
    }
}
