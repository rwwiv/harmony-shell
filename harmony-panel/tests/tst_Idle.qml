import ".."
import QtQuick
import QtTest

TestCase {
    id: testCase

    function test_inversion_and_stable_envelope() {
        const button = createTemporaryObject(buttonComponent, testCase);
        for (const state of [null, false, true]) {
            button.inhibited = state;
            compare(button.implicitWidth, 40);
            compare(button.layoutBounds.width, 18);
            compare(button.loadedContent.layoutBounds, Qt.rect(0, 0, 18, 18));
            compare(button.loadedContent.inhibited, state);
            compare(button.inverted, state === true);
            compare(button.hint, state === null ? "Idle inhibition unavailable" : state ? "Idle lock and sleep disabled" : "Idle lock and sleep enabled");
        }
    }

    function test_eye_raster_distinguishes_known_and_unknown_states() {
        if (GraphicsInfo.api === GraphicsInfo.Software)
            skip("Requires RHI curve rendering");

        const icon = createTemporaryObject(iconComponent, testCase, {
            "inhibited": true
        });
        verify(waitForRendering(icon));
        const open = grabImage(icon);
        verify(open.red(4, 8) > 220, "almond interior is solid");
        verify(open.red(9, 6) < 80, "iris counter stays open");
        verify(open.red(9, 9) > 100, "pupil stays solid");
        verify(open.red(3, 3) < 80, "inhibited eye has no slash");
        icon.inhibited = false;
        verify(waitForRendering(icon));
        const closed = grabImage(icon);
        verify(closed.red(3, 3) < 80, "closed lid has no slash");
        verify(closed.red(9, 11) > 100, "closed lid curves down");
        icon.inactiveStyle = "slashed";
        verify(waitForRendering(icon));
        const slashed = grabImage(icon);
        verify(!slashed.equals(closed), "disabled variants differ");
        verify(slashed.red(3, 3) > 100, "slashed style restores eye-off slash");
        verify(slashed.red(9, 9) > 100, "slash crosses eye center");
        icon.inhibited = true;
        verify(waitForRendering(icon));
        verify(grabImage(icon).equals(open), "style never changes active eye");
        icon.inhibited = false;
        icon.inactiveStyle = "unrecognized";
        verify(waitForRendering(icon));
        verify(grabImage(icon).equals(closed), "invalid style falls back to closed");
        icon.inhibited = null;
        verify(waitForRendering(icon));
        const unknown = grabImage(icon);
        verify(unknown.red(1, 9) < 80, "unknown state does not show eye outline");
        verify(unknown.red(9, 13) > 100, "unknown state retains question mark");
        icon.inactiveStyle = "slashed";
        verify(grabImage(icon).equals(unknown), "style never changes unknown state");
    }

    function test_inhibited_eye_keeps_inverted_raster() {
        if (GraphicsInfo.api === GraphicsInfo.Software)
            skip("Requires RHI curve rendering");

        const button = createTemporaryObject(buttonComponent, testCase, {
            "inhibited": true
        });
        verify(waitForRendering(button));
        const image = grabImage(button);
        compare(button.loadedContent.color, "#4a4a4a");
        verify(image.red(10, 1) > 200, "active tile stays light");
        const origin = button.loadedContent.mapToItem(button, 0, 0);
        verify(image.red(origin.x + 4, origin.y + 8) < 100, "solid eye stays dark on active tile");
        verify(image.red(origin.x + 9, origin.y + 6) > 200, "iris counter reveals active tile");
    }

    function test_explicit_actions_require_known_idle_state() {
        const button = createTemporaryObject(buttonComponent, testCase);
        spy.target = button;
        spy.clear();
        mouseClick(button, 5, 5, Qt.RightButton);
        compare(spy.count, 0);
        button.inhibited = false;
        mouseClick(button, 5, 5, Qt.RightButton);
        compare(spy.count, 1);
        button.busy = true;
        mouseClick(button, 5, 5, Qt.RightButton);
        compare(spy.count, 1);
    }

    function test_menu_never_optimistically_changes_state() {
        const menu = createTemporaryObject(menuComponent, testCase);
        const action = findChild(menu, "idleToggle");
        const header = findChild(menu, "idleHeader");
        compare(header.title, "Keep awake");
        compare(header.titleLabel.font.pixelSize, 18);
        compare(menu.popupRadius, 8);
        compare(action.background.radius, 4);
        verify(!action.enabled);
        menu.inhibited = false;
        compare(action.text, "Inhibit idle lock and sleep");
        spy.target = menu;
        spy.clear();
        mouseClick(action);
        compare(spy.count, 1);
        compare(menu.inhibited, false);
        menu.inhibited = true;
        compare(action.text, "Enable idle lock and sleep");
        menu.busy = true;
        verify(!action.enabled);
    }

    name: "Idle"
    visible: true
    when: windowShown
    width: 400
    height: 400

    Component {
        id: buttonComponent

        IdleButton {
            animationsEnabled: false
        }
    }

    Component {
        id: menuComponent

        IdleMenu {}
    }

    Component {
        id: iconComponent

        Rectangle {
            property alias inhibited: icon.inhibited
            property alias inactiveStyle: icon.inactiveStyle

            width: 18
            height: 18
            color: "black"

            IdleIcon {
                id: icon
                animationsEnabled: false

                color: "white"
            }
        }
    }

    SignalSpy {
        id: spy

        signalName: "toggleRequested"
    }
}
