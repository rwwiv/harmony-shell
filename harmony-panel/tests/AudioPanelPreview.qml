import QtQuick
import "../assets/icons" as Icons
import QtQuick.Controls
import ".."
import "../components"
import "../Settings.js" as Settings

Rectangle {
    required property string settingsJson
    Component.onCompleted: {
        const parsed = Settings.parse(settingsJson);
        if (parsed.error)
            throw new Error("Invalid preview palette");
        PopupStyle.palette = parsed.snapshot.appearance.popup;
        PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
        Icons.IconStyle.heavy = parsed.snapshot.appearance.heavy;
    }
    width: 1128
    height: Math.max(output.height, input.height, applications.height) + 32
    color: "#151413"
    component Example: Column {
        id: example
        required property string caption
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
            AudioMenu {
                id: menu
                x: 16
                y: 16
                width: parent.width - 32
                available: true
                volume: 0.65
                deviceName: "Desk speakers"
                devices: [
                    {
                        id: 1,
                        name: "Desk speakers",
                        selected: true
                    },
                    {
                        id: 2,
                        name: "Headphones",
                        selected: false
                    }
                ]
            }
        }
    }
    Example {
        id: output
        x: 16
        y: 16
        caption: "Output · Applications collapsed"
    }
    Example {
        id: input
        x: 384
        y: 16
        caption: "Microphone · muted"
        menu.microphone: true
        menu.muted: true
        menu.volume: 0.42
        menu.deviceName: "USB microphone"
        menu.devices: [
            {
                id: 3,
                name: "USB microphone",
                selected: true
            }
        ]
    }
    Example {
        id: applications
        x: 752
        y: 16
        caption: "Output · Applications expanded"
        menu.advancedExpanded: true
        menu.streamRows: [
            {
                id: 10,
                label: "Music player",
                node: {
                    ready: true,
                    audio: {
                        volume: 0.72,
                        muted: false
                    }
                }
            },
            {
                id: 11,
                label: "Browser",
                node: {
                    ready: true,
                    audio: {
                        volume: 0.30,
                        muted: false
                    }
                }
            }
        ]
    }
}
