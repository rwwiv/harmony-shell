import Quickshell
import Quickshell.Services.UPower
import "Battery.js" as Battery

Scope {
    BatteryKernelState {
        id: kernel
    }
    readonly property var snapshot: {
        const device = UPower.displayDevice;
        const ready = device !== null && device.ready;
        let state = "Unknown";
        if (ready) {
            switch (device.state) {
            case UPowerDeviceState.Charging:
                state = "Charging";
                break;
            case UPowerDeviceState.Discharging:
                state = "Discharging";
                break;
            case UPowerDeviceState.Empty:
                state = "Empty";
                break;
            case UPowerDeviceState.FullyCharged:
                state = "FullyCharged";
                break;
            case UPowerDeviceState.PendingCharge:
                state = "PendingCharge";
                break;
            case UPowerDeviceState.PendingDischarge:
                state = "PendingDischarge";
                break;
            default:
                state = "Unknown";
            }
        }
        return {
            ready: ready,
            present: ready && device.isPresent && device.isLaptopBattery,
            percentage: ready ? Battery.fraction(device.percentage) : null,
            state: state,
            rateWatts: ready && Number.isFinite(device.changeRate) ? Math.abs(device.changeRate) : null,
            secondsToEmpty: ready ? Battery.positive(device.timeToEmpty) : null,
            secondsToFull: ready ? Battery.positive(device.timeToFull) : null,
            capacityWh: ready ? Battery.positive(device.energyCapacity) : null,
            // The composite display device carries no health; read the physical battery.
            health: Battery.health(UPower.devices.values),
            onBattery: UPower.onBattery,
            holdSnapshot: kernel.snapshot
        };
    }
}
