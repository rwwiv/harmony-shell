//@ pragma IgnoreSystemSettings
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "harmony-panel" as Panel
import "harmony-panel/components"
import "harmony-panel/components/PanelStyle.js" as Style

// Source-only preview. No tunnel controller, listener or writable backend.
ShellRoot {
    FloatingWindow {
        title: "Harmony · scroll focus preview"
        implicitWidth: Style.popupWidth + 48
        implicitHeight: 540
        minimumSize: Qt.size(Style.popupWidth + 32, 300)
        color: PopupStyle.popupSurface
        visible: true
        onClosed: Qt.quit()

        Item {
            id: host
            anchors.fill: parent

            Text {
                id: status
                anchors.top: parent.top
                anchors.topMargin: 12
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Keyboard focus: " + (frame.focusedItem?.Accessible.name || "none")
                textFormat: Text.PlainText
                color: PopupStyle.foreground
                font.pixelSize: Style.popupFieldTextSize
            }

            PanelPopupFrame {
                id: frame
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: status.bottom
                anchors.topMargin: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 16
                width: Style.popupWidth
                popupHost: host
                focusFollowsPointer: true
                contentComponent: Column {
                    id: content
                    property Item popupHost: null
                    readonly property Item dropdownSurface: form.dropdownSurface
                    spacing: Style.spaceRelated

                    // Match TunnelsMenu's forwarding, even when the list is closed.
                    function closeDropdown() {
                        form.closeDropdown();
                    }

                    Panel.TunnelsAdd {
                        id: form
                        width: parent.width
                        popupHost: content.popupHost
                        onCanceled: reset()
                    }

                    Repeater {
                        model: 100
                        Text {
                            required property int index
                            width: content.width
                            height: 40
                            verticalAlignment: Text.AlignVCenter
                            text: "Scroll row " + (index + 1) + " / 100"
                            color: PopupStyle.secondary
                            font.pixelSize: Style.popupFieldTextSize
                        }
                    }
                }
            }
        }
    }
}
