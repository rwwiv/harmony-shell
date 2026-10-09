import QtQuick
import QtTest
import ".."
import "../components"

TestCase {
    id: suite
    name: "HeaderAlignment"
    width: 440
    height: 900
    visible: true
    when: windowShown

    Component {
        id: audio
        AudioMenu {
            animationsEnabled: false
        }
    }
    Component {
        id: battery
        BatteryMenu {
            animationsEnabled: false
        }
    }
    Component {
        id: bluetooth
        BluetoothMenu {
            animationsEnabled: false
        }
    }
    Component {
        id: network
        NetworkMenu {
            animationsEnabled: false
        }
    }
    Component {
        id: dnd
        DndMenu {
            animationsEnabled: false
        }
    }
    Component {
        id: idle
        IdleMenu {
            animationsEnabled: false
        }
    }
    Component {
        id: vpn
        VpnMenu {
            animationsEnabled: false
        }
    }
    Component {
        id: controls
        ControlsMenu {
            animationsEnabled: false
        }
    }
    Component {
        id: frameFactory
        PanelPopupFrame {
            width: 360
            animationsEnabled: false
        }
    }

    function test_header_ink_and_frame_share_content_insets_data() {
        return [
            {
                tag: "audio",
                component: audio,
                header: "popupHeader"
            },
            {
                tag: "battery",
                component: battery,
                header: "popupHeader"
            },
            {
                tag: "bluetooth",
                component: bluetooth,
                header: "popupHeader"
            },
            {
                tag: "network",
                component: network,
                header: ""
            },
            {
                tag: "dnd",
                component: dnd,
                header: "dndHeader"
            },
            {
                tag: "idle",
                component: idle,
                header: "idleHeader"
            },
            {
                tag: "vpn",
                component: vpn,
                header: "popupHeader"
            }
        ];
    }

    function findHeader(item) {
        if (item.loadedIcon !== undefined)
            return item;
        for (const child of item.children) {
            const header = findHeader(child);
            if (header)
                return header;
        }
        return null;
    }

    function test_plain_feedback_and_flat_commands_map_to_content_edge_data() {
        return [
            {
                tag: "audio",
                component: audio,
                propertyName: "errorText",
                labelName: "errorMessage",
                command: ""
            },
            {
                tag: "bluetooth",
                component: bluetooth,
                propertyName: "errorText",
                labelName: "bluetoothError",
                command: ""
            },
            {
                tag: "network",
                component: network,
                propertyName: "errorText",
                labelName: "overviewFeedback",
                command: "chooseNetworkAction"
            },
            {
                tag: "controls",
                component: controls,
                propertyName: "dndError",
                labelName: "controlsError",
                command: ""
            },
            {
                tag: "dnd",
                component: dnd,
                propertyName: "errorText",
                labelName: "dndError",
                command: ""
            },
            {
                tag: "idle",
                component: idle,
                propertyName: "errorText",
                labelName: "idleError",
                command: ""
            }
        ];
    }
    function test_plain_feedback_and_flat_commands_map_to_content_edge(data) {
        const frame = createTemporaryObject(frameFactory, suite, {
            contentComponent: data.component
        });
        verify(frame);
        const menu = frame.menu;
        menu[data.propertyName] = "Synthetic actionable feedback";
        verify(waitForRendering(frame));
        const label = findChild(menu, data.labelName);
        verify(label && label.visible);
        compare(label.mapToItem(frame, label.leftPadding, 0).x, 16);
        compare(label.mapToItem(frame, label.width - label.rightPadding, 0).x, frame.width - 16);
        if (data.command) {
            const command = findChild(menu, data.command);
            verify(command.flat);
            compare(command.label.mapToItem(frame, 0, 0).x, 16);
            const paint = command.background.mapToItem(frame, 0, 0, command.background.width, command.background.height);
            verify(paint.x >= 2 && paint.x + paint.width <= frame.width - 2);
        }
    }

    function test_header_ink_and_frame_share_content_insets(data) {
        const frame = createTemporaryObject(frameFactory, suite, {
            contentComponent: data.component
        });
        verify(frame);
        tryVerify(() => frame.menu !== null);
        const menu = frame.menu;
        verify(waitForRendering(frame));
        const gutter = menu.frameFeedbackGutter || 0;
        const left = menu.mapToItem(frame, gutter, 0).x;
        const right = frame.width - menu.mapToItem(frame, menu.width - gutter, 0).x;
        compare(left, 16);
        compare(right, left);
        const header = data.header ? findChild(menu, data.header) : findHeader(menu);
        verify(header);
        if (data.tag === "vpn") {
            const icon = findChild(menu, "vpnHeaderIcon");
            const ink = icon.headerOpticalBounds;
            fuzzyCompare(icon.mapToItem(frame, ink.x, ink.y).x, left, 0.01);
        } else {
            const icon = header.loadedIcon;
            verify(icon);
            if (header.loadedTrailing)
                fuzzyCompare(frame.width - header.loadedTrailing.mapToItem(frame, header.loadedTrailing.width, 0).x, right, 0.01);
            const ink = header.iconOpticalBounds;
            fuzzyCompare(icon.mapToItem(frame, ink.x, ink.y).x, left, 0.01);
            fuzzyCompare(header.titleLabel.mapToItem(frame, 0, 0).x - icon.mapToItem(frame, ink.x + ink.width, ink.y).x, header.iconOpticalGap, 0.01);
        }
    }
}
