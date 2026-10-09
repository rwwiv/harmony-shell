import QtQuick
import QtQuick.Controls.Basic as Controls
import "components/PanelStyle.js" as Style

ControlsTile {
    id: root
    property bool powered: false
    modeEnabled: powered
    text: powered ? "On" : "Off"
    implicitWidth: Math.max(stateMetrics.advanceWidth("On"), stateMetrics.advanceWidth("Off")) + 2 * Style.innerInset
    implicitHeight: 36
    hoverEnabled: true
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: powered
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    FontMetrics {
        id: stateMetrics
        font: root.font
    }
    contentItem: Controls.Label {
        text: root.text
        font: root.font
        color: root.foregroundColor
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
}
