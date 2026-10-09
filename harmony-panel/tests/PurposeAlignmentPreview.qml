pragma ComponentBehavior: Bound
import QtQuick
import ".."
import "../components"

Rectangle {
    id: root
    width: 1492
    height: 800
    color: "#151413"
    Row {
        x: 12
        y: 40
        spacing: 12
        PanelPopupFrame {
            width: 360
            animationsEnabled: false
            contentComponent: DndMenu {
                dndEnabled: true
            }
        }
        PanelPopupFrame {
            width: 360
            animationsEnabled: false
            contentComponent: IdleMenu {
                inhibited: false
            }
        }
        PanelPopupFrame {
            width: 360
            animationsEnabled: false
            contentComponent: ReminderMenu {
                controller: QtObject {
                    property bool busy: false
                    property string errorText: ""
                    property string successText: ""
                    function activate() {
                    }
                }
            }
        }
        Item {
            width: 360
            height: capture.implicitHeight
            PopupSurface {
                anchors.fill: parent
            }
            CaptureView {
                id: capture
                width: parent.width
                animationsEnabled: false
            }
        }
    }
    PanelPopupFrame {
        x: 12
        y: 420
        width: 360
        animationsEnabled: false
        contentComponent: TrayMenu {
            sourceEnabled: true
            selectedItem: QtObject {
                property string title: "Synthetic application"
                property string icon: ""
                property bool hasMenu: true
                property var menu: null
            }
            menuSourceComponent: Item {
                property var menu: null
                property int depth: 0
                property string heading: ""
                property var entries: [
                    {
                        text: "Open application",
                        enabled: true,
                        buttonType: 0,
                        isSeparator: false,
                        hasChildren: false,
                        icon: "",
                        checkState: Qt.Unchecked,
                        triggered: function () {}
                    },
                    {
                        text: "Show notifications",
                        enabled: true,
                        buttonType: 1,
                        isSeparator: false,
                        hasChildren: false,
                        icon: "",
                        checkState: Qt.Checked,
                        triggered: function () {}
                    }
                ]
            }
        }
    }
}
