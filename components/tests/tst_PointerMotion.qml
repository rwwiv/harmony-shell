import QtQuick
import QtTest
import ".." as Shared

Item {
    id: fixture
    width: 400
    height: 220
    Component {
        id: buttonComponent
        Shared.PopupActionRow {
            x: 20
            y: 20
            text: "Action"
            width: 180
        }
    }
    TestCase {
        name: "PointerMotion"
        when: windowShown
        function test_hover_fades_without_changing_geometry_and_reverses() {
            mouseMove(fixture, 390, 200);
            const button = createTemporaryObject(buttonComponent, fixture);
            verify(waitForRendering(button));
            const resting = button.background.color;
            const height = button.height;
            mouseMove(button, 20, 15);
            verify(button.hovered);
            verify(button.background.color !== Shared.PopupStyle.buttonHover);
            tryCompare(button.background, "color", Shared.PopupStyle.buttonHover);
            compare(button.height, height);
            mouseMove(fixture, 390, 200);
            mouseMove(button, 20, 15);
            tryCompare(button.background, "color", Shared.PopupStyle.buttonHover);
            mouseMove(fixture, 390, 200);
            tryCompare(button.background, "color", resting);
        }
        function test_focus_disabled_and_opt_out_feedback_is_immediate() {
            mouseMove(fixture, 390, 200);
            const button = createTemporaryObject(buttonComponent, fixture);
            button.forceActiveFocus(Qt.TabFocusReason);
            compare(button.background.color, Shared.PopupStyle.buttonFocus);
            button.enabled = false;
            compare(button.background.color, Shared.PopupStyle.disabledFill);
            button.animationsEnabled = false;
            button.enabled = true;
            fixture.forceActiveFocus();
            verify(waitForRendering(button));
            mouseMove(button, 20, 15);
            compare(button.background.color, Shared.PopupStyle.buttonHover);
        }
        function test_keyboard_focus_interrupts_pointer_fade_without_delayed_overwrite() {
            mouseMove(fixture, 390, 200);
            const button = createTemporaryObject(buttonComponent, fixture);
            verify(waitForRendering(button));
            mouseMove(button, 20, 15);
            button.forceActiveFocus(Qt.TabFocusReason);
            compare(button.background.color, Shared.PopupStyle.buttonFocus);
            wait(100);
            compare(button.background.color, Shared.PopupStyle.buttonFocus);
            button.enabled = false;
            compare(button.background.color, Shared.PopupStyle.disabledFill);
        }
    }
}
