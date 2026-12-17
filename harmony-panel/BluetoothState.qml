import QtQml
import Quickshell.Bluetooth

QtObject {
    id: root

    // No ready/daemon-owner property exists in the native 0.3.1 API. An empty
    // model cannot distinguish startup, a missing controller, or a stopped daemon.
    // Observe state enums; power writes bypass the optimistically cached setter.
    // Installed Bluetooth metadata names the unexported UntypedObjectModel;
    // runtime models expose ObjectModel.values.
    // qmllint disable unresolved-type
    readonly property var snapshot: ({
            "adapters": Bluetooth.adapters.values.map(adapter => {
                return ({
                        "name": adapter.name,
                        "id": adapter.adapterId,
                        "state": root.adapterState(adapter.state),
                        "devices": adapter.devices.values.map(device => {
                            return ({
                                    "name": device.name,
                                    "address": device.address,
                                    "state": root.deviceState(device.state),
                                    "batteryAvailable": device.batteryAvailable,
                                    "battery": device.battery
                                });
                        })
                    });
            })
        })
    // qmllint enable unresolved-type

    function adapterState(state): string {
        switch (state) {
        case BluetoothAdapterState.Disabled:
            return "off";
        case BluetoothAdapterState.Enabled:
            return "on";
        case BluetoothAdapterState.Enabling:
            return "enabling";
        case BluetoothAdapterState.Disabling:
            return "disabling";
        case BluetoothAdapterState.Blocked:
            return "blocked";
        default:
            return "unknown";
        }
    }

    function deviceState(state): string {
        switch (state) {
        case BluetoothDeviceState.Connected:
            return "connected";
        case BluetoothDeviceState.Connecting:
            return "connecting";
        case BluetoothDeviceState.Disconnecting:
            return "disconnecting";
        default:
            return "disconnected";
        }
    }
}
