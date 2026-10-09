pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    property var inhibited: null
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
            objectName: "idleHeader"
            width: parent.width
            title: "Keep awake"
            subtitle: root.inhibited === null ? "Status unavailable" : root.inhibited ? "On · idle lock and sleep disabled" : "Off · idle lock and sleep enabled"
            iconComponent: Component {
                IdleIcon {
                    animationsEnabled: root.animationsEnabled
                    inhibited: root.inhibited
                }
            }
        }
        PopupActionRow {
            cornerRadius: Style.popupInnerRadius * root.cornerScale
            animationsEnabled: root.animationsEnabled
            objectName: "idleToggle"
            width: parent.width
            text: root.busy ? "Changing…" : root.inhibited ? "Enable idle lock and sleep" : "Inhibit idle lock and sleep"
            enabled: !root.busy && root.inhibited !== null
            onClicked: root.toggleRequested()
        }
        SelectableLabel {
            objectName: "idleError"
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
