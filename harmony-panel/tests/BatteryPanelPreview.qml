pragma ComponentBehavior: Bound

import QtQuick
import "../assets/icons" as Icons
import QtQuick.Controls
import ".."
import "../components"
import "../Settings.js" as Settings
import "../Battery.js" as Battery

Rectangle {
    id: preview
    required property string settingsJson
    Component.onCompleted: {
        const parsed = Settings.parse(settingsJson);
        if (parsed.error)
            throw new Error("Invalid preview palette");
        PopupStyle.palette = parsed.snapshot.appearance.popup;
        PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
        Icons.IconStyle.heavy = parsed.snapshot.appearance.heavy;
    }
    width: 1496
    height: Math.max(charging.height, discharging.height, absent.height, 320) + 32
    color: "#151413"
    component Example: Column {
        id: example
        required property string caption
        required property var snapshot
        property alias menu: menu
        width: 360
        spacing: 12
        Label {
            text: example.caption
            color: "#e0e0e0"
            font.pixelSize: 15
        }
        Item {
            width: parent.width
            height: menu.implicitHeight + 32
            PopupSurface {
                anchors.fill: parent
                radius: menu.popupRadius
            }
            BatteryMenu {
                id: menu
                x: 16
                y: 16
                width: parent.width - 32
                animationsEnabled: false
                popupHost: preview
                batteryState: Battery.view(example.snapshot)
                lines: batteryState.lines
                profiles: ["power-saver", "balanced", "performance"]
                activeProfile: "balanced"
            }
        }
    }
    Example {
        id: charging
        x: 16
        y: 16
        caption: "Charging · collapsed"
        snapshot: ({
                ready: true,
                present: true,
                percentage: 0.68,
                state: "Charging",
                onBattery: false,
                rateWatts: 18.4,
                secondsToFull: 2820,
                capacityWh: 57.2
            })
    }
    Example {
        id: discharging
        x: 384
        y: 16
        caption: "Discharging · useful estimate"
        snapshot: ({
                ready: true,
                present: true,
                percentage: 0.43,
                state: "Discharging",
                onBattery: true,
                rateWatts: 8.6,
                secondsToEmpty: 10020,
                capacityWh: 57.2
            })
        menu.activeProfile: "power-saver"
    }
    Example {
        id: absent
        x: 752
        y: 16
        caption: "Profiles unavailable"
        snapshot: ({
                ready: true,
                present: true,
                percentage: 1,
                state: "FullyCharged",
                onBattery: false,
                capacityWh: 57.2
            })
        menu.profiles: []
        menu.activeProfile: ""
    }
    Example {
        x: 1120
        y: 16
        caption: "Estimate only · no Details"
        snapshot: ({
                ready: true,
                present: true,
                percentage: 0.43,
                state: "Discharging",
                secondsToEmpty: 8280
            })
    }
}
