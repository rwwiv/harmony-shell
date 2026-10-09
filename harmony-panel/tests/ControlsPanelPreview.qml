pragma ComponentBehavior: Bound
import QtQuick
import "../assets/icons" as Icons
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
            throw new Error("Invalid preview palette");
        PopupStyle.palette = parsed.snapshot.appearance.popup;
        PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
        Icons.IconStyle.heavy = parsed.snapshot.appearance.heavy;
    }
    width: 1128
    height: Math.max(first.height, second.height, third.height) + 32
    color: "#151413"
    component Example: Column {
        id: example
        required property string caption
        property var recordingActive: false
        property bool dndOn: true
        property bool busy: false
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
            ControlsMenu {
                id: menu
                x: 16
                y: 16
                width: parent.width - 32
                animationsEnabled: false
                dndEnabled: example.dndOn
                inhibited: !example.dndOn
                recordingController: QtObject {
                    property var active: example.recordingActive
                    property var elapsedSeconds: 42
                    property bool stopBusy: example.busy
                    property string errorText: ""
                    function stop() {
                    }
                }
                captureController: QtObject {
                    property bool busy: example.busy
                }
                brightnessController: QtObject {
                    property bool mutationBusy: false
                    property var rows: [
                        {
                            id: "DP-1",
                            name: "DP-1 · Dell UltraSharp U2723QE",
                            supported: true,
                            available: true,
                            value: 66,
                            busy: false,
                            error: ""
                        },
                        {
                            id: "DP-2",
                            name: "DP-2 · Dell UltraSharp U2723QE",
                            supported: true,
                            available: example.recordingActive !== null,
                            value: 42,
                            busy: false,
                            error: ""
                        },
                        {
                            id: "HDMI-A-1",
                            name: "HDMI-A-1 · Studio projector",
                            supported: false,
                            available: false,
                            value: null,
                            busy: false,
                            error: ""
                        }
                    ]
                    function refresh() {
                    }
                    function setBrightness(id, percent) {
                    }
                }
                // Local artwork only; these records have no activation or menu handles.
                trayItems: [
                    {
                        id: "browser",
                        title: "Browser fixture",
                        icon: "file:///usr/share/icons/hicolor/scalable/apps/firefox.svg",
                        status: 0
                    },
                    {
                        id: "audio",
                        title: "Audio fixture",
                        icon: "file:///usr/share/icons/hicolor/scalable/apps/com.github.wwmm.easyeffects.svg",
                        status: 0
                    }
                ]
            }
        }
    }
    Example {
        id: first
        x: 16
        y: 16
        caption: "Modes · Capture · Named displays"
    }
    Example {
        id: second
        x: 384
        y: 16
        caption: "Confirmed recording · Stop only"
        recordingActive: true
        dndOn: false
    }
    Example {
        id: third
        x: 752
        y: 16
        caption: "Unknown recording · No start/stop"
        recordingActive: null
        busy: true
    }
}
