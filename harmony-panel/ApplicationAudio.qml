pragma ComponentBehavior: Bound

import QtQuick
import "components"
import "components/PanelStyle.js" as Style
import QtQuick.Controls.Basic
import QtQuick.Layouts

Column {
    id: root
    property var adwaita: null
    property bool animationsEnabled: true
    property bool framed: true
    property real cornerScale: PopupStyle.cornerScale
    property var rows: []
    property bool inventoryReady: false
    property Item popupHost: Overlay.overlay
    property Item focusFallback: null
    property string sliderStyle: "square"
    property color foreground: PopupStyle.foreground
    property font labelFont: defaultFont.font
    property int contentInset: 0
    signal volumeRequested(int streamId, real volume)
    spacing: Style.smallSpacing

    // Keep the focused slider alive when another stream appears or disappears.
    // PipeWire can reuse numeric IDs, so match the live node as well.
    ListModel {
        id: streamModel
    }
    onRowsChanged: {
        for (let i = 0; i < rows.length; ++i) {
            const row = rows[i];
            let index = i;
            while (index < streamModel.count) {
                const current = streamModel.get(index);
                if (current.streamId === row.id && current.node === row.node)
                    break;
                ++index;
            }
            if (index === streamModel.count) {
                streamModel.insert(i, { streamId: row.id, label: row.label, node: row.node });
            } else {
                if (index !== i)
                    streamModel.move(index, i, 1);
                streamModel.setProperty(i, "label", row.label);
            }
        }
        if (streamModel.count > rows.length) {
            if (focusFallback && streams.activeFocus && !rows.some(row => row.node === streams.focusedNode))
                focusFallback.forceActiveFocus(Qt.TabFocusReason);
            streamModel.remove(rows.length, streamModel.count - rows.length);
        }
    }

    Timer {
        id: streamDelay
        interval: 1000
        running: root.visible && !root.inventoryReady && !root.rows.length
    }

    Control {
        id: defaultFont
        visible: false
        font.pixelSize: Style.primarySize
    }

    TextMetrics {
        id: percentageMetrics
        font.family: root.labelFont.family
        font.pixelSize: Style.primarySize
        // The widest value: every row's readout column keeps this width.
        text: "100%"
    }

    Control {
        objectName: "applicationEmptyState"
        width: parent.width
        visible: root.rows.length === 0
        implicitHeight: Math.max(Style.appRowHeight, contentItem.implicitHeight + topPadding + bottomPadding)
        leftPadding: root.contentInset
        rightPadding: root.contentInset
        topPadding: root.framed ? 0 : Style.compactSpacing
        bottomPadding: topPadding
        contentItem: Label {
            objectName: "applicationEmptyLabel"
            text: root.inventoryReady ? qsTr("No application streams") : ""
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: Style.secondarySize
            color: root.adwaita?.secondary ?? PopupStyle.secondary
            wrapMode: Text.Wrap
        }
        PopupWaitingMark {
            anchors.left: parent.left
            anchors.leftMargin: root.contentInset
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.inventoryReady && !streamDelay.running
            color: root.adwaita?.secondary ?? PopupStyle.secondary
        }
    }

    PopupListSurface {
        framed: root.framed
        objectName: "applicationSurface"
        width: parent.width
        visible: root.rows.length > 0
        contentItem: ListView {
            id: streams
            property var focusedNode: null
            objectName: "applicationList"
            width: parent.width
            implicitHeight: Math.min(count, 2) * Style.appRowHeight
            visible: count > 0
            clip: true
            PopupEdgeFade {
                view: streams
            }
            boundsBehavior: Flickable.StopAtBounds
            model: streamModel
            // Sliders own keyboard focus, not the ListView's current delegate.
            currentIndex: -1
            keyNavigationEnabled: false
            // Reserve a gutter only for scrolling lists so the thumb cannot cover values.
            ScrollBar.vertical: PopupScrollIndicator {
                adwaita: root.adwaita
                view: streams
                objectName: "applicationScrollBar"
            }
            delegate: Column {
                id: row
                required property int streamId
                required property string label
                required property var node
                readonly property bool available: !!node && node.ready && !!node.audio && node.id === streamId
                readonly property real volume: available ? node.audio.volume : 0
                readonly property bool muted: available && node.audio.muted
                width: streams.width - (streams.count > 2 ? Style.scrollBarWidth : 0)
                height: Style.appRowHeight
                Label {
                    id: streamName
                    x: root.contentInset
                    width: parent.width - root.contentInset * 2
                    height: Style.appLabelHeight
                    text: row.label
                    textFormat: Text.PlainText
                    font: root.labelFont
                    color: root.foreground
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                    HoverHandler {
                        id: nameHover
                    }
                    PopupTooltip {
                        adwaita: root.adwaita
                        target: streamName
                        host: root.popupHost
                        text: streamName.truncated ? row.label : ""
                        hovered: nameHover.hovered
                        suppressed: streams.moving
                        animationsEnabled: root.animationsEnabled
                    }
                }
                RowLayout {
                    x: root.contentInset
                    width: parent.width - root.contentInset * 2
                    height: Style.controlHeight
                    spacing: root.sliderStyle === "rounded" ? 0 : Style.smallSpacing
                    VolumeSlider {
                        adwaita: root.adwaita
                        animationsEnabled: root.animationsEnabled
                        objectName: "stream-volume-" + row.streamId
                        Layout.fillWidth: true
                        Layout.preferredHeight: Style.controlHeight
                        enabled: row.available
                        value: row.volume
                        muted: row.muted
                        appearance: root.sliderStyle
                        foreground: root.foreground
                        Accessible.name: row.label + " volume"
                        onActiveFocusChanged: if (activeFocus)
                            streams.focusedNode = row.node
                        onMoved: if (row.available && root.rows.some(entry => entry.node === row.node && entry.id === row.streamId))
                            root.volumeRequested(row.streamId, value)
                    }
                    Label {
                        objectName: "stream-volume-label-" + row.streamId
                        Layout.preferredWidth: Math.ceil(percentageMetrics.advanceWidth)
                        text: row.available ? Math.round(row.volume * 100) + "%" : "—"
                        font: percentageMetrics.font
                        color: root.foreground
                        horizontalAlignment: Text.AlignLeft
                    }
                }
            }
        }
    }
}
