pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style
import "Tunnels.js" as Tunnels

Controls.Control {
    id: root
    required property var tunnel
    property var controller: null
    property bool animationsEnabled: true
    property bool expanded: false
    readonly property bool current: controller?.available === true
    readonly property bool broken: Tunnels.needsAttention(tunnel, current)
    readonly property bool pending: !!controller && controller.pending(tunnel.name)
    objectName: "tunnelRow_" + tunnel.name
    padding: 0
    implicitHeight: contentItem.implicitHeight

    contentItem: ColumnLayout {
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: Style.popupDeviceHeight
            spacing: Style.spaceRelated
            Item {
                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: Style.popupGlyphGutterGap - Style.spaceRelated
                implicitWidth: Style.popupListReadingSize
                implicitHeight: Style.popupListReadingSize
                Rectangle {
                    objectName: "tunnelDot_" + root.tunnel.name
                    anchors.centerIn: parent
                    width: 5
                    height: width
                    radius: width / 2
                    readonly property bool hollow: !root.current || root.tunnel.state === "connecting"
                    readonly property color ink: root.broken ? PopupStyle.attention : root.current && root.tunnel.state === "up" ? PopupStyle.activeBackground : PopupStyle.secondary
                    color: hollow ? "transparent" : ink
                    border.width: hollow ? 1 : 0
                    border.color: ink
                    Accessible.ignored: true
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: Style.spaceAttached
                SelectableLabel {
                    Layout.fillWidth: true
                    text: root.tunnel.name
                    textFormat: Text.PlainText
                    font.pixelSize: Style.popupListReadingSize
                    color: PopupStyle.foreground
                    wrapMode: Text.NoWrap
                    activeFocusOnTab: false
                }
                Controls.Label {
                    objectName: "tunnelState_" + root.tunnel.name
                    Layout.fillWidth: true
                    text: !root.current ? qsTr("Unknown") : root.pending ? root.controller.shownValue(root.tunnel.name) ? qsTr("Starting…") : qsTr("Stopping…") : Tunnels.status(root.tunnel, root.current)
                    textFormat: Text.PlainText
                    font.pixelSize: Style.quietSize - 1
                    color: PopupStyle.light ? PopupStyle.secondary : Qt.darker(PopupStyle.secondary, 1.15)
                    elide: Text.ElideRight
                }
            }
            PopupDetailCommand {
                objectName: "tunnelRetry_" + root.tunnel.name
                visible: root.broken && ["failed", "dropped"].includes(root.tunnel.state)
                enabled: root.controller?.writable === true
                animationsEnabled: root.animationsEnabled
                text: qsTr("Retry")
                Accessible.name: qsTr("Retry %1").arg(root.tunnel.name)
                minimumTargetHeight: Style.popupDetailTargetHeight
                paintVerticalInset: (Style.popupDetailTargetHeight - Style.popupDetailPaintHeight) / 2
                paintRadius: Style.popupDetailRadius
                onClicked: root.controller.request(root.tunnel.name, true)
            }
            PopupSwitch {
                objectName: "tunnelSwitch_" + root.tunnel.name
                size: "inline"
                animationsEnabled: root.animationsEnabled
                value: root.controller ? root.controller.shownValue(root.tunnel.name) : null
                pending: root.pending
                enabled: root.current && root.controller?.writable === true
                Accessible.name: qsTr("Keep %1 enabled and restore at login").arg(root.tunnel.name)
                onClicked: root.controller.request(root.tunnel.name, !value)
            }
            Item {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: Style.popupTrailingActionWidth
                implicitHeight: Style.popupTrailingActionWidth
                PopupIconButton {
                    id: disclosure
                    objectName: "tunnelDetails_" + root.tunnel.name
                    anchors.fill: parent
                    kind: "next"
                    tooltipSuppressed: true
                    name: (root.expanded ? qsTr("Hide details for %1") : qsTr("Show details for %1")).arg(root.tunnel.name)
                    Accessible.checkable: true
                    Accessible.checked: root.expanded
                    animationsEnabled: root.animationsEnabled
                    property real turn: root.expanded ? 90 : 0
                    Behavior on turn {
                        enabled: root.animationsEnabled
                        NumberAnimation {
                            duration: Style.disclosureMotionDuration
                            easing.type: Easing.InOutCubic
                        }
                    }
                    label.rotation: turn
                    onClicked: root.expanded = !root.expanded
                }
            }
        }
        ExpandingSection {
            expanded: root.expanded
            animationsEnabled: root.animationsEnabled
            focusTarget: disclosure
            Layout.fillWidth: true
            Layout.leftMargin: Style.popupListReadingSize + Style.popupGlyphGutterGap
            Layout.rightMargin: Style.popupTrailingActionWidth + Style.spaceRelated
            spacing: Style.spaceRelated
            Item {
                width: parent.width
                height: Style.spaceAttached
            }
            PropertyRow {
                width: parent.width
                horizontalPadding: 0
                label: qsTr("SSH host")
                value: root.tunnel.host
            }
            PropertyRow {
                width: parent.width
                horizontalPadding: 0
                label: qsTr("Local")
                value: root.tunnel.local
                monospace: true
            }
            PropertyRow {
                width: parent.width
                horizontalPadding: 0
                label: qsTr("Remote")
                value: root.tunnel.remote
                monospace: true
            }
            Controls.Label {
                width: parent.width
                text: root.tunnel.direction === "remote" ? qsTr("Forwarded from remote to local.") : qsTr("Forwarded from local to remote.")
                font.pixelSize: Style.quietSize
                color: PopupStyle.secondary
                wrapMode: Text.Wrap
            }
            Controls.Label {
                width: parent.width
                visible: root.current && root.tunnel.retryAt !== null
                text: qsTr("Automatic reconnect is enabled.")
                font.pixelSize: Style.quietSize
                color: PopupStyle.secondary
                wrapMode: Text.Wrap
            }
            Controls.Label {
                width: parent.width
                visible: !!root.tunnel.lastFailure
                text: root.tunnel.lastFailure ? qsTr("Last failure · %1\n%2").arg(new Date(root.tunnel.lastFailure.at * 1000).toLocaleString()).arg(root.tunnel.lastFailure.message) : ""
                textFormat: Text.PlainText
                font.pixelSize: Style.quietSize
                color: root.broken ? PopupStyle.error : PopupStyle.secondary
                wrapMode: Text.Wrap
            }
            Item {
                width: parent.width
                height: 0
            }
        }
    }
}
