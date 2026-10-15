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
    signal closePopupRequested
    readonly property var visibleItems: Tray.visibleItems(items)
    accessibleName: "Tray"
    hint: visibleItems.length + (visibleItems.length === 1 ? " app" : " apps")
    visible: visibleItems.length > 0
    onSecondaryRequested: activate()
    menuComponent: TrayStrip {
        items: root.items
        backing: root.backing
        animationsEnabled: root.animationsEnabled
        menuSourceComponent: root.menuSourceComponent
        onActivated: root.closePopupRequested()
    }
    contentComponent: Item {
        implicitWidth: Icons.IconStyle.heavy ? 22 : 16
        implicitHeight: implicitWidth
        readonly property rect layoutBounds: Qt.rect(0, 0, width, height)
        readonly property rect opticalBounds: Icons.IconStyle.heavy ? Qt.rect(3, 3, 16, 16) : Qt.rect(1, 1, 14, 14)
        CustomIcon {
            objectName: "trayCustomIcon"
            anchors.fill: parent
            visible: !Icons.IconStyle.heavy && root.iconProfile === "ripple"
            kind: root.trayGlyph === "circle" ? "ring" : "layers"
            color: root.foregroundColor
        }
        HeavyIcon {
            anchors.fill: parent
            visible: Icons.IconStyle.heavy
            kind: "tray-" + root.trayGlyph
            color: root.foregroundColor
        }
        GlyphIcon {
            objectName: "trayFontIcon"
            anchors.fill: parent
            visible: !Icons.IconStyle.heavy && root.iconProfile !== "ripple"
            text: AudioIcons.utility(root.trayGlyph, root.iconProfile)
            fontFamily: AudioIcons.fontFamily(root.iconProfile)
            fontSize: AudioIcons.fontSize(false, root.iconProfile)
            fontAxes: AudioIcons.axes(root.iconProfile)
            verticalInkCentered: true
            color: root.foregroundColor
        }
    }
}
