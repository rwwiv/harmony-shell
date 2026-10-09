import QtQuick
import Quickshell.Services.UPower

QtObject {
    id: root

    // Injectable for offline tests. The native singleton owns D-Bus and logging.
    property var service: PowerProfiles
    readonly property string activeProfile: profileId(service.profile)
    readonly property var profiles: !activeProfile ? [] : service.hasPerformanceProfile ? ["power-saver", "balanced", "performance"] : ["power-saver", "balanced"]

    function profileId(value) {
        switch (value) {
        case PowerProfile.PowerSaver:
            return "power-saver";
        case PowerProfile.Balanced:
            return "balanced";
        case PowerProfile.Performance:
            return "performance";
        default:
            return "";
        }
    }

    function requestProfile(id) {
        if (!profiles.includes(id) || id === activeProfile)
            return;
        // Quickshell 0.3.1 updates this optimistically; it exposes no write result.
        switch (id) {
        case "power-saver":
            service.profile = PowerProfile.PowerSaver;
            break;
        case "balanced":
            service.profile = PowerProfile.Balanced;
            break;
        case "performance":
            service.profile = PowerProfile.Performance;
            break;
        }
    }
}
