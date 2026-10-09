pragma ComponentBehavior: Bound
import QtQuick
import ".."
import "../components"

Rectangle {
    id: root
    width: 1024
    height: 700
    color: "#151413"
    function named(item, name) {
        if (item.objectName === name)
            return item;
        for (const child of item.children) {
            const found = named(child, name);
            if (found)
                return found;
        }
        return null;
    }
    Row {
        x: 12
        y: 12
        spacing: 12
        Repeater {
            model: [360, 272, 336]
            delegate: Item {
                id: scene
                required property int modelData
                required property int index
                width: modelData
                height: root.height - 24
                Text {
                    text: scene.index === 2 ? "Expanded · hover" : "Framed hover · " + scene.modelData
                    color: PopupStyle.foreground
                    font.pixelSize: 15
                }
                PanelPopupFrame {
                    y: 28
                    width: scene.width
                    height: implicitHeight
                    animationsEnabled: false
                    contentComponent: Component {
                        VpnMenu {
                            controller: VpnPanelFixture {}
                        }
                    }
                    onContentLoaded: {
                        menu.detailsExpanded = scene.index === 2;
                        Qt.callLater(() => {
                            const trigger = root.named(menu, "tailscaleDetails");
                            trigger.pointerMotion.hovered = true;
                        });
                    }
                }
            }
        }
    }
}
