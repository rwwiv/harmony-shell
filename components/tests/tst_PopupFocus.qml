import QtQuick
import QtQuick.Controls.Basic
import QtTest
import ".."

TestCase {
    id: testCase
    name: "PopupFocus"
    when: windowShown
    width: 400
    height: 400
    visible: true

    Component {
        id: fixture
        PanelPopupFrame {
            width: 300
            height: 200
            animationsEnabled: false
            contentComponent: Component {
                Column {
                    property real gap: 360
                    property real trailingRoom: 0
                    Button {
                        objectName: "first"
                        width: parent.width
                        height: 40
                        text: "First"
                    }
                    Item {
                        width: 1
                        height: parent.gap
                    }
                    Item {
                        width: parent.width
                        height: 80
                        Button {
                            objectName: "last"
                            y: 8
                            width: parent.width / 1.25
                            height: 48
                            scale: 1.25
                            transformOrigin: Item.TopLeft
                            text: "Last"
                        }
                    }
                    Item {
                        width: 1
                        height: parent.trailingRoom
                    }
                }
            }
        }
    }

    Component {
        id: nestedFixture
        PanelPopupFrame {
            width: 300
            height: 220
            animationsEnabled: false
            contentComponent: Component {
                Column {
                    Button {
                        objectName: "first"
                        width: parent.width
                        height: 40
                        text: "First"
                    }
                    ScrollView {
                        objectName: "nestedScrollView"
                        width: parent.width
                        height: 120
                        padding: 8
                        Flickable {
                            id: inner
                            objectName: "inner"
                            clip: true
                            contentWidth: width
                            contentHeight: 700
                            Button {
                                objectName: "nestedFirst"
                                width: parent.width
                                height: 40
                                text: "Inner first"
                            }
                            Button {
                                objectName: "nestedLast"
                                y: 650
                                width: parent.width
                                height: 40
                                text: "Inner last"
                            }
                            TouchpadScrollController {
                                objectName: "innerController"
                                flickable: inner
                            }
                        }
                    }
                    Item {
                        width: 1
                        height: 500
                    }
                }
            }
        }
    }

    function visibleBounds(item, viewport) {
        const bounds = item.mapToItem(viewport, Qt.rect(0, 0, item.width, item.height));
        verify(bounds.y >= -0.01, "top clipped: " + bounds.y);
        verify(bounds.y + bounds.height <= viewport.height + 0.01, "bottom clipped: " + (bounds.y + bounds.height));
    }

    Component {
        id: listFixture
        PanelPopupFrame {
            width: 300
            height: 200
            animationsEnabled: false
            contentComponent: Component {
                Item {
                    implicitHeight: 168
                    ListView {
                        objectName: "list"
                        anchors.fill: parent
                        clip: true
                        topMargin: 7
                        bottomMargin: 11
                        cacheBuffer: 2000
                        model: ListModel {}
                        delegate: Button {
                            required property int index
                            width: ListView.view.width
                            height: 40
                            text: "Row " + index
                        }
                    }
                }
            }
        }
    }

    Component {
        id: expandingFixture
        PanelPopupFrame {
            width: 300
            height: 200
            contentComponent: Component {
                Column {
                    property alias expanded: section.expanded
                    Button {
                        objectName: "first"
                        width: parent.width
                        height: 40
                        text: "Disclosure"
                    }
                    ExpandingSection {
                        id: section
                        width: parent.width
                        Item {
                            width: 1
                            height: 350
                        }
                    }
                    Button {
                        objectName: "last"
                        width: parent.width
                        height: 40
                        text: "Footer"
                    }
                }
            }
        }
    }

    function createFrame(component) {
        const frame = createTemporaryObject(component, testCase);
        wait(30);
        return frame;
    }

    function test_tab_reveals_mapped_bounds_and_backtab_returns_top() {
        const frame = createFrame(fixture);
        const viewport = findChild(frame, "popupViewport");
        const first = findChild(frame, "first");
        const last = findChild(frame, "last");
        first.forceActiveFocus(Qt.TabFocusReason);
        wait(0);
        compare(viewport.contentY, 0);
        keyClick(Qt.Key_Tab);
        tryCompare(last, "activeFocus", true);
        tryVerify(() => viewport.contentY > 0);
        visibleBounds(last, viewport);
        verify(viewport.contentY <= viewport.originY + viewport.contentHeight - viewport.height);
        keyClick(Qt.Key_Backtab);
        tryCompare(first, "activeFocus", true);
        tryCompare(viewport, "contentY", viewport.originY);
        visibleBounds(first, viewport);
    }

    function test_visible_focus_does_not_jump_or_acquire_focus() {
        testCase.forceActiveFocus();
        const frame = createFrame(fixture);
        wait(0);
        verify(testCase.activeFocus);
        const viewport = findChild(frame, "popupViewport");
        const last = findChild(frame, "last");
        const fade = findChild(frame, "viewportFade");
        verify(fade !== null);
        verify(fade.revealInset > 0);
        // Leave enough trailing room to test clearance independently of end clamping.
        const originalHeight = viewport.contentHeight;
        frame.loadedContent.trailingRoom = fade.revealInset;
        tryCompare(viewport, "contentHeight", originalHeight + fade.revealInset);
        verify(testCase.activeFocus);
        viewport.contentY = 300;
        const bottom = last.mapToItem(viewport, 0, last.height).y;
        const expected = viewport.contentY + Math.max(0, bottom - (viewport.height - fade.revealInset));
        last.forceActiveFocus(Qt.TabFocusReason);
        wait(0);
        visibleBounds(last, viewport);
        compare(viewport.contentY, expected);
        compare(last.mapToItem(viewport, 0, last.height).y, viewport.height - fade.revealInset);
        testCase.forceActiveFocus();
        last.forceActiveFocus(Qt.TabFocusReason);
        wait(0);
        compare(viewport.contentY, expected, "Already clear of the ramp stays stationary");
    }

    function test_layout_growth_reveals_existing_keyboard_focus() {
        const frame = createFrame(fixture);
        const viewport = findChild(frame, "popupViewport");
        const last = findChild(frame, "last");
        last.forceActiveFocus(Qt.TabFocusReason);
        wait(0);
        frame.menu.gap += 150;
        tryVerify(() => viewport.contentY > 400);
        visibleBounds(last, viewport);
        frame.menu.gap = 0;
        tryCompare(viewport, "contentY", 0);
        visibleBounds(last, viewport);
    }

    function test_expansion_animation_keeps_focused_footer_visible() {
        const frame = createFrame(expandingFixture);
        const viewport = findChild(frame, "popupViewport");
        const last = findChild(frame, "last");
        findChild(frame, "first").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        tryCompare(last, "activeFocus", true);
        frame.menu.expanded = true;
        wait(80);
        visibleBounds(last, viewport);
        wait(120);
        visibleBounds(last, viewport);
        verify(viewport.contentY > 0);
        verify(last.activeFocus);
    }

    function test_pointer_scroll_and_mouse_focus_do_not_follow_layout() {
        const frame = createFrame(fixture);
        const viewport = findChild(frame, "popupViewport");
        const last = findChild(frame, "last");
        last.forceActiveFocus(Qt.TabFocusReason);
        wait(30);
        viewport.contentY = 0;
        wait(30);
        compare(viewport.contentY, 0);
        findChild(frame, "first").forceActiveFocus(Qt.MouseFocusReason);
        last.forceActiveFocus(Qt.MouseFocusReason);
        wait(0);
        visibleBounds(last, viewport);
        const position = viewport.contentY;
        frame.menu.gap += 150;
        wait(30);
        compare(viewport.contentY, position);
    }

    function test_keyboard_transfer_stops_momentum_and_wheel_travel() {
        const frame = createFrame(fixture);
        const viewport = findChild(frame, "popupViewport");
        const scroll = findChild(frame, "popupTouchpadScrollController");
        findChild(frame, "first").forceActiveFocus(Qt.TabFocusReason);
        wait(0);
        scroll.wheelStep = 84;
        scroll.wheelAnimationDuration = 220;
        scroll.stepWheel(-84);
        scroll.velocity = -500;
        scroll.momentum.running = true;
        keyClick(Qt.Key_Tab);
        tryCompare(findChild(frame, "last"), "activeFocus", true);
        verify(!scroll.momentumActive);
        verify(!scroll.wheelAnimation.running);
        wait(0);
        const position = viewport.contentY;
        wait(260);
        compare(viewport.contentY, position);
    }

    function test_nested_scrollview_reveals_inside_first_without_outer_double_scroll() {
        const frame = createFrame(nestedFixture);
        const viewport = findChild(frame, "popupViewport");
        const inner = findChild(frame, "inner");
        const scroll = findChild(frame, "innerController");
        const first = findChild(frame, "nestedFirst");
        const last = findChild(frame, "nestedLast");
        first.forceActiveFocus(Qt.TabFocusReason);
        wait(0);
        scroll.velocity = -500;
        scroll.momentum.running = true;
        keyClick(Qt.Key_Tab);
        tryCompare(last, "activeFocus", true);
        tryVerify(() => inner.contentY > 0);
        verify(!scroll.momentumActive);
        visibleBounds(last, inner);
        visibleBounds(last, viewport);
        compare(viewport.contentY, 0);
        // Now the inner viewport itself is clipped by the outer frame.
        frame.height = 120;
        tryVerify(() => viewport.contentY > 0);
        visibleBounds(last, inner);
        visibleBounds(last, viewport);
    }

    function test_shifted_list_origin_and_scroll_margins() {
        const frame = createFrame(listFixture);
        const viewport = findChild(frame, "popupViewport");
        const list = findChild(frame, "list");
        for (let i = 0; i < 30; ++i)
            list.model.append({
                label: "row"
            });
        list.forceLayout();
        list.contentY = 400;
        list.forceLayout();
        list.model.remove(0, 4);
        list.forceLayout();
        verify(list.originY !== 0);
        const first = list.itemAtIndex(0);
        const last = list.itemAtIndex(list.count - 1);
        verify(first);
        verify(last);
        first.forceActiveFocus(Qt.TabFocusReason);
        wait(30);
        visibleBounds(first, list);
        verify(list.contentY >= list.originY - list.topMargin);
        last.forceActiveFocus(Qt.TabFocusReason);
        wait(30);
        visibleBounds(last, list);
        visibleBounds(last, viewport);
        verify(list.contentY <= list.originY + list.contentHeight - list.height + list.bottomMargin);
        compare(viewport.contentY, 0);

        testCase.forceActiveFocus();
        viewport.topMargin = 9;
        viewport.bottomMargin = 13;
        frame.resetScroll();
        compare(viewport.contentY, viewport.originY - 9);
        viewport.contentY = -50;
        frame.clampScroll();
        compare(viewport.contentY, viewport.originY - 9);
        viewport.contentY = 100;
        frame.clampScroll();
        compare(viewport.contentY, viewport.originY + 13);
    }
}
