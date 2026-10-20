pragma ComponentBehavior: Bound
import ".."
import QtQuick
import QtTest

TestCase {
    id: testCase

    property int handoffs: 0
    property bool closedBeforeHandoff: false
    property bool commandBusy: false

    function init() {
        handoffs = 0;
        closedBeforeHandoff = false;
        commandBusy = false;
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

    function test_keyboard_open_has_no_fade_and_pointer_open_fades() {
        const overflow = createTemporaryObject(factory, testCase, {
            animationsEnabled: true
        });
        overflow.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(overflow.menuContent.parent.opacity, 1);
        verify(findChild(overflow.menuContent, "settingsHandoff").activeFocus);
        overflow.closeDropdown();
        mouseClick(overflow);
        verify(overflow.opened);
        verify(overflow.menuContent.parent.opacity < 1);
        tryCompare(overflow.menuContent.parent, "opacity", 1, 200);
        mouseClick(testCase, 20, 280);
        verify(!overflow.opened);
        verify(overflow.activeFocus);
        overflow.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        verify(overflow.opened);
        compare(overflow.menuContent.parent.opacity, 1);
    }

    function test_description_default_and_override() {
        const overflow = createTemporaryObject(factory, testCase);
        compare(overflow.Accessible.description, "Panel settings and external controls");
        overflow.description = "Bluetooth settings";
        compare(overflow.Accessible.description, "Bluetooth settings");
        overflow.variant = "row";
        compare(overflow.width, 32);
        compare(overflow.height, 32);
    }
    function test_dynamic_pending_action_stays_open_and_refuses_repeated_activation() {
        const overflow = createTemporaryObject(factory, testCase);
        overflow.actions = [
            {
                text: () => testCase.commandBusy ? "Trust" : "Remove trust",
                objectName: "trustCommand",
                pending: () => testCase.commandBusy,
                pendingText: "Trusting…",
                keepOpen: true,
                action: command => {
                    compare(command.objectName, "trustCommand");
                    testCase.handoffs++;
                    testCase.commandBusy = true;
                }
            }
        ];
        mouseClick(overflow);
        const command = findChild(overflow.menuContent, "trustCommand");
        mouseClick(command);
        compare(handoffs, 1);
        verify(overflow.opened);
        verify(command.pending);
        compare(command.label.text, "Trust");
        tryCompare(command.label, "text", "Trusting…");
        mouseClick(command);
        command.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(handoffs, 1);
        verify(overflow.handleEscape());
        verify(overflow.activeFocus);
        verify(commandBusy);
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
