pragma ComponentBehavior: Bound
import QtQuick
import "components" as Shared
import "components/PanelStyle.js" as Style

Item {
    id: root
    objectName: "keybindSection"
    required property var sectionData
    required property Flickable viewport
    property real sizeScale: 1
    property real contentTop: 0
    property real trailingSpacing: 0
    property bool stickyEnabled: true
    readonly property real rowStart: heading.height + 12 * sizeScale
    // The outgoing heading owns the inter-section gap until the next one arrives.
    readonly property real stickyOffset: stickyEnabled ? Math.max(0, Math.min(viewport.contentY - contentTop, height + trailingSpacing - heading.height)) : 0
    readonly property real clipTop: Math.max(rowStart, stickyOffset + rowStart)

    implicitHeight: rowStart + rows.implicitHeight
    height: implicitHeight

    Text {
        id: heading
        font.family: Shared.PopupStyle.fontFamily
        objectName: "keybindSectionHeading"
        y: root.stickyOffset
        z: 2
        width: parent.width
        text: root.sectionData.title
        color: Shared.PopupStyle.secondary
        font.pixelSize: Style.groupHeadingSize * Style.osdScale * root.sizeScale
        font.weight: Font.DemiBold
        textFormat: Text.PlainText
    }
    Item {
        id: rowsClip
        objectName: "keybindSectionRows"
        y: root.clipTop
        width: parent.width
        // A sticky section can be much taller than the viewport. Keep its
        // effect texture viewport-sized, while rows retain their full extent.
        height: Math.max(0, Math.min(root.height - y, root.viewport.height - (root.contentTop + y - root.viewport.contentY)))
        clip: true
        // Clip rows below the pinned label instead of darkening the translucent
        // OSD material with a second header background.
        layer.effect: Shared.ListEdgeFade {
            fadeTop: root.stickyOffset > 0
            fadeSize: 8 * root.sizeScale
        }
        Column {
            id: rows
            y: root.rowStart - root.clipTop
            width: parent.width
            Repeater {
                model: root.sectionData.rows
                Item {
                    id: line
                    required property var modelData
                    width: rows.width
                    readonly property real chordLaneWidth: Math.min(158 * root.sizeScale, width * 0.46)
                    // Long key names get their own full-width line, never a
                    // mid-key break or overlap with the action description.
                    readonly property bool stacked: chord.longestPart > chordLaneWidth
                    height: Math.max(32 * root.sizeScale, stacked ? chord.implicitHeight + action.implicitHeight + 14 * root.sizeScale : Math.max(chord.implicitHeight, action.implicitHeight) + 10 * root.sizeScale)
                    Accessible.role: Accessible.StaticText
                    Accessible.name: modelData.key + ", " + modelData.action
                    Flow {
                        id: chord
                        objectName: "keybindChord"
                        property real longestPart: 0
                        readonly property var segments: line.modelData.key.split(" + ").map((part, index, parts) => part + (index < parts.length - 1 ? " + " : ""))
                        width: line.stacked ? line.width : line.chordLaneWidth
                        height: implicitHeight
                        y: line.stacked ? 5 * root.sizeScale : (line.height - height) / 2
                        Accessible.ignored: true
                        function measureParts() {
                            let longest = 0;
                            for (let index = 0; index < parts.count; index++) {
                                const part = parts.itemAt(index);
                                if (part)
                                    longest = Math.max(longest, part.implicitWidth);
                            }
                            longestPart = longest;
                        }
                        Repeater {
                            id: parts
                            model: chord.segments
                            onItemAdded: Qt.callLater(chord.measureParts)
                            onItemRemoved: Qt.callLater(chord.measureParts)
                            Text {
                                required property string modelData
                                objectName: "keybindChordPart"
                                width: Math.min(implicitWidth, chord.width)
                                text: modelData
                                font.family: Shared.PopupStyle.monospaceFontFamily
                                font.pixelSize: 13 * root.sizeScale
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: Math.max(1, Math.round(10 * root.sizeScale))
                                elide: Text.ElideMiddle
                                color: Shared.PopupStyle.foreground
                                textFormat: Text.PlainText
                                wrapMode: Text.NoWrap
                                Accessible.ignored: true
                                onImplicitWidthChanged: Qt.callLater(chord.measureParts)
                            }
                        }
                    }
                    Text {
                        id: action
                        font.family: Shared.PopupStyle.fontFamily
                        x: line.stacked ? 0 : line.chordLaneWidth + 14 * root.sizeScale
                        width: Math.max(0, line.width - x)
                        y: line.stacked ? chord.y + chord.height + 4 * root.sizeScale : (line.height - height) / 2
                        text: line.modelData.action
                        color: Shared.PopupStyle.foreground
                        font.pixelSize: Style.contentSize * Style.osdScale * root.sizeScale
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        Accessible.ignored: true
                    }
                }
            }
        }
    }
    Binding {
        target: rowsClip.layer
        property: "enabled"
        value: root.stickyOffset > 0 && rowsClip.height > 0 && root.GraphicsInfo.api !== GraphicsInfo.Software
        delayed: true
    }
}
