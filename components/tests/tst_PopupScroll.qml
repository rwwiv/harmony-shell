import QtQuick
import QtTest
import ".."

TestCase {
    name: "PopupScroll"
    when: windowShown
    width: 400
    height: 400
    visible: true

    PanelPopupFrame {
        id: frame
        width: 300
        height: 200
        contentComponent: Component {
            Item {
                implicitHeight: 1600
            }
        }
    }

    function init() {
        frame.visible = true;
        frame.resetScroll();
    }

    function test_shared_controller_reset_and_close_stop_momentum() {
        const viewport = findChild(frame, "popupViewport");
        const scroll = findChild(frame, "popupTouchpadScrollController");
        compare(scroll.flickable, viewport);
        compare(scroll.speed, 3.5);
        compare(scroll.wheelStep, 0);
        compare(scroll.wheelAnimationDuration, 0);
        viewport.contentY = 100;
        scroll.velocity = 500;
        scroll.momentum.running = true;
        frame.resetScroll();
        compare(viewport.contentY, 0);
        verify(!scroll.momentumActive);
        scroll.velocity = 500;
        scroll.momentum.running = true;
        frame.visible = false;
        verify(!scroll.momentumActive);
    }

    function test_mouse_wheel_scrolls_both_directions() {
        const viewport = findChild(frame, "popupViewport");
        mouseWheel(viewport, 10, 10, 0, -120);
        tryVerify(() => viewport.contentY > 0);
        wait(400);
        const position = viewport.contentY;
        mouseWheel(viewport, 10, 10, 0, 120);
        tryVerify(() => viewport.contentY < position);
    }

    Component {
        id: shiftedList
        ListView {
            id: shiftedViewport
            width: 300
            height: 200
            model: ListModel {}
            delegate: Item {
                width: 300
                height: 50
            }
            TouchpadScrollController {
                objectName: "shiftedScroll"
                flickable: shiftedViewport
                wheelStep: 84
                wheelAnimationDuration: 220
            }
        }
    }

    function test_wheel_bounds_follow_nonzero_origin_and_resize_cancels() {
        const viewport = createTemporaryObject(shiftedList, this);
        for (let i = 0; i < 40; ++i)
            viewport.model.append({
                label: "row"
            });
        viewport.forceLayout();
        viewport.contentY = 500;
        viewport.forceLayout();
        viewport.model.remove(0, 4);
        viewport.forceLayout();
        verify(viewport.originY !== 0);
        const scroll = findChild(viewport, "shiftedScroll");
        viewport.contentY = viewport.originY + 1;
        scroll.stepWheel(84);
        wait(260);
        compare(viewport.contentY, viewport.originY);
        const bottom = viewport.originY + viewport.contentHeight - viewport.height;
        viewport.contentY = bottom - 1;
        scroll.stepWheel(-84);
        wait(260);
        compare(viewport.contentY, bottom);
        viewport.contentY = viewport.originY;
        scroll.stepWheel(-84);
        wait(50);
        viewport.height += 10;
        const position = viewport.contentY;
        wait(260);
        compare(viewport.contentY, position);
    }
}
