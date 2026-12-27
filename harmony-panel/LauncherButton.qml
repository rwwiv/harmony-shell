pragma ComponentBehavior: Bound
import QtQuick

ModuleButton {
    id: root
    hint: "Launcher"
    onPopupRequested: actionRequested(["harmony-launcher"])
    contentComponent: Item {
        implicitWidth: 16
        implicitHeight: implicitWidth
        readonly property rect layoutBounds: Qt.rect(0, 0, width, height)
        readonly property rect opticalBounds: Qt.rect(1, 1, 14, 14)
        CustomIcon {
            objectName: "launcherCustomIcon"
            anchors.fill: parent
            kind: "search"
            color: root.foregroundColor
        }
    }
}
