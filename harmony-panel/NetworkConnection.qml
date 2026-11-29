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
    // Overrides the status line under the connection's name.
    property string statusText: ""
    property bool expanded: false
    readonly property var reading: current ? connection : ({})
    readonly property bool wifi: connection.kind === "wifi"
    readonly property string addresses: !current ? qsTr("Unknown") : connection.ipv4 && connection.ipv4.length ? connection.ipv4.join(", ") : qsTr("No IPv4")
    readonly property string name: wifi ? connection.ssid || qsTr("Unknown SSID") : connection.kind === "ethernet" ? connection.multiple ? connection.interface || qsTr("Wired") : qsTr("Wired") : connection.interface || ""
    readonly property string summaryStatus: statusText || (!current ? qsTr("Unknown") : [qsTr("Connected"), primaryLabel, !wifi && connection.kind === "ethernet" ? shortSpeed(reading.linkSpeedMbps) : ""].filter(Boolean).join(" · "))
    readonly property alias disclosure: disclosure
    function speed(value) {
        return Number.isFinite(value) && value > 0 ? value + " Mb/s" : qsTr("Unknown");
    }
    function shortSpeed(value) {
        if (!Number.isFinite(value) || value <= 0)
            return "";
        return value >= 1000 && value % 1000 === 0 ? value / 1000 + " Gb/s" : value + " Mb/s";
    }
    function frequency(value) {
        return Number.isFinite(value) && value > 0 ? (value / 1000).toFixed(3).replace(/0+$/, "").replace(/\.$/, "") + " GHz" : qsTr("Unknown");
    }
    onCurrentChanged: if (!current)
        expanded = false
    padding: 0
    implicitHeight: contentItem.implicitHeight
    component Detail: PropertyRow {
        width: parent ? parent.width : 0
        horizontalPadding: 0
    }
    contentItem: ColumnLayout {
        spacing: 0
        RowLayout {
            visible: root.showHeading
            Layout.fillWidth: true
            Layout.minimumHeight: Style.popupTrailingActionWidth
            spacing: Style.spaceRelated
            Label {
                objectName: "connectionHeading"
                text: root.wifi ? qsTr("Wi-Fi") : root.connection.kind === "ethernet" ? qsTr("Ethernet") : root.connection.interface || ""
                color: PopupStyle.foreground
                font.pixelSize: Style.groupHeadingSize
                font.weight: Font.DemiBold
            }
            Item {
                Layout.fillWidth: true
            }
        }
        RowLayout {
            objectName: "connectionSummary"
            Layout.fillWidth: true
            Layout.minimumHeight: Style.popupDeviceHeight
            spacing: Style.spaceRelated
            Item {
                objectName: "connectionGlyph"
                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: Style.popupGlyphGutterGap - Style.spaceRelated
                implicitWidth: Style.popupListReadingSize
                implicitHeight: Style.popupListReadingSize
                NetworkIcon {
                    anchors.centerIn: parent
                    scale: 0.943
                    color: root.current ? PopupStyle.activeBackground : PopupStyle.secondary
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
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 0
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
                    color: PopupStyle.secondary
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
                    id: disclosure
                    objectName: "connectionDetailsToggle"
                    anchors.fill: parent
                    visible: root.current
                    kind: "next"
                    name: root.expanded ? qsTr("Hide details for %1").arg(root.name) : qsTr("Show details for %1").arg(root.name)
                    tooltipSuppressed: true
                    Accessible.checkable: true
                    Accessible.checked: root.expanded
                    animationsEnabled: root.animationsEnabled
                    // The caret turns with the section's disclosure motion.
                    property real turn: root.expanded ? 90 : 0
                    Behavior on turn {
                        enabled: root.animationsEnabled
                        onEnabledChanged: if (!enabled) {
                            disclosureTurn.complete();
                            disclosure.turn = Qt.binding(() => root.expanded ? 90 : 0);
                        }
                        NumberAnimation {
                            id: disclosureTurn
                            duration: Style.disclosureMotionDuration
                            easing.type: Easing.InOutCubic
                        }
                    }
                    label.rotation: turn
                    onClicked: root.expanded = !root.expanded
                }
            }
        }
        Label {
            objectName: "disconnectFeedback"
            Layout.fillWidth: true
            Layout.leftMargin: Style.popupListReadingSize + Style.popupGlyphGutterGap
            visible: text.length > 0
            text: root.summaryError
            color: PopupStyle.error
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
            Layout.leftMargin: Style.popupListReadingSize + Style.popupGlyphGutterGap
            Layout.rightMargin: Style.popupTrailingActionWidth + Style.spaceRelated
            spacing: Style.spaceRelated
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
            Item {
                width: parent.width
                height: 0
            }
        }
    }
}
