import QtQuick
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style

// Independent consumer: no harmony-panel import or desktop service state.
Item {
    id: fixture
    width: 400
    height: 400

    Shared.PanelPopupFrame {
        id: frame
        contentComponent: Component {
            Column {
                id: model
                property bool expanded: false
                property int requests: 0
                property bool acceptRequests: true
                property real volume: 0.5
                spacing: Style.spacing
                Shared.PopupActionRow {
                    objectName: "disclosure"
                    width: parent.width
                    text: "Details"
                    disclosure: true
                    expanded: model.expanded
                    onClicked: {
                        model.requests++;
                        if (model.acceptRequests)
                            model.expanded = !model.expanded;
                    }
                }
                Shared.VolumeSlider {
                    objectName: "slider"
                    width: parent.width
                    height: Style.controlHeight
                    visible: model.expanded
                    value: model.volume
                    onMoved: model.volume = value
                }
                Shared.PopupActionRow {
                    objectName: "action"
                    width: parent.width
                    text: "Action"
                }
            }
        }
    }

    TestCase {
        name: "IndependentConsumer"
        when: windowShown

        function test_controlled_disclosure_and_slider() {
            const model = frame.menu;
            const button = findChild(model, "disclosure");
            const slider = findChild(model, "slider");
            compare(frame.width, 360);
            compare(model.width, 328);
            compare(button.Accessible.checked, false);
            for (let cycle = 0; cycle < 3; cycle++) {
                mouseClick(button, 40, 20);
                verify(model.expanded && button.expanded && slider.visible);
                mouseClick(button, 40, 20);
                verify(!model.expanded && !button.expanded && !slider.visible);
            }
            compare(model.requests, 6);
            model.acceptRequests = false;
            mouseClick(button, 40, 20);
            verify(!button.expanded, "rejected request must not change presentation state");
            model.expanded = true;
            verify(button.expanded && slider.visible, "external state still owns binding after clicks");
            compare(button.Accessible.checked, true);
            slider.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Right);
            fuzzyCompare(model.volume, 0.51, 0.001);
            model.acceptRequests = true;
            button.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Space);
            verify(!model.expanded);
            verify(button.visualFocus);
            compare(button.background.color, Shared.PopupStyle.buttonFocus);
            const action = findChild(model, "action");
            mouseClick(action, 20, 20);
            mouseClick(button, 40, 20);
            mouseMove(fixture, 390, 390);
            tryCompare(button, "hovered", false);
            verify(!button.visualFocus);
            tryCompare(button.background, "color", Shared.PopupStyle.buttonFill);
        }
    }
}
