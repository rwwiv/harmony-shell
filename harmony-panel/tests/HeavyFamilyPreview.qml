pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: root
    required property string settingsJson
    width: 880
    height: 860
    color: "#151413"
    readonly property var catalogue: ["ethernet", "ethernet-disconnected", "wifi-0", "wifi-1", "wifi-2", "wifi-3", "microphone", "microphone-muted", "speaker-0", "speaker-1", "speaker-2", "speaker-3", "speaker-muted", "bluetooth-on", "bluetooth-connected", "bluetooth-off", "tailscale-connected", "tailscale-off", "battery-empty", "battery-low", "battery-half", "battery-full", "battery-charging", "battery-hold", "battery-unknown", "dnd", "awake", "idle", "power-saver", "performance", "unknown", "error"]
    Text {
        x: 20
        y: 14
        color: "#e0e0e0"
        text: "Installed HeavyIcon · native / inverse / 2× · 32 approved states"
        font.pixelSize: 17
    }
    Grid {
        x: 20
        y: 50
        columns: 4
        spacing: 12
        Repeater {
            model: root.catalogue
            Rectangle {
                id: card
                required property string modelData
                width: 201
                height: 88
                color: "#24211e"
                Text {
                    x: 8
                    y: 7
                    text: card.modelData
                    font.pixelSize: 12
                    color: "#e0e0e0"
                }
                HeavyIcon {
                    x: 16
                    y: 42
                    kind: card.modelData
                    level: card.modelData === "battery-empty" ? 0 : card.modelData === "battery-low" ? 0.2 : card.modelData === "battery-half" ? 0.6 : card.modelData === "battery-charging" ? 0.8 : 1
                }
                Rectangle {
                    x: 65
                    y: 39
                    width: 28
                    height: 28
                    color: "#e0e0e0"
                    HeavyIcon {
                        anchors.centerIn: parent
                        kind: card.modelData
                        color: "#4a4a4a"
                        level: card.modelData === "battery-empty" ? 0 : card.modelData === "battery-low" ? 0.2 : card.modelData === "battery-half" ? 0.6 : card.modelData === "battery-charging" ? 0.8 : 1
                    }
                }
                HeavyIcon {
                    x: 144
                    y: 42
                    kind: card.modelData
                    scale: 2
                    level: card.modelData === "battery-empty" ? 0 : card.modelData === "battery-low" ? 0.2 : card.modelData === "battery-half" ? 0.6 : card.modelData === "battery-charging" ? 0.8 : 1
                }
            }
        }
    }
}
