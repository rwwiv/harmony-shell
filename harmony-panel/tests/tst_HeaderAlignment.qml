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
    Component {
        id: switchFactory
        PopupSwitch {
            value: true
            animationsEnabled: false
        }
    }
    Component {
        id: overflowFactory
        PopupOverflow {
            animationsEnabled: false
        }
    }

    function inkBounds(item) {
        wait(20);
        // QtTest's item capture crops by parent-local coordinates, so nested
        // controls must be sampled from the root image at their mapped origin.
        const image = grabImage(suite);
        const origin = item.mapToItem(suite, 0, 0);
        const ox = Math.round(origin.x);
        const oy = Math.round(origin.y);
        let first = item.width;
        let last = -1;
        for (let x = 0; x < item.width; ++x) {
            for (let y = 0; y < item.height; ++y) {
                const nx = Math.min(x + 1, item.width - 1);
                const ny = Math.min(y + 1, item.height - 1);
                const average = (image.red(ox + x, oy + y) + image.red(ox + nx, oy + y) + image.red(ox + x, oy + ny) + image.red(ox + nx, oy + ny)) / 4;
                if (Math.abs(average - image.red(ox, oy)) > 8) {
                    first = Math.min(first, x);
                    last = Math.max(last, x);
                }
            }
        }
        verify(last >= 0);
        return Qt.point(first, last + 1);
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
                propertyName: "mixerError",
                labelName: "mixerErrorMessage",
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
                fuzzyCompare(frame.width - header.loadedTrailing.mapToItem(frame, header.loadedTrailing.width - header.trailingInkInset, 0).x, right, 0.01);
            const ink = header.iconOpticalBounds;
            fuzzyCompare(icon.mapToItem(frame, ink.x, ink.y).x, left, 0.01);
            fuzzyCompare(header.titleLabel.mapToItem(frame, 0, 0).x - icon.mapToItem(frame, ink.x + ink.width, ink.y).x, header.iconOpticalGap, 0.01);
        }
    }

    function test_header_loads_through_symlinked_url() {
        const component = Qt.createComponent("../components/PopupHeader.qml");
        compare(component.status, Component.Ready, component.errorString());
        const header = createTemporaryObject(component, suite, {
            width: 328,
            x: 40,
            navigation: "sequence",
            title: "October 2026",
            previousName: "Previous month",
            nextName: "Next month"
        });
        verify(header !== null);
        verify(waitForRendering(header));
        compare(header.textOffset, 59);
        const previous = findChild(header, "headerPrevious");
        const next = findChild(header, "headerNext");
        compare(previous.mapToItem(header, 0, 0).x, -13);
        compare(next.mapToItem(header, 0, 0).x, 19);
        compare(previous.Accessible.name, "Previous month");
        compare(next.tooltip.text, "Next month");
        const ink = inkBounds(previous);
        verify(Math.abs(previous.mapToItem(header, ink.x, 0).x) <= 1);
        header.navigation = "back";
        compare(header.textOffset, 27);
        compare(previous.tooltip.text, "Back");
    }

    function test_trailing_cluster_ink_and_text_clearance() {
        const component = Qt.createComponent("../components/PopupHeader.qml");
        const header = createTemporaryObject(component, suite, {
            x: 16,
            y: 300,
            width: 328,
            title: "A long header subject that wraps before its controls",
            stateControlComponent: switchFactory,
            overflowComponent: overflowFactory
        });
        verify(header !== null);
        verify(waitForRendering(header));
        const last = header.loadedOverflow;
        const state = header.loadedStateControl;
        const ink = inkBounds(last);
        verify(Math.abs(last.mapToItem(header, ink.y, 0).x - header.width) <= 1);
        compare(last.mapToItem(header, 0, 0).x - state.mapToItem(header, state.width, 0).x, 8);
        compare(header.titleLabel.mapToItem(header, header.titleLabel.width, 0).x + 8, state.mapToItem(header, 0, 0).x);
        header.overflowComponent = null;
        verify(waitForRendering(header));
        const switchInk = inkBounds(state);
        verify(Math.abs(state.mapToItem(header, switchInk.y, 0).x - header.width) <= 1);
    }

    function test_wrapping_title_and_status_respect_cluster_and_fit_text() {
        const component = Qt.createComponent("../components/PopupHeader.qml");
        const header = createTemporaryObject(component, suite, {
            width: 331,
            title: "Keep awake with a long descriptive subject that must wrap fully",
            status: "A long status phrase with details that must never disappear"
        });
        verify(header !== null);
        verify(waitForRendering(header));
        verify(header.titleLabel.lineCount > 1);
        verify(!header.titleLabel.clip);
        compare(header.titleLabel.wrapMode, Text.WrapAtWordBoundaryOrAnywhere);
        verify(!header.statusInline);
        compare(header.subtitleLabel.mapToItem(header, 0, 0).x, header.textOffset);
        verify(header.height >= header.titleLabel.height + header.subtitleLabel.height);
        header.title = "May 2026";
        header.status = "Offline";
        header.titleFitText = "September 2026 with a deliberately long locale month name";
        for (const title of ["May 2026", "June 2026", "September 2026"]) {
            header.title = title;
            verify(!header.statusInline);
            compare(header.subtitleLabel.x, 0);
        }
        header.titleFitText = header.title;
        verify(header.statusInline);
    }
}
