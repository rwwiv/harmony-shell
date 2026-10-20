import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

BluetoothPowerControl {
    id: root
    property string helperPath: Quickshell.shellPath("bluetooth_power.py")
    property var wirelessController: null
    transportBusy: powerProcess.running || (!!wirelessController && (!wirelessController.ready || wirelessController.busy))

    // No ready/daemon-owner property exists in the native 0.3.1 API. An empty
    // model cannot distinguish startup, a missing controller, or a stopped daemon.
    // Observe state enums; power writes bypass the optimistically cached setter.
    // Installed Bluetooth metadata names the unexported UntypedObjectModel;
    // runtime models expose ObjectModel.values.
    // qmllint disable unresolved-type
    snapshot: ({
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

    onPowerRequested: (adapter, powered) => {
        if (wirelessController) {
            wirelessController.request("power", "/org/bluez/" + adapter, powered, "tile");
            root.requestFinished("");
            return;
        }
        powerProcess.command = ["timeout", "--kill-after=1s", "4s", "python3", "-B", root.helperPath, adapter, powered ? "on" : "off"];
        powerProcess.running = true;
    }
    property Process power: Process {
        id: powerProcess
        property bool started: false
        onStarted: started = true
        onRunningChanged: {
            if (running)
                started = false;
            else if (!started)
                root.requestFinished("Could not start Bluetooth power request.");
        }
        // Quickshell metadata omits QProcess::ExitStatus.
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => root.requestFinished(code === 0 && status === 0 ? "" : "Bluetooth power request failed; check permissions or Bluetooth controls.")
        // qmllint enable signal-handler-parameters
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel: Bluetooth power helper failed")
        }
    }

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
