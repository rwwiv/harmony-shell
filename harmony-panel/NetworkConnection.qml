pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style
import "Network.js" as Network

Control {
    id: root
    property var adwaita: null
    required property var connection
    property string primaryLabel: ""
    property bool animationsEnabled: true
    property bool current: true
    property Component summaryAction: null
    property Component detailsControl: null
    property string summaryError: ""
    // Overrides the status line under the connection's name.
    property string statusText: ""
    property bool expanded: false
    property bool showSeparator: false
    readonly property int textInset: Style.wirelessRowInset + Style.popupListReadingSize + Style.wirelessIconGap
    readonly property var reading: current ? connection : ({})
    readonly property bool wifi: connection.kind === "wifi"
    readonly property string addresses: !current ? qsTr("Unknown") : connection.ipv4 && connection.ipv4.length ? connection.ipv4.join(", ") : qsTr("No IPv4")
    readonly property string name: {
        if (wifi)
            return connection.ssid || qsTr("Unknown SSID");
        if (connection.kind === "ethernet")
            return connection.multiple ? qsTr("Ethernet · %1").arg(connection.interface) : qsTr("Ethernet");
        return connection.interface || "";
    }
    readonly property string summaryStatus: {
        if (statusText || !current)
            return statusText || qsTr("Unknown");
        const state = primaryLabel || qsTr("Connected");
        if (wifi)
            return primaryLabel ? qsTr("Wi-Fi · %1").arg(state) : state;
        const rate = connection.kind === "ethernet" ? shortSpeed(reading.linkSpeedMbps) : "";
        return rate ? qsTr("%1 · %2").arg(state).arg(rate) : state;
    }
    readonly property alias disclosure: disclosure
    function speed(value) {
        return Number.isFinite(value) && value > 0 ? value + " Mb/s" : qsTr("Unknown");
    }
    function shortSpeed(value) {
        if (!Number.isFinite(value) || value <= 0)
            return "";
        return value >= 1000 && value % 1000 === 0 ? value / 1000 + " Gb/s" : value + " Mb/s";
    }
    onCurrentChanged: if (!current)
        expanded = false
    padding: 0
    implicitHeight: contentItem.implicitHeight
    component Detail: PropertyRow {
        adwaita: root.adwaita
        width: parent ? parent.width : 0
        horizontalPadding: 0
    }
    contentItem: ColumnLayout {
        spacing: 0
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            visible: root.showSeparator
            color: root.adwaita?.separator ?? PopupStyle.popupEdge
        }
        RowLayout {
            objectName: "connectionSummary"
            Layout.fillWidth: true
            Layout.leftMargin: Style.wirelessRowInset
            Layout.rightMargin: Style.wirelessActionInset
            Layout.minimumHeight: Math.max(Style.wirelessBoxedRowHeight, identityBlock.implicitHeight + 2 * Style.wirelessHeadingGap)
            spacing: Style.wirelessActionGap
            Item {
                objectName: "connectionGlyph"
                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: Style.wirelessIconGap - Style.wirelessActionGap
                implicitWidth: Style.popupListReadingSize
                implicitHeight: Style.popupListReadingSize
                NetworkIcon {
                    anchors.centerIn: parent
                    scale: 0.943
                    color: root.current ? root.adwaita?.accent ?? PopupStyle.accentInk : root.adwaita?.secondary ?? PopupStyle.secondary
                    networkState: ({
                            available: true,
                            connected: true,
                            kind: root.connection.kind || "wifi",
                            signal: root.wifi && Number.isFinite(root.reading.signal) ? root.reading.signal : null
                        })
                    Accessible.ignored: true
                }
            }
            ColumnLayout {
                id: identityBlock
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: Style.wirelessTitleGap
                NetworkNameScroll {
                    id: nameScroll
                    objectName: "connectionNameScroll"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: root.name
                    label: summaryName
                    focusTarget: root
                    animationsEnabled: root.animationsEnabled
                    // Selection/copy keeps stationary text under the pointer.
                    selecting: summaryName.activeFocus || summaryName.selectedText.length > 0
                    SelectableLabel {
                        color: root.adwaita?.foreground ?? PopupStyle.foreground
                        id: summaryName
                        objectName: "connectionSummaryText"
                        // TextArea clips its own text, so expose the entire line before moving it.
                        width: parent.width + (nameScroll.scrolling ? nameScroll.overflow : 0)
                        x: -nameScroll.offset
                        text: nameScroll.singleLineText
                        Accessible.name: root.name
                        wrapMode: TextEdit.NoWrap
                        font.pixelSize: Style.contentSize
                        font.weight: Font.Normal
                        activeFocusOnTab: false
                        persistentSelection: true
                    }
                }
                Label {
                    objectName: "connectionStatus"
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.summaryStatus
                    color: root.adwaita?.secondary ?? PopupStyle.secondary
                    font.pixelSize: Style.quietSize
                    elide: Text.ElideRight
                }
            }
            Loader {
                Layout.alignment: Qt.AlignVCenter
                visible: root.summaryAction !== null
                sourceComponent: root.summaryAction
            }
            Item {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: Style.popupTrailingActionWidth
                implicitHeight: Style.popupTrailingActionWidth
                PopupIconButton {
                    adwaita: root.adwaita
                    id: disclosure
                    objectName: "connectionDetailsToggle"
                    x: Style.wirelessActionInset - Style.wirelessEndIconInset
                    width: parent.width
                    height: parent.height
                    visible: root.current
                    iconComponent: Component {
                        UtilityIcon {
                            objectName: "disclosureChevron"
                            kind: root.expanded ? "up" : "down"
                            color: disclosure.textColor
                        }
                    }
                    name: root.expanded ? qsTr("Hide details for %1").arg(root.name) : qsTr("Show details for %1").arg(root.name)
                    tooltipSuppressed: true
                    Accessible.checkable: true
                    Accessible.checked: root.expanded
                    animationsEnabled: root.animationsEnabled
                    onClicked: root.expanded = !root.expanded
                }
            }
        }
        Label {
            objectName: "disconnectFeedback"
            Layout.fillWidth: true
            Layout.leftMargin: root.textInset
            Layout.rightMargin: Style.wirelessActionInset
            visible: text.length > 0
            text: root.summaryError
            color: root.adwaita?.error ?? PopupStyle.error
            font.pixelSize: Style.quietSize
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
        ExpandingSection {
            objectName: "connectionDetails"
            expanded: root.current && root.expanded
            animationsEnabled: root.animationsEnabled
            focusTarget: disclosure
            Layout.fillWidth: true
            Layout.leftMargin: root.textInset
            Layout.rightMargin: Style.wirelessActionInset
            spacing: Style.wirelessHeadingGap
            // Room inside the clipped section, so the gaps collapse with it.
            Item {
                width: parent.width
                height: Style.spaceAttached
            }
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
            Repeater {
                model: root.wifi ? Network.radioRows(root.reading.frequencyMHz) : []
                delegate: Detail {
                    required property var modelData
                    label: modelData.label
                    value: modelData.value
                }
            }
            Detail {
                visible: root.wifi && Number.isFinite(root.reading.linkSpeedMbps) && root.reading.linkSpeedMbps > 0
                label: qsTr("Link rate")
                value: root.speed(root.reading.linkSpeedMbps)
            }
            Loader {
                width: parent.width
                active: root.current && root.expanded && root.detailsControl !== null
                visible: active
                sourceComponent: root.detailsControl
            }
            Item {
                width: parent.width
                height: root.adwaita ? Style.wirelessHeadingGap : 0
            }
        }
    }
}
