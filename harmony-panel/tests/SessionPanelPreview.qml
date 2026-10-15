pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import ".."
import "../components"
import "../Settings.js" as Settings
import "../components/ActionCatalogue.js" as Catalogue

Rectangle {
    id: preview
    required property string settingsJson
    width: 752
    height: 360
    color: "#292929"
    Component.onCompleted: {
        const parsed = Settings.parse(settingsJson);
        if (parsed.error)
            throw new Error("Invalid preview palette");
        PopupStyle.palette = parsed.snapshot.appearance.popup;
        PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
    }
    QtObject {
        id: fake
        property bool busy: false
        property bool checking: false
        property string errorText: ""
        readonly property var context: ({
                commands: {
                    "system-lock": true,
                    "systemctl": true,
                    "system-logout": true,
                    "system-reboot": true,
                    "system-shutdown": true
                },
                features: {
                    suspend: true
                }
            })
        readonly property var rows: Catalogue.all().filter(row => row.category === "Session").map(row => Catalogue.describe(row.id, context))
        function refresh() {
        }
        function activate(id, confirmed) {
            return false;
        }
    }
    component Example: Column {
        id: example
        required property string caption
        property string pending: ""
        width: 360
        spacing: 12
        Label {
            text: example.caption
            color: PopupStyle.foreground
            font.pixelSize: 15
        }
        SessionFrame {
            width: parent.width
            contentComponent: SessionMenu {
                id: menu
                controller: fake
                animationsEnabled: false
                Component.onCompleted: {
                    if (example.pending)
                        choose(fake.rows.find(row => row.id === example.pending), Qt.TabFocusReason);
                }
                Timer {
                    interval: 100
                    running: !!example.pending
                    onTriggered: menu.choose(fake.rows.find(row => row.id === example.pending), Qt.TabFocusReason)
                }
            }
        }
    }
    Example {
        x: 16
        y: 16
        caption: "Session · headerless commands"
    }
    Example {
        x: 384
        y: 16
        caption: "Confirmation · safe Cancel focus"
        pending: "session.shutdown"
    }
}
