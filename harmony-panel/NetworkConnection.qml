pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style

Control {
    id: root
    required property var connection
    property string primaryLabel: ""
    property bool animationsEnabled: true
    property bool showHeading: true
    property bool current: true
    property Component summaryAction: null
    property string summaryError: ""
    readonly property var reading: current ? connection : ({})
    readonly property bool wifi: connection.kind === "wifi"
    readonly property string addresses: !current ? qsTr("Unknown") : connection.ipv4 && connection.ipv4.length ? connection.ipv4.join(", ") : qsTr("No IPv4")
    function speed(value) {
        return Number.isFinite(value) && value > 0 ? value + " Mb/s" : qsTr("Unknown");
    }
    function frequency(value) {
        return Number.isFinite(value) && value > 0 ? (value / 1000).toFixed(3).replace(/0+$/, "").replace(/\.$/, "") + " GHz" : qsTr("Unknown");
    }
    padding: 0
    implicitHeight: contentItem.implicitHeight
    component Detail: PropertyRow {
        Layout.fillWidth: true
        horizontalPadding: 0
    }
    contentItem: ColumnLayout {
        spacing: Style.spaceRelated
        RowLayout {
            visible: root.showHeading
            Layout.fillWidth: true
            Layout.minimumHeight: Style.popupTrailingActionWidth
            spacing: Style.spaceRelated
            Label {
                objectName: "connectionHeading"
                text: root.wifi ? qsTr("Wi-Fi") : root.connection.kind === "ethernet" ? qsTr("Ethernet") + (root.connection.multiple ? " · " + root.connection.interface : "") : root.connection.interface || ""
                color: PopupStyle.foreground
                font.pixelSize: Style.groupHeadingSize
                font.weight: Font.DemiBold
            }
            Label {
                objectName: "primaryBadge"
                visible: text.length > 0
                text: root.current ? root.primaryLabel : ""
                color: PopupStyle.secondary
                font.pixelSize: Style.secondarySize
            }
            Item {
                Layout.fillWidth: true
            }
        }
        RowLayout {
            visible: root.wifi
            Layout.fillWidth: true
            spacing: Style.spaceRelated
            SelectableLabel {
                objectName: "connectionSummaryText"
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: root.summaryAction ? Math.max(0, (Style.popupTrailingActionWidth - contentHeight / Math.max(1, lineCount)) / 2) : 0
                text: root.connection.ssid || qsTr("Unknown SSID")
                font.pixelSize: Style.primarySize
                font.weight: Font.Normal
                activeFocusOnTab: false
                persistentSelection: true
            }
            Loader {
                Layout.alignment: Qt.AlignTop
                visible: root.summaryAction !== null
                sourceComponent: root.summaryAction
            }
        }
        Label {
            objectName: "disconnectFeedback"
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.summaryError
            Layout.topMargin: -Style.spaceAttached
            color: PopupStyle.error
            font.pixelSize: Style.quietSize
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
        Label {
            objectName: "connectionStatus"
            visible: !root.wifi && !root.current
            text: qsTr("Unknown")
            color: PopupStyle.secondary
            font.pixelSize: Style.secondarySize
        }
        ColumnLayout {
            visible: root.current
            Layout.fillWidth: true
            spacing: Style.spaceAttached
            Detail {
                label: qsTr("IPv4")
                value: root.addresses
            }
            Detail {
                visible: !root.wifi && root.connection.kind === "ethernet"
                label: qsTr("Link speed")
                value: root.speed(root.reading.linkSpeedMbps)
            }
            Detail {
                visible: root.wifi
                label: qsTr("Signal")
                value: Number.isFinite(root.reading.signal) ? Math.round(root.reading.signal) + "%" : qsTr("Unknown")
            }
            Detail {
                visible: root.wifi
                label: qsTr("Frequency")
                value: root.frequency(root.reading.frequencyMHz)
            }
            Detail {
                visible: root.wifi
                label: qsTr("Tx link rate")
                value: root.speed(root.reading.txBitrateMbps)
            }
            Detail {
                visible: root.wifi
                label: qsTr("Rx link rate")
                value: root.speed(root.reading.rxBitrateMbps)
            }
        }
    }
}
