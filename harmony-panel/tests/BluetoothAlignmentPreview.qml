pragma ComponentBehavior: Bound
import QtQuick
import ".."
import "../components"

Rectangle {
    id: root
    width: 1120
    height: 720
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
        spacing: 8
        Repeater {
            model: ["Normal", "Expanded", "Long inventory"]
            delegate: Item {
                id: scene
                required property string modelData
                required property int index
                width: 360
                height: root.height - 24
                Text {
                    text: scene.modelData
                    color: PopupStyle.foreground
                    font.pixelSize: 15
                }
                BluetoothPanelFixture {
                    id: fake
                    visible: false
                }
                PanelPopupFrame {
                    y: 28
                    width: 360
                    height: implicitHeight
                    animationsEnabled: false
                    contentComponent: Component {
                        BluetoothMenu {
                            controller: fake.backend
                            bluetoothState: ({
                                    available: true,
                                    power: "on",
                                    connected: true,
                                    status: "On",
                                    devices: []
                                })
                        }
                    }
                    onContentLoaded: {
                        if (scene.index === 2) {
                            fake.backend.snapshot = Object.assign({}, fake.backend.snapshot, {
                                entries: fake.backend.snapshot.entries.concat(Array.from({
                                    length: 12
                                }, (_, index) => ({
                                            path: "/device/extra-" + index,
                                            adapter: "/adapter/one",
                                            name: "Very long Bluetooth device name " + index,
                                            connected: true,
                                            saved: true,
                                            trusted: true,
                                            blocked: false
                                        })))
                            });
                        }
                        menu.reset();
                        if (scene.index > 0)
                            menu.actions.selectedPath = "/device/headphones";
                        Qt.callLater(() => {
                            const more = root.named(menu, "wirelessMore-/device/headphones");
                            more.pointerMotion.hovered = true;
                        });
                    }
                }
            }
        }
    }
}
