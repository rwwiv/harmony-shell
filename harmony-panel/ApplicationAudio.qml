pragma ComponentBehavior: Bound

import QtQuick
import "components"
import "components/PanelStyle.js" as Style
import QtQuick.Controls.Basic
import QtQuick.Layouts

Column {
    id: root
    property bool animationsEnabled: true
    property bool framed: true
    property real cornerScale: PopupStyle.cornerScale
    property var rows: []
    property string sliderStyle: "square"
    property color foreground: PopupStyle.foreground
    property font labelFont: defaultFont.font
    property int contentInset: 0
    signal volumeRequested(int streamId, real volume)
    spacing: Style.smallSpacing

    Control {
        id: defaultFont
        visible: false
        font.pixelSize: Style.primarySize
    }

    FontMetrics {
        id: percentageMetrics
        font.family: root.labelFont.family
        font.pixelSize: Style.primarySize
    }

    Control {
        objectName: "applicationEmptyState"
        width: parent.width
        visible: root.rows.length === 0
        leftPadding: root.contentInset
        rightPadding: root.contentInset
        topPadding: root.framed ? 0 : Style.compactSpacing
        bottomPadding: topPadding
        contentItem: Label {
            objectName: "applicationEmptyLabel"
            text: "No application streams"
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.secondary
            wrapMode: Text.Wrap
        }
    }

    PopupListSurface {
        framed: root.framed
        objectName: "applicationSurface"
        width: parent.width
        visible: root.rows.length > 0
        contentItem: ListView {
            id: streams
            objectName: "applicationList"
            width: parent.width
            implicitHeight: Math.min(count, 2) * Style.appRowHeight
            visible: count > 0
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.rows
            // Reserve a gutter only for scrolling lists so the thumb cannot cover values.
            ScrollBar.vertical: ScrollBar {
                id: scrollBar
                objectName: "applicationScrollBar"
                implicitWidth: Style.scrollBarWidth
                padding: 2
                minimumSize: 0.1
                contentItem: Rectangle {
                    implicitWidth: 4
                    implicitHeight: 40
                    radius: Style.radius
                    border.width: Style.borderWidth
                    color: scrollBar.pressed ? PopupStyle.foreground : PopupStyle.secondary
                    opacity: scrollBar.active ? 1 : 0
                }
            }
            delegate: Column {
                id: row
                required property var modelData
                readonly property var node: modelData.node
                readonly property bool available: !!node && node.ready && !!node.audio
                readonly property real volume: available ? node.audio.volume : 0
                readonly property bool muted: available && node.audio.muted
                width: streams.width - (streams.count > 2 ? Style.scrollBarWidth : 0)
                height: Style.appRowHeight
                Label {
                    x: root.contentInset
                    width: parent.width - root.contentInset * 2
                    height: Style.appLabelHeight
                    text: row.modelData.label
                    textFormat: Text.PlainText
                    font: root.labelFont
                    color: root.foreground
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }
                RowLayout {
                    x: root.contentInset
                    width: parent.width - root.contentInset * 2
                    height: Style.controlHeight
                    spacing: root.sliderStyle === "rounded" ? 0 : Style.smallSpacing
                    VolumeSlider {
                        animationsEnabled: root.animationsEnabled
                        objectName: "stream-volume-" + row.modelData.id
                        Layout.fillWidth: true
                        Layout.preferredHeight: Style.controlHeight
                        enabled: row.available
                        value: row.volume
                        muted: row.muted
                        appearance: root.sliderStyle
                        foreground: root.foreground
                        Accessible.name: row.modelData.label + " volume"
                        onMoved: root.volumeRequested(row.modelData.id, value)
                    }
                    Label {
                        Layout.preferredWidth: Math.ceil(implicitWidth)
                        text: row.available ? Math.round(row.volume * 100) + "%" : "—"
                        font: percentageMetrics.font
                        color: root.foreground
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }
        }
    }
}
