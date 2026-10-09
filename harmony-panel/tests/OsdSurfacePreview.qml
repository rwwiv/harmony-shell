pragma ComponentBehavior: Bound
import QtQuick
import "../assets/icons" as Icons
import QtQuick.Controls.Basic
import ".." as Panel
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
    width: 704
    height: examples.implicitHeight + 32
    color: "#151413"
    Column {
        id: examples
        x: 16
        y: 16
        width: parent.width - 32
        spacing: 12
        Label {
            text: "OSD edge · synthetic backdrops, no compositor blur"
            color: "#e0e0e0"
            font.pixelSize: 15
        }
        Row {
            spacing: 16
            Repeater {
                model: ["Dark backdrop", "Light backdrop"]
                Label {
                    required property string modelData
                    width: 328
                    text: modelData
                    color: "#aaaaaa"
                    font.pixelSize: 13
                }
            }
        }
        Repeater {
            model: [
                {
                    label: "Launcher edge · 1px at 10%",
                    borderWidth: 1
                },
                {
                    label: "Comparison · no outline",
                    borderWidth: 0
                }
            ]
            Column {
                id: sample
                required property var modelData
                spacing: 6
                Label {
                    text: `${sample.modelData.label} · ${Math.round(PopupStyle.osdSurface.a * 100)}% fill`
                    color: "#aaaaaa"
                    font.pixelSize: 13
                }
                Row {
                    spacing: 16
                    Repeater {
                        model: ["#242a30", "#c9c6c0"]
                        Rectangle {
                            required property string modelData
                            width: 328
                            height: 68
                            color: modelData
                            Panel.OsdView {
                                x: 14
                                y: 12
                                sizeScale: 1
                                border.width: sample.modelData.borderWidth
                                snapshot: ({
                                        kind: "output",
                                        level: 0.65,
                                        muted: false,
                                        text: ""
                                    })
                            }
                        }
                    }
                }
            }
        }
    }
}
