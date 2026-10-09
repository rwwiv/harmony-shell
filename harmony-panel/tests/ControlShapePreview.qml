import QtQuick
import "../assets/icons" as Icons
import QtQuick.Controls.Basic
import ".." as Panel
import "../components"
import "../components/PanelStyle.js" as Style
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
    width: 392
    height: examples.implicitHeight + 32
    color: "#151413"
    Column {
        id: examples
        x: 16
        y: 16
        width: 360
        spacing: 12
        Label {
            text: `${Style.popupThumbWidth} × ${Style.popupThumbHeight}px thumbs · ${Style.popupSliderTrackHeight}px slider track`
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
            Panel.AudioMenu {
                id: menu
                x: 16
                y: 16
                width: parent.width - 32
                available: true
                animationsEnabled: false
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
        Label {
            text: "Switch references · synthetic states"
            color: "#aaaaaa"
            font.pixelSize: 13
        }
        Row {
            spacing: 12
            PopupSwitch {
                value: false
                Accessible.name: "Switch preview, off"
            }
            PopupSwitch {
                value: true
                Accessible.name: "Switch preview, on"
            }
        }
    }
}
