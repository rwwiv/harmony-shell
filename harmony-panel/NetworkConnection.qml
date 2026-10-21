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
        spacing: Style.popupSectionSpacing
        RowLayout {
            visible: root.showHeading
            Layout.fillWidth: true
            spacing: 8
            Label {
                objectName: "connectionHeading"
                text: root.wifi ? qsTr("Wi-Fi") : qsTr("Ethernet")
                color: PopupStyle.foreground
                font.pixelSize: Style.primarySize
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
        ColumnLayout {
            visible: root.wifi
            Layout.fillWidth: true
            spacing: 4
            SelectableLabel {
                objectName: "connectionSummaryText"
                Layout.fillWidth: true
                text: !root.current ? qsTr("Unknown") : root.connection.ssid || qsTr("Unknown SSID")
                font.pixelSize: Style.primarySize
                font.weight: Font.Normal
                activeFocusOnTab: false
                persistentSelection: true
            }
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
                visible: !root.wifi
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
