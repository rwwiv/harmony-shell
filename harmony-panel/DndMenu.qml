pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    property var dndEnabled: null
    property bool busy: false
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property string errorText: ""
    signal toggleRequested
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0
    function reset() {
        root.forceActiveFocus();
    }
    contentItem: Column {
        id: contents
        spacing: Style.popupGroupSpacing
        CompactPopupTitle {
            objectName: "dndHeader"
            width: parent.width
            title: "Do Not Disturb"
            subtitle: root.dndEnabled === null ? "Status unavailable" : root.dndEnabled ? "On · notifications hidden" : "Off · notifications shown"
            iconComponent: Component {
                DndIcon {
                    animationsEnabled: root.animationsEnabled
                    dndEnabled: root.dndEnabled
                }
            }
        }
        PopupActionRow {
            cornerRadius: Style.popupInnerRadius * root.cornerScale
            animationsEnabled: root.animationsEnabled
            objectName: "dndToggle"
            width: parent.width
            text: root.busy ? "Changing…" : root.dndEnabled ? "Turn off Do Not Disturb" : "Turn on Do Not Disturb"
            enabled: !root.busy && root.dndEnabled !== null
            onClicked: root.toggleRequested()
        }
        SelectableLabel {
            objectName: "dndError"
            width: parent.width
            visible: !!text
            text: root.errorText
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: Style.foreground
            wrapMode: Text.Wrap
        }
    }
}
