import QtQuick
import QtTest
import ".."

Rectangle {
    id: fixture
    width: 320
    height: 160
    color: "#1c1917"
    Component {
        id: tile
        ControlsTile {
            width: 150
            text: "Keep awake"
            modeEnabled: false
        }
    }
    Component {
        id: power
        NetworkPower {
            powered: false
            readonly property var track: contentItem.children.find(item => item.objectName === "switchTrack")
            readonly property var thumb: track.children.find(item => item.objectName === "switchThumb")
            readonly property real stateAmount: (thumb.x - 2) / (track.width - thumb.width - 4)
        }
    }
    Component {
        id: bar
        IdleButton {
            inhibited: false
        }
    }
    Component {
        id: audio
        AudioButtonView {
            width: 28
            height: 28
            muted: false
        }
    }
    TestCase {
        name: "StateMotion"
        when: windowShown
        function test_visual_state_fades_while_semantic_state_changes_immediately_data() {
            return [
                {
                    tag: "tile",
                    component: tile,
                    state: "modeEnabled",
                    amount: "stateAmount"
                },
                {
                    tag: "header",
                    component: power,
                    state: "powered",
                    amount: "stateAmount"
                },
                {
                    tag: "bar",
                    component: bar,
                    state: "inhibited",
                    amount: "stateAmount"
                },
                {
                    tag: "audio",
                    component: audio,
                    state: "muted",
                    amount: "muteAmount"
                }
            ];
        }
        function test_visual_state_fades_while_semantic_state_changes_immediately(data) {
            const control = createTemporaryObject(data.component, fixture, {
                x: 20,
                y: 20
            });
            verify(waitForRendering(control));
            const width = control.width;
            const off = grabImage(control);
            if (data.tag === "tile" || data.tag === "header")
                control.ownChange = true;
            control[data.state] = true;
            if (data.tag === "tile" || data.tag === "header")
                control.ownChange = false;
            compare(control[data.state], true);
            compare(control[data.amount], 0);
            wait(35);
            verify(control[data.amount] > 0 && control[data.amount] < 1);
            const middle = grabImage(control);
            tryCompare(control, data.amount, 1);
            const on = grabImage(control);
            verify(!middle.equals(off));
            verify(!middle.equals(on));
            compare(control.width, width);
            if (data.tag === "tile" || data.tag === "header")
                control.ownChange = true;
            control[data.state] = false;
            wait(30);
            verify(control[data.amount] > 0 && control[data.amount] < 1);
            control[data.state] = true;
            if (data.tag === "tile" || data.tag === "header")
                control.ownChange = false;
            tryCompare(control, data.amount, 1);
            control.animationsEnabled = false;
            control[data.state] = false;
            compare(control[data.amount], 0);
        }
    }
}
