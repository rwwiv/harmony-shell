import QtQuick
import QtTest
import ".."
import "../assets/icons" as Icons
import "../AudioIcons.js" as AudioIcons

TestCase {
    id: testCase
    name: "LauncherButton"
    visible: true
    when: windowShown
    width: 160
    height: 80
    Component {
        id: fixture
        LauncherButton {
            centerPitch: 38
            animationsEnabled: false
        }
    }
    SignalSpy {
        id: actionSpy
        signalName: "actionRequested"
    }
    function cleanup() {
        Icons.IconStyle.heavy = false;
        actionSpy.target = null;
        actionSpy.clear();
    }
    function test_glyph_forms_and_name() {
        const button = createTemporaryObject(fixture, testCase);
        compare(button.Accessible.name, "Launcher");
        compare(button.Accessible.description, "Launcher");
        compare(button.width, 38);
        compare(button.height, 28);
        const custom = findChild(button, "launcherCustomIcon");
        const heavy = findChild(button, "heavyIcon");
        const font = findChild(button, "launcherFontIcon");
        verify(custom.visible);
        compare(custom.kind, "search");
        verify(!heavy.visible && !font.visible);
        Icons.IconStyle.heavy = true;
        verify(heavy.visible);
        compare(heavy.kind, "search");
        compare(heavy.contours.length, 2);
        verify(!custom.visible && !font.visible);
        compare(button.width, 38);
        Icons.IconStyle.heavy = false;
        for (const profile of ["waybar", "material", "fontawesome", "tabler", "symbols"]) {
            button.iconProfile = profile;
            verify(font.visible && !custom.visible && !heavy.visible);
            compare(font.text, AudioIcons.utility("search", profile));
            verify(font.text.length > 0);
            compare(font.fontFamily, AudioIcons.fontFamily(profile));
            compare(font.fontSize, AudioIcons.fontSize(false, profile));
            compare(font.fontAxes, AudioIcons.axes(profile));
            compare(button.width, 38);
        }
    }
    function test_explicit_activation_requests_same_launcher_without_hover_dispatch() {
        const button = createTemporaryObject(fixture, testCase);
        actionSpy.target = button;
        mouseMove(button, button.width / 2, button.height / 2);
        button.forceActiveFocus(Qt.TabFocusReason);
        compare(actionSpy.count, 0);
        mouseClick(button);
        for (const key of [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space])
            keyClick(key);
        compare(actionSpy.count, 4);
        for (const args of actionSpy.signalArguments)
            compare(args[0], ["harmony-launcher"]);
        button.activateKey({
            accepted: false,
            isAutoRepeat: true
        });
        mouseClick(button, button.width / 2, button.height / 2, Qt.RightButton);
        compare(actionSpy.count, 4);
    }
}
