pragma ComponentBehavior: Bound
import QtQuick
import "assets/icons" as Icons
import "AudioIcons.js" as AudioIcons
import "Tray.js" as Tray

ModuleButton {
    id: root
    property var items: []
    property string trayGlyph: "layers"
    property string backing: "tile"
    property Component menuSourceComponent
    // Open popup or expanded inline drawer: the dots go hollow.
    property bool open: popupActive
    signal closePopupRequested
    readonly property var visibleItems: Tray.visibleItems(items)
    accessibleName: "Tray"
    hint: Tray.moduleDescription(items)
    visible: visibleItems.length > 0
    onSecondaryRequested: activate()
    menuComponent: TrayStrip {
        items: root.items
        backing: root.backing
        animationsEnabled: root.animationsEnabled
        menuSourceComponent: root.menuSourceComponent
        onActivated: root.closePopupRequested()
    }
    contentComponent: BarAttentionDot {
        objectName: "trayAttention"
        readonly property real artSize: Icons.IconStyle.heavy ? 22 : 16
        // Reserve paint capture for the overhanging badge, not layout or input.
        implicitWidth: artSize + 8
        implicitHeight: implicitWidth
        readonly property rect layoutBounds: Qt.rect(4, 4, artSize, artSize)
        readonly property rect opticalBounds: Icons.IconStyle.heavy ? Qt.rect(7, 7, 16, 16) : Qt.rect(5, 5, 14, 14)
        inkBox: opticalBounds
        active: Tray.attentionCount(root.items) > 0
        Item {
            x: 4
            y: 4
            width: parent.width - 8
            height: width
            Row {
                objectName: "trayEllipsis"
                anchors.centerIn: parent
                anchors.alignWhenCentered: false
                spacing: 3
                visible: root.trayGlyph !== "circle"
                Repeater {
                    model: 3
                    Rectangle {
                        width: 3
                        height: 3
                        radius: width / 2
                        color: root.open ? "transparent" : root.foregroundColor
                        border.width: root.open ? 0.75 : 0
                        border.color: root.foregroundColor
                    }
                }
            }
            CustomIcon {
                objectName: "trayCustomIcon"
                anchors.fill: parent
                visible: root.trayGlyph === "circle" && !Icons.IconStyle.heavy && root.iconProfile === "ripple"
                kind: root.trayGlyph === "circle" ? "ring" : "layers"
                color: root.foregroundColor
            }
            HeavyIcon {
                anchors.fill: parent
                visible: root.trayGlyph === "circle" && Icons.IconStyle.heavy
                kind: "tray-" + root.trayGlyph
                color: root.foregroundColor
            }
            GlyphIcon {
                objectName: "trayFontIcon"
                anchors.fill: parent
                visible: root.trayGlyph === "circle" && !Icons.IconStyle.heavy && root.iconProfile !== "ripple"
                text: AudioIcons.utility(root.trayGlyph, root.iconProfile)
                fontFamily: AudioIcons.fontFamily(root.iconProfile)
                fontSize: AudioIcons.fontSize(false, root.iconProfile)
                fontAxes: AudioIcons.axes(root.iconProfile)
                verticalInkCentered: true
                color: root.foregroundColor
            }
        }
    }
}
