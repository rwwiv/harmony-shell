pragma ComponentBehavior: Bound
import ".."
import QtQuick
import QtTest

TestCase {
    id: testCase

    property int handoffs: 0
    property bool closedBeforeHandoff: false

    function init() {
        handoffs = 0;
        closedBeforeHandoff = false;
    }

    function test_keyboard_explicit_activation_and_escape_restore_focus() {
        const overflow = createTemporaryObject(factory, testCase);
        overflow.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(overflow.opened);
        verify(overflow.dropdownSurface);
        compare(handoffs, 0);
        verify(overflow.handleEscape());
        verify(!overflow.opened);
        verify(overflow.activeFocus);
        compare(handoffs, 0);
        keyClick(Qt.Key_Return);
        const action = findChild(overflow.menuContent, "settingsHandoff");
        verify(action);
        verify(action.activeFocus);
        verify(action.height >= 40);
        verify(action.width >= 160);
        compare(action.height, 40);
        keyClick(Qt.Key_Return);
        compare(handoffs, 1);
        verify(closedBeforeHandoff);
        verify(!overflow.opened);
    }

    function test_right_edge_is_bounded_and_disabled_handoff_cannot_run() {
        const overflow = createTemporaryObject(factory, testCase);
        overflow.actions = [
            {
                "text": "Unavailable settings",
                "enabled": false,
                "objectName": "disabledHandoff",
                "action": () => {
                    return testCase.handoffs++;
                }
            }
        ];
        mouseClick(overflow);
        verify(overflow.opened);
        const surface = overflow.dropdownSurface;
        const position = surface.mapToItem(testCase, 0, 0);
        verify(position.x >= 0);
        verify(position.x + surface.width <= testCase.width);
        const action = findChild(overflow.menuContent, "disabledHandoff");
        verify(!action.enabled);
        mouseClick(action);
        compare(handoffs, 0);
        overflow.closeDropdown();
        verify(!overflow.opened);
    }

    name: "PopupOverflow"
    width: 400
    height: 320
    visible: true
    when: windowShown

    Component {
        id: factory

        PopupOverflow {
            x: 340
            y: 10
            popupHost: testCase
            animationsEnabled: false
            actions: [
                {
                    "text": "Settings",
                    "objectName": "settingsHandoff",
                    "action": () => {
                        testCase.closedBeforeHandoff = !opened;
                        testCase.handoffs++;
                    }
                }
            ]
        }
    }
}
