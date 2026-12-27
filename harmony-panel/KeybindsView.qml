pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components" as Shared
import "components/PanelStyle.js" as Style
import "KeybindsModel.js" as Model

FocusScope {
    id: root
    required property var controller
    property real sizeScale: 1
    property real availableHeight: 686
    readonly property real inset: 20 * sizeScale
    readonly property real columnGap: 30 * sizeScale
    readonly property int columnCount: width >= 1080 * sizeScale ? 3 : width >= 720 * sizeScale ? 2 : 1
    readonly property var sections: controller.ready ? Model.sectionGroups(controller.rows, filter.text) : []
    property var columns: []
    readonly property int matchCount: sections.reduce((total, group) => total + group.rows.length, 0)
    property bool filterFocusRetentionEnabled: false
    property bool editingFilter: false
    signal dismissed

    implicitWidth: 1228 * sizeScale
    implicitHeight: Math.min(availableHeight, 686 * sizeScale)

    function reset() {
        editingFilter = false;
        filter.text = "";
        scroll.stop();
        body.contentY = body.originY;
    }
    function focusFilter() {
        filter.forceActiveFocus(Qt.ShortcutFocusReason);
    }
    function finishFiltering() {
        if (!editingFilter)
            return;
        editingFilter = false;
        filter.focus = false;
        root.forceActiveFocus(Qt.OtherFocusReason);
    }
    function balanceColumns() {
        if (measurements.count !== sections.length)
            return;
        const heights = {};
        for (let index = 0; index < measurements.count; index++) {
            const section = measurements.itemAt(index) as KeybindsSection;
            if (!section || section.height <= 0)
                return;
            heights[section.sectionData.title] = section.height;
        }
        columns = Model.sectionColumns(controller.rows, filter.text, columnCount, heights, 30 * sizeScale);
    }
    onSectionsChanged: Qt.callLater(root.balanceColumns)
    onColumnCountChanged: Qt.callLater(root.balanceColumns)
    onSizeScaleChanged: Qt.callLater(root.balanceColumns)
    onColumnsChanged: {
        scroll.stop();
        body.contentY = body.originY;
    }
    Keys.onEscapePressed: root.dismissed()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) {
            scroll.stop();
            const direction = event.key === Qt.Key_PageDown ? 1 : -1;
            body.contentY = Math.max(body.originY, Math.min(body.originY + Math.max(0, body.contentHeight - body.height), body.contentY + direction * body.height * 0.8));
            event.accepted = true;
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 22 * root.sizeScale
        color: Shared.PopupStyle.osdSurface
        border.width: Style.osdBorderWidth
        border.color: Shared.PopupStyle.osdEdge
    }

    Flickable {
        id: body
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: divider.top
        anchors.margins: root.inset
        anchors.bottomMargin: 8 * root.sizeScale
        clip: true
        contentWidth: width
        contentHeight: columnRow.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: true
        TapHandler {
            enabled: root.editingFilter
            onTapped: root.finishFiltering()
        }
        Controls.ScrollBar.vertical: Shared.PopupScrollIndicator {
            view: body
            width: 4 * root.sizeScale
            padding: 0.5 * root.sizeScale
        }

        Row {
            id: columnRow
            width: body.width
            spacing: root.columnGap
            visible: root.controller.ready && !root.controller.errorText
            Repeater {
                model: root.columns
                Column {
                    id: column
                    objectName: "keybindColumn"
                    required property var modelData
                    width: (body.width - root.columnGap * (root.columnCount - 1)) / root.columnCount
                    spacing: 30 * root.sizeScale
                    Repeater {
                        model: column.modelData
                        KeybindsSection {
                            id: section
                            required property var modelData
                            required property int index
                            width: column.width
                            sectionData: section.modelData
                            viewport: body
                            sizeScale: root.sizeScale
                            contentTop: columnRow.y + column.y + section.y
                            trailingSpacing: index < column.modelData.length - 1 ? column.spacing : 0
                        }
                    }
                }
            }
        }
    }
    // Measure the real row renderer at the final column width. Counting rows
    // misses multi-line chords/actions and leaves visible holes when scrolling.
    Item {
        visible: false
        Repeater {
            id: measurements
            model: root.sections
            KeybindsSection {
                required property var modelData
                sectionData: modelData
                width: (body.width - root.columnGap * (root.columnCount - 1)) / root.columnCount
                viewport: body
                sizeScale: root.sizeScale
                stickyEnabled: false
                onHeightChanged: Qt.callLater(root.balanceColumns)
                Component.onCompleted: Qt.callLater(root.balanceColumns)
            }
        }
    }
    Shared.TouchpadScrollController {
        id: scroll
        parent: body
        flickable: body
        verticalOnly: true
    }
    Shared.PopupEdgeFade {
        view: body
        // Rows fade beneath their sticky label; the label itself stays legible.
        topEnabled: false
        fadeSize: 18 * root.sizeScale
    }
    Shared.PopupPending {
        id: waiting
        delay.interval: 1000
        pending: root.controller.loading
    }
    Shared.PopupWaitingMark {
        x: root.inset
        y: root.inset
        color: Shared.PopupStyle.secondary
        visible: waiting.marked
    }
    Column {
        x: root.inset
        y: root.inset
        width: root.width - 2 * root.inset
        spacing: 12 * root.sizeScale
        visible: !root.controller.loading && (!!root.controller.errorText || root.controller.ready && root.matchCount === 0)
        Text {
            width: parent.width
            text: root.controller.errorText || (filter.text.trim() ? "No matching shortcuts" : "No described shortcuts")
            font.family: Shared.PopupStyle.fontFamily
            color: root.controller.errorText ? Shared.PopupStyle.error : Shared.PopupStyle.secondary
            font.pixelSize: Style.contentSize * root.sizeScale
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
        }
        Controls.Button {
            id: retryAction
            visible: !!root.controller.errorText
            text: "Retry"
            onClicked: root.controller.refresh()
            Shared.PopupFocusRing {
                targetRadius: Style.popupButtonRadius * Shared.PopupStyle.cornerScale
            }
            contentItem: Text {
                text: retryAction.text
                font.family: Shared.PopupStyle.fontFamily
                color: Shared.PopupStyle.foreground
                font.pixelSize: Style.contentSize * root.sizeScale
            }
            background: null
        }
    }
    Rectangle {
        id: divider
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: footer.top
        anchors.leftMargin: root.inset
        anchors.rightMargin: root.inset
        height: 1
        color: Shared.PopupStyle.inkTint(0.09)
    }
    Item {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.inset
        anchors.rightMargin: root.inset
        anchors.bottomMargin: 0
        height: 32 * root.sizeScale
        Controls.TextField {
            id: filter
            anchors.left: parent.left
            anchors.right: hint.left
            anchors.rightMargin: 16 * root.sizeScale
            anchors.verticalCenter: parent.verticalCenter
            padding: 0
            placeholderText: "Type to filter shortcuts…"
            color: Shared.PopupStyle.foreground
            placeholderTextColor: Shared.PopupStyle.translucent(Shared.PopupStyle.secondary, 0.25)
            selectionColor: Shared.PopupStyle.selectedFill
            selectedTextColor: Shared.PopupStyle.foreground
            font.family: Shared.PopupStyle.monospaceFontFamily
            font.pixelSize: 11 * root.sizeScale
            background: null
            Accessible.name: "Filter keyboard shortcuts"
            selectByMouse: true
            onTextEdited: root.editingFilter = root.filterFocusRetentionEnabled
            onActiveFocusChanged: if (!activeFocus)
                root.editingFilter = false
            TapHandler {
                enabled: root.filterFocusRetentionEnabled
                onTapped: root.editingFilter = filter.activeFocus
            }
            onAccepted: root.finishFiltering()
            Keys.onEscapePressed: root.dismissed()
        }
        TextMetrics {
            id: hintMetrics
            text: hint.fullText
            font: hint.font
        }
        Text {
            id: hint
            objectName: "keybindFooterHints"
            readonly property string fullText: Model.modifierAliases.map(alias => alias.name + " = " + alias.modifiers.join(" + ")).concat(["Esc to close"]).join("  ·  ")
            readonly property bool compact: hintMetrics.advanceWidth > Math.max(0, footer.width - 160 * root.sizeScale)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, Math.max(0, footer.width - 96 * root.sizeScale))
            text: compact ? Model.modifierAliases.map(alias => alias.name).concat(["Esc to close"]).join("  ·  ") : fullText
            color: Shared.PopupStyle.secondary
            // Match dmenu's technical footer hints, not the input's text styling.
            font.family: Shared.PopupStyle.monospaceFontFamily
            font.pixelSize: 11 * root.sizeScale
            opacity: 0.25
            textFormat: Text.PlainText
            wrapMode: Text.NoWrap
            elide: Text.ElideLeft
            Accessible.name: fullText
            HoverHandler {
                id: hintHover
            }
        }
        Shared.PopupTooltip {
            target: hint
            host: root
            clampItem: root
            hovered: hintHover.hovered
            text: hint.fullText
            suppressed: !hint.compact && !hint.truncated
        }
    }
}
