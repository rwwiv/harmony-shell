pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import Quickshell.Wayland
import "../../components" as Shared

Shared.PopupSurface {
    id: root
    required property var windows
    required property var monitors
    required property bool mock
    property bool showMonitors: false
    property var selectedKey: null
    readonly property var rows: showMonitors ? monitors : windows
    // Native lists can start empty before the first toplevel/screen arrives.
    property bool sawWindows: false
    property bool sawMonitors: false
    onWindowsChanged: if (windows.length)
        sawWindows = true
    onMonitorsChanged: if (monitors.length)
        sawMonitors = true
    readonly property int selectedIndex: rows.findIndex(row => (row.source ?? row) === selectedKey)

    signal cancelled
    signal confirmed(string kind, int position)

    function selectRow(index) {
        const row = rows[index];
        if (!row)
            return;
        selectedKey = row.source ?? row;
        const tile = tiles.itemAt(index);
        if (!tile)
            return;
        viewport.cancelFlick();
        const visibleBottom = viewport.contentY + viewport.height;
        if (tile.y < viewport.contentY || tile.height > viewport.height)
            viewport.contentY = tile.y;
        else if (tile.y + tile.height > visibleBottom)
            viewport.contentY = tile.y + tile.height - viewport.height;
        viewport.returnToBounds();
    }

    function move(delta) {
        if (rows.length)
            selectRow(selectedIndex < 0 && delta < 0 ? rows.length - 1 : Math.max(0, Math.min(rows.length - 1, selectedIndex + delta)));
    }

    function moveVertical(direction) {
        if (selectedIndex < 0) {
            move(direction);
            return;
        }
        const index = selectedIndex + direction * grid.columns;
        const rowStart = Math.floor(index / grid.columns) * grid.columns;
        if (rowStart >= 0 && rowStart < rows.length)
            selectRow(Math.min(index, rows.length - 1));
    }

    function showMode(monitors) {
        if (showMonitors !== monitors) {
            selectedKey = null;
            showMonitors = monitors;
            viewport.contentY = 0;
        }
        navigation.forceActiveFocus();
    }

    function confirm() {
        if (selectedIndex >= 0)
            confirmed(showMonitors ? "monitor" : "window", selectedIndex + 1);
    }

    Shortcut {
        sequence: "Escape"
        onActivated: root.cancelled()
    }
    Shortcut {
        sequence: "Ctrl+1"
        onActivated: root.showMode(false)
    }
    Shortcut {
        sequence: "Ctrl+2"
        onActivated: root.showMode(true)
    }

    FocusScope {
        id: navigation
        anchors.fill: parent
        anchors.margins: 16
        focus: true
        Component.onCompleted: forceActiveFocus()
        Keys.onUpPressed: root.moveVertical(-1)
        Keys.onDownPressed: root.moveVertical(1)
        Keys.onLeftPressed: root.move(-1)
        Keys.onRightPressed: root.move(1)
        Keys.onReturnPressed: event => {
            if (!event.isAutoRepeat)
                root.confirm();
        }
        Keys.onEnterPressed: event => {
            if (!event.isAutoRepeat)
                root.confirm();
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 12

            Shared.CompactPopupTitle {
                Layout.fillWidth: true
                title: "Choose what to share"
            }

            RowLayout {
                spacing: 4
                Shared.PopupCommand {
                    text: "Windows"
                    flat: true
                    focusPolicy: Qt.TabFocus
                    checked: !root.showMonitors
                    onClicked: root.showMode(false)
                }
                Shared.PopupCommand {
                    text: "Monitors"
                    flat: true
                    focusPolicy: Qt.TabFocus
                    checked: root.showMonitors
                    onClicked: root.showMode(true)
                }
            }

            Flickable {
                id: viewport
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: grid.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick

                Shared.TouchpadScrollController {
                    flickable: viewport
                    enabled: viewport.contentHeight > viewport.height
                }

                GridLayout {
                    id: grid
                    width: viewport.width
                    columns: Math.max(1, Math.min(3, Math.floor(width / 200)))
                    columnSpacing: 8
                    rowSpacing: 12
                    readonly property real slotWidth: Math.floor((width - (columns - 1) * columnSpacing) / columns)

                    Repeater {
                        id: tiles
                        model: root.rows

                        delegate: Controls.Button {
                            id: tile
                            required property int index
                            required property var modelData
                            readonly property bool inViewport: height > 0 && y < viewport.contentY + viewport.height && y + height > viewport.contentY
                            readonly property var source: modelData.source ?? null
                            property real aspect: modelData.aspect ?? 1.6
                            property bool previewFailed: false
                            readonly property real imageWidth: Math.max(1, Math.min(grid.slotWidth - 2 * padding, imageHeightLimit * aspect))
                            readonly property real imageHeight: imageWidth / aspect
                            readonly property real imageHeightLimit: Math.max(64, Math.min(300, viewport.height - 56))

                            Layout.alignment: Qt.AlignTop | Qt.AlignHCenter
                            Layout.preferredWidth: imageWidth + 2 * padding
                            Layout.column: index % grid.columns
                            Layout.row: Math.floor(index / grid.columns)
                            implicitWidth: imageWidth + 2 * padding
                            implicitHeight: contentItem.implicitHeight + 2 * padding
                            padding: 4
                            text: modelData.title
                            focusPolicy: Qt.TabFocus
                            hoverEnabled: true
                            checked: root.selectedIndex === index
                            Accessible.checkable: true
                            Accessible.checked: checked
                            Accessible.description: modelData.detail
                            onClicked: {
                                root.selectRow(index);
                                navigation.forceActiveFocus();
                            }
                            onInViewportChanged: if (!inViewport)
                                previewFailed = false
                            onSourceChanged: {
                                aspect = modelData.aspect ?? 1.6;
                                previewFailed = false;
                                if (frame.active && !frame.visible) {
                                    previewWait.elapsed = false;
                                    previewWait.delay.restart();
                                    previewDeadline.restart();
                                }
                            }

                            background: Rectangle {
                                radius: 4 * Shared.PopupStyle.cornerScale
                                color: tile.checked || tile.visualFocus || tile.hovered ? Shared.PopupStyle.buttonColor(tile.enabled, tile.down, tile.checked || tile.visualFocus, tile.hovered, 1) : "transparent"
                                border.width: tile.checked || tile.visualFocus ? 1 : 0
                                border.color: Shared.PopupStyle.focusRingColor
                            }

                            contentItem: ColumnLayout {
                                spacing: 4
                                Rectangle {
                                    id: thumbnail
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: tile.imageHeight
                                    color: Shared.PopupStyle.listFill
                                    radius: 4 * Shared.PopupStyle.cornerScale
                                    clip: true

                                    // Snapshot only visible tiles, independent of selection.
                                    Loader {
                                        id: frame
                                        anchors.centerIn: parent
                                        active: tile.inViewport && tile.source !== null && !tile.previewFailed
                                        visible: active && ((item as ScreencopyView)?.hasContent ?? false)
                                        sourceComponent: ScreencopyView {
                                            constraintSize: Qt.size(thumbnail.width, thumbnail.height)
                                            width: implicitWidth
                                            height: implicitHeight
                                            captureSource: tile.source
                                            live: false
                                            paintCursor: false
                                            // Keep the measured shape when a tile scrolls out and drops its frame.
                                            onSourceSizeChanged: if (sourceSize.width > 0 && sourceSize.height > 0)
                                                tile.aspect = sourceSize.width / sourceSize.height
                                            onStopped: if (!hasContent)
                                                tile.previewFailed = true
                                        }
                                    }

                                    Timer {
                                        id: previewDeadline
                                        interval: 1800
                                        running: frame.active && !frame.visible
                                        onTriggered: tile.previewFailed = true
                                    }
                                    Shared.PopupPending {
                                        id: previewWait
                                        pending: previewDeadline.running
                                        delay.interval: 1000
                                    }
                                    Shared.PopupWaitingMark {
                                        anchors.centerIn: parent
                                        visible: previewWait.marked
                                        color: Shared.PopupStyle.secondary
                                    }

                                    Text {
                                        anchors.fill: parent
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideRight
                                        visible: !frame.visible && (root.mock || tile.previewFailed)
                                        text: root.mock ? "Sample preview" : "Preview unavailable"
                                        color: Shared.PopupStyle.secondary
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: tile.text
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignHCenter
                                    color: Shared.PopupStyle.foreground
                                }
                            }
                        }
                    }
                }

                Text {
                    x: (viewport.width - width) / 2
                    y: (viewport.height - height) / 2
                    visible: !root.rows.length && (root.mock || (root.showMonitors ? root.sawMonitors : root.sawWindows))
                    text: root.showMonitors ? "No monitors found" : "No windows found"
                    color: Shared.PopupStyle.secondary
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Test only · Nothing is shared"
                    elide: Text.ElideRight
                    color: Shared.PopupStyle.secondary
                }
                Shared.PopupCommand {
                    text: "Cancel"
                    flat: true
                    onClicked: root.cancelled()
                }
                Shared.PopupCommand {
                    text: "Select"
                    enabled: root.selectedIndex >= 0
                    onClicked: root.confirm()
                }
            }
        }
    }
}
