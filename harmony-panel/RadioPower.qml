pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style

// Power is a prerequisite when off, a quiet action after the inventory when on.
RowLayout {
    id: root
    property var adwaita: null
    required property string radio
    required property bool powered
    required property bool shownPower
    required property bool pending
    required property bool animationsEnabled
    property string adapterName: ""
    readonly property alias action: command
    signal requested(bool keyboard)

    spacing: Style.spaceRelated
    Controls.Label {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !root.powered || root.pending
        text: root.pending ? (root.shownPower ? qsTr("Turning %1 on…") : qsTr("Turning %1 off…")).arg(root.radio) : qsTr("%1 is off").arg(root.radio)
        color: root.adwaita?.foreground ?? PopupStyle.foreground
        font.pixelSize: Style.primarySize
        wrapMode: Text.Wrap
    }
    PopupCommand {
        adwaita: root.adwaita
        id: command
        Layout.leftMargin: quiet && !root.pending ? -leftPadding : 0
        // The reversal command can be longer than the direct button minimum.
        Layout.preferredWidth: Math.max(quiet ? 0 : implicitWidth, Math.ceil(reservedLabelWidth) + leftPadding + rightPadding)
        tier: root.powered ? "quiet" : "direct"
        text: root.shownPower ? qsTr("Turn off %1").arg(root.radio) : qsTr("Turn on")
        Accessible.name: root.shownPower ? text : qsTr("Turn on %1").arg(root.radio)
        Accessible.description: root.adapterName
        leftPadding: quiet ? Style.spaceRelated : Style.popupDetailInset
        rightPadding: leftPadding
        paintInsetX: 0
        minimumTargetHeight: Style.popupDetailTargetHeight
        paintVerticalInset: (Style.popupDetailTargetHeight - Style.popupDetailPaintHeight) / 2
        paintRadius: quiet ? Style.popupInnerRadius : Style.popupDetailRadius
        font.pixelSize: Style.quietSize
        pending: root.pending
        refusesWhilePending: false
        animationsEnabled: root.animationsEnabled
        onClicked: root.requested(visualFocus)
    }
    Item {
        visible: root.powered && !root.pending
        Layout.fillWidth: true
    }
}
