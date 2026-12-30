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
    property var adwaita: null
    property bool showSeparator: false
    property bool animationsEnabled: true
    property bool expanded: false
    readonly property bool current: controller?.available === true
    readonly property bool broken: Tunnels.needsAttention(tunnel, current)
    readonly property bool conflicted: Tunnels.conflicted(tunnel)
    readonly property bool pending: !!controller && controller.pending(tunnel.name)
    objectName: "tunnelRow_" + tunnel.name
    padding: 0
    implicitHeight: contentItem.implicitHeight

    contentItem: ColumnLayout {
        spacing: 0
        Rectangle {
            visible: !!root.adwaita && root.showSeparator
            Layout.fillWidth: true
            implicitHeight: 1
            color: root.adwaita?.separator ?? PopupStyle.popupEdge
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: root.adwaita ? Style.wirelessBoxedRowHeight : Style.popupDeviceHeight
            Layout.leftMargin: root.adwaita ? Style.wirelessRowInset : 0
            Layout.rightMargin: root.adwaita ? Style.wirelessEndIconInset : 0
            spacing: Style.spaceRelated
            Item {
                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: (root.adwaita ? Style.wirelessIconGap : Style.popupGlyphGutterGap) - Style.spaceRelated
                implicitWidth: Style.popupListReadingSize
                implicitHeight: Style.popupListReadingSize
                Rectangle {
                    objectName: "tunnelDot_" + root.tunnel.name
                    anchors.centerIn: parent
                    width: 5
                    height: width
                    radius: width / 2
                    readonly property bool hollow: !root.current || root.tunnel.state === "connecting"
                    readonly property color ink: root.broken ? root.adwaita?.error ?? PopupStyle.attention
                        : root.current && root.tunnel.state === "up" ? root.adwaita?.accent ?? PopupStyle.accentInk
                        : root.adwaita?.secondary ?? PopupStyle.secondary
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
                spacing: root.adwaita ? 3 : Style.spaceAttached
                SelectableLabel {
                    Layout.fillWidth: true
                    text: root.tunnel.name
                    textFormat: Text.PlainText
                    font.pixelSize: Style.popupListReadingSize
                    color: root.adwaita?.foreground ?? PopupStyle.foreground
                    font.weight: root.adwaita ? Font.DemiBold : Font.Normal
                    wrapMode: Text.NoWrap
                    activeFocusOnTab: false
                }
                Controls.Label {
                    objectName: "tunnelState_" + root.tunnel.name
                    Layout.fillWidth: true
                    text: !root.current ? qsTr("Unknown") : root.pending ? root.controller.shownValue(root.tunnel.name) ? qsTr("Starting…") : qsTr("Stopping…") : Tunnels.status(root.tunnel, root.current)
                    textFormat: Text.PlainText
                    font.pixelSize: Style.quietSize - 1
                    color: root.adwaita ? (root.broken ? root.adwaita.error : root.adwaita.secondary)
                        : PopupStyle.light ? PopupStyle.secondary : Qt.darker(PopupStyle.secondary, 1.15)
                    elide: Text.ElideRight
                }
                Controls.Label {
                    Layout.fillWidth: true
                    visible: root.current && root.conflicted
                    text: root.tunnel.state === "legacy" ? qsTr("Stop and disable the old tunnelctl unit to migrate.")
                        : qsTr("Stop the trial unit and disable it if enabled.")
                    font.pixelSize: Style.quietSize
                    color: root.adwaita?.secondary ?? PopupStyle.secondary
                    wrapMode: Text.Wrap
                }
            }
            PopupDetailCommand {
                adwaita: root.adwaita
                tier: root.adwaita ? "quiet" : "direct"
                ringInset: !!root.adwaita
                objectName: "tunnelRetry_" + root.tunnel.name
                readonly property var failedRequest: root.controller?.actionFailure?.request
                visible: root.current && !root.conflicted && (["failed", "dropped"].includes(root.tunnel.state)
                    || (root.tunnel.state === "stopped" && failedRequest?.operation === "up" && failedRequest?.name === root.tunnel.name))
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
                adwaita: root.adwaita
                objectName: "tunnelSwitch_" + root.tunnel.name
                size: "inline"
                visible: !root.conflicted
                animationsEnabled: root.animationsEnabled
                value: root.controller ? root.controller.shownValue(root.tunnel.name) : null
                pending: root.pending
                enabled: visible && root.current && root.controller?.writable === true
                Accessible.name: qsTr("Keep %1 enabled and restore at login").arg(root.tunnel.name)
                onClicked: root.controller.request(root.tunnel.name, !value)
            }
            Item {
                visible: !root.conflicted
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: Style.popupTrailingActionWidth
                implicitHeight: Style.popupTrailingActionWidth
                PopupIconButton {
                    id: disclosure
                    adwaita: root.adwaita
                    ringInset: !!root.adwaita
                    objectName: "tunnelDetails_" + root.tunnel.name
                    anchors.fill: parent
                    kind: "next"
                    tooltipSuppressed: true
                    name: (root.expanded ? qsTr("Hide details for %1") : qsTr("Show details for %1")).arg(root.tunnel.name)
                    Accessible.checkable: true
                    Accessible.checked: root.expanded
                    animationsEnabled: root.animationsEnabled
                    property real turn: root.adwaita ? (root.expanded ? -90 : 90) : (root.expanded ? 90 : 0)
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
            expanded: root.expanded && !root.conflicted
            animationsEnabled: root.animationsEnabled
            focusTarget: disclosure
            Layout.fillWidth: true
            Layout.leftMargin: Style.popupListReadingSize + (root.adwaita ? Style.wirelessRowInset + Style.wirelessIconGap : Style.popupGlyphGutterGap)
            Layout.rightMargin: Style.popupTrailingActionWidth + Style.spaceRelated
            spacing: Style.spaceRelated
            Item {
                width: parent.width
                height: Style.spaceAttached
            }
            PropertyRow {
                adwaita: root.adwaita
                width: parent.width
                horizontalPadding: 0
                label: qsTr("SSH host")
                value: root.tunnel.host
            }
            PropertyRow {
                adwaita: root.adwaita
                width: parent.width
                horizontalPadding: 0
                label: qsTr("Local")
                value: root.tunnel.local
                monospace: true
            }
            PropertyRow {
                adwaita: root.adwaita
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
                color: root.adwaita?.secondary ?? PopupStyle.secondary
                wrapMode: Text.Wrap
            }
            Controls.Label {
                width: parent.width
                visible: root.current && root.tunnel.retrying
                text: qsTr("Reconnecting automatically.")
                font.pixelSize: Style.quietSize
                color: root.adwaita?.secondary ?? PopupStyle.secondary
                wrapMode: Text.Wrap
            }
            Controls.Label {
                width: parent.width
                visible: root.current && !!root.tunnel.lastFailure
                text: {
                    const failure = root.tunnel.lastFailure;
                    if (!failure)
                        return "";
                    const date = new Date(failure.at * 1000);
                    const time = root.adwaita ? date.toLocaleString(Qt.locale(), Locale.ShortFormat) : date.toLocaleString();
                    return qsTr("Last failure · %1\n%2").arg(time).arg(failure.message);
                }
                textFormat: Text.PlainText
                font.pixelSize: Style.quietSize
                color: root.broken ? root.adwaita?.error ?? PopupStyle.error : root.adwaita?.secondary ?? PopupStyle.secondary
                wrapMode: Text.Wrap
            }
            Item {
                width: parent.width
                height: root.adwaita ? 6 : 0
            }
        }
    }
}
