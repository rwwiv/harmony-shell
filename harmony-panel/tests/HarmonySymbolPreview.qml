pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import ".."
import "../components"
import "../Settings.js" as Settings

Rectangle {
    id: root
    required property string settingsJson
    Component.onCompleted: {
        const parsed = Settings.parse(settingsJson);
        if (parsed.error)
            throw new Error(parsed.error);
        PopupStyle.palette = parsed.snapshot.appearance.popup;
        PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
    }
    width: 736
    height: 320
    color: "#151413"
    Row {
        x: 16
        y: 16
        spacing: 24
        Repeater {
            model: ["mochiy", "dela"]
            Column {
                id: example
                required property string modelData
                width: 340
                spacing: 16
                Label {
                    text: example.modelData === "mochiy" ? "Mochiy Pop One" : "Dela Gothic One"
                    color: "#e0e0e0"
                    font.pixelSize: 18
                }
                Row {
                    ControlsButton {
                        harmonySymbol: example.modelData
                        centerPitch: 38
                        animationsEnabled: false
                    }
                    NetworkButton {
                        centerPitch: 38
                        snapshot: ({
                                available: true,
                                connected: true,
                                kind: "ethernet"
                            })
                    }
                    AudioButtonView {
                        centerPitch: 38
                        volume: 1
                        available: true
                        animationsEnabled: false
                    }
                }
                Item {
                    width: parent.width
                    height: menu.implicitHeight + 32
                    PopupSurface {
                        anchors.fill: parent
                        radius: menu.popupRadius
                    }
                    LegacyControlsMenu {
                        id: menu
                        x: 16
                        y: 16
                        width: parent.width - 32
                        harmonySymbol: example.modelData
                        connectivityEnabled: false
                        dndEnabled: false
                        inhibited: true
                        animationsEnabled: false
                    }
                }
                Row {
                    spacing: 16
                    Repeater {
                        model: ["#e0e0e0", "#1c1917"]
                        Rectangle {
                            required property string modelData
                            width: 48
                            height: 48
                            color: modelData === "#e0e0e0" ? "#1c1917" : "#e0e0e0"
                            HarmonySymbolIcon {
                                anchors.centerIn: parent
                                width: 40
                                height: 40
                                symbol: example.modelData
                                color: parent.modelData
                            }
                        }
                    }
                }
            }
        }
    }
}
