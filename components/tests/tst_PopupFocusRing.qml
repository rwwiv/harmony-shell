import QtQuick
import QtQuick.Controls.Basic
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style

TestCase {
    id: suite
    name: "PopupFocusRing"
    when: windowShown
    visible: true
    width: 300
    height: 200
    Component {
        id: targetFactory
        Button {
            width: 40
            height: 28
            Shared.PopupFocusRing {
                targetRadius: 6
            }
        }
    }
    function test_outset_inset_circle_and_modality() {
        const target = createTemporaryObject(targetFactory, suite);
        verify(waitForRendering(target));
        const ring = findChild(target, "popupFocusRing");
        verify(!ring.visible);
        target.forceActiveFocus(Qt.TabFocusReason);
        verify(ring.visible);
        compare(ring.x, -4);
        compare(ring.y, -4);
        compare(ring.width, 48);
        compare(ring.height, 36);
        compare(ring.radius, 10);
        compare(ring.border.width, 2);
        compare(ring.border.color, Style.focusRingColor);
        compare(ring.color.a, 0);
        target.height = 40;
        ring.targetRadius = 20;
        compare(ring.radius, ring.width / 2);
        ring.inset = true;
        compare(ring.x, 1);
        compare(ring.width, 38);
        compare(ring.height, 38);
        compare(ring.radius, 19);
        ring.targetRadius = 0;
        compare(ring.radius, 0);
        suite.forceActiveFocus();
        target.forceActiveFocus(Qt.MouseFocusReason);
        verify(!ring.visible);
        ring.active = true;
        verify(ring.visible);
        ring.active = false;
        verify(!ring.visible);
    }
    Component {
        id: iconFactory
        Shared.PopupIconButton {
            x: 30
            y: 60
            name: "More actions"
            tooltipSuppressed: true
        }
    }
    Component {
        id: switchFactory
        Shared.PopupSwitch {
            x: 90
            y: 60
            value: true
        }
    }
    function test_icon_and_switch_ring_their_paint_not_target() {
        const icon = createTemporaryObject(iconFactory, suite);
        const toggle = createTemporaryObject(switchFactory, suite);
        icon.forceActiveFocus(Qt.TabFocusReason);
        const iconRing = findChild(icon, "popupFocusRing");
        verify(iconRing.visible);
        compare(iconRing.width, 40);
        compare(iconRing.radius, 20);
        toggle.forceActiveFocus(Qt.TabFocusReason);
        const ring = findChild(toggle, "popupFocusRing");
        verify(ring.visible);
        compare(ring.parent.objectName, "switchTrack");
        compare(ring.width, 40);
        compare(ring.height, 26);
        compare(ring.radius, 13);
        verify(!iconRing.visible);
    }
}
