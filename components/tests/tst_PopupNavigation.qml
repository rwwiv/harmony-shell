import QtQuick
import QtTest
import ".." as Shared

TestCase {
    id: testCase
    name: "PopupNavigation"
    when: windowShown
    width: 360
    height: 300
    visible: true
    Component {
        id: navigation
        Shared.PopupNavigation {
            width: 328
            text: "Settings"
            animationsEnabled: false
        }
    }
    SignalSpy {
        id: clicks
        signalName: "clicked"
    }
    function test_geometry_and_activation() {
        const button = createTemporaryObject(navigation, testCase);
        clicks.target = button;
        verify(waitForRendering(button));
        compare(button.height, 49);
        compare(button.background.y, 13);
        compare(button.background.height, 32);
        compare(button.height - button.separatorSpace, 40);
        compare(button.label.mapToItem(button, 0, 0).x, 0);
        const divider = findChild(button, "navigationSeparator");
        compare(divider.y, 4);
        compare(divider.x, 12);
        verify(divider.y + divider.height < button.background.y);
        button.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(clicks.count, 1);
        keyClick(Qt.Key_Space);
        compare(clicks.count, 2);
        mouseClick(button, 20, button.height - 1);
        compare(clicks.count, 3);
        button.enabled = false;
        mouseClick(button, 20, 20);
        compare(clicks.count, 3);
        button.separator = false;
        compare(button.height, 40);
        compare(button.background.y, 4);
        verify(!divider.visible);
    }
    function test_wrapped_label_stays_inside_target() {
        const button = createTemporaryObject(navigation, testCase, {
            width: 130,
            text: "A long settings destination with wrapping"
        });
        verify(waitForRendering(button));
        verify(button.height > 49);
        verify(button.label.mapToItem(button, 0, button.label.height).y <= button.height - button.bottomPadding);
        verify(button.label.mapToItem(button, button.label.width, 0).x <= button.width - button.rightPadding);
        compare(button.background.height, button.height - button.separatorSpace - 8);
        verify(button.label.mapToItem(button.background, 0, 0).y >= 2);
        verify(button.label.mapToItem(button.background, 0, button.label.height).y <= button.background.height - 2);
    }
}
