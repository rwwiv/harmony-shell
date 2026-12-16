pragma ComponentBehavior: Bound
import QtQuick
import "assets/icons" as Icons

ModuleButton {
    id: root
    hint: "Launcher"
    onPopupRequested: actionRequested(["harmony-launcher"])
    contentComponent: Item {
        implicitWidth: Icons.IconStyle.heavy ? 22 : 16
        implicitHeight: implicitWidth
        readonly property rect layoutBounds: Qt.rect(0, 0, width, height)
        readonly property rect opticalBounds: Icons.IconStyle.heavy ? Qt.rect(3, 3, 16.307, 16.307) : Qt.rect(1, 1, 14, 14)
        CustomIcon {
            objectName: "launcherCustomIcon"
            anchors.fill: parent
            visible: !Icons.IconStyle.heavy
            kind: "search"
            color: root.foregroundColor
        }
        HeavyIcon {
            anchors.fill: parent
            visible: Icons.IconStyle.heavy
            kind: "search"
            color: root.foregroundColor
        }
    }
}
