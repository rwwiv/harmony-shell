import QtQuick
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style

Item {
    id: fixture
    width: 400
    height: 600

    Component {
        id: frameComponent
        Shared.PanelPopupFrame {
            contentComponent: Component {
                Column {
                    id: model
                    property bool expanded: false
                    property bool acceptRequests: true
                    spacing: 12
                    Shared.PopupHeader {
                        objectName: "header"
                        width: parent.width
                        title: "Heading"
                    }
                    Shared.PopupActionRow {
                        id: trigger
                        objectName: "trigger"
                        text: "Details"
                        compact: true
                        disclosure: true
                        expanded: model.expanded
                        onClicked: if (model.acceptRequests)
                            model.expanded = !model.expanded
                        trailingComponent: Component {
                            Item {
                                implicitWidth: 14
                                implicitHeight: 14
                            }
                        }
                    }
                    Shared.ExpandingSection {
                        objectName: "reveal"
                        width: parent.width
                        expanded: model.expanded
                        focusTarget: trigger
                        Shared.VolumeSlider {
                            objectName: "slider"
                            width: parent.width
                            implicitHeight: 100
                            value: 0.5
                        }
                    }
                    Shared.PopupActionRow {
                        objectName: "footer"
                        width: parent.width
                        text: "Action"
                    }
                }
            }
        }
    }

    TestCase {
        name: "ExpandingSection"
        when: windowShown

        function makeFrame() {
            const frame = createTemporaryObject(frameComponent, fixture);
            verify(frame !== null);
            verify(waitForRendering(frame));
            return frame;
        }

        function test_compact_geometry_controlled_state_and_pointer_focus() {
            const frame = makeFrame();
            const model = frame.menu;
            const button = findChild(model, "trigger");
            compare(button.height, 24);
            compare(button.font.pixelSize, 13);
            compare(button.topPadding, 4);
            compare(button.bottomPadding, 4);
            compare(button.leftPadding, 0);
            compare(button.rightPadding, 0);
            compare(button.width, button.implicitWidth);
            verify(button.width < model.width / 2);
            compare(button.label.width, button.label.implicitWidth);
            const trailing = button.contentItem.children[1];
            compare(trailing.x - button.label.width, 8);
            compare(button.checkable, false);
            compare(button.Accessible.name, "Details");
            mouseMove(fixture, 390, 590);
            compare(button.background.color, "#00000000");
            model.acceptRequests = false;
            mouseClick(button, 20, 12);
            verify(!button.expanded && !button.Accessible.checked);
            mouseMove(button, 20, 12);
            tryCompare(button, "hovered", true);
            compare(button.background.color.a, 0);
            tryCompare(button, "textColor", Shared.PopupStyle.quietHoverText);
            mouseMove(fixture, 390, 590);
            tryCompare(button, "hovered", false);
            verify(!button.visualFocus);
            tryCompare(button.background, "color", "#00000000");
            model.acceptRequests = true;
            keyClick(Qt.Key_Tab);
            keyClick(Qt.Key_Backtab);
            verify(button.visualFocus);
            keyClick(Qt.Key_Space);
            verify(model.expanded && button.Accessible.checked);
            keyClick(Qt.Key_Space);
            verify(!model.expanded && button.visualFocus);
            compare(button.background.color, Shared.PopupStyle.quietFocus);
        }

        function test_initial_zero_intermediate_height_and_static_frame_header() {
            const frame = makeFrame();
            const model = frame.menu;
            const reveal = findChild(model, "reveal");
            const header = findChild(model, "header");
            const trigger = findChild(model, "trigger");
            const slider = findChild(model, "slider");
            compare(reveal.height, 0);
            verify(!reveal.visible && !slider.enabled && !slider.visible);
            const y = trigger.y;
            model.expanded = true;
            tryVerify(() => reveal.height > 0 && reveal.height < reveal.contentHeight);
            verify(reveal.clip);
            verify(slider.parent.opacity > 0 && slider.parent.opacity < 1);
            compare(header.opacity, 1);
            compare(trigger.opacity, 1);
            compare(trigger.y, y);
            compare(frame.opacity, 1);
            compare(frame.scale, 1);
            tryCompare(reveal, "animating", false);
            compare(reveal.height, 100);
            compare(frame.height, model.implicitHeight + 32);
            model.expanded = false;
            verify(!slider.enabled);
            tryVerify(() => reveal.height > 0 && reveal.height < 100);
            model.expanded = true;
            tryCompare(reveal, "animating", false);
            compare(reveal.height, 100);
            compare(findChild(model, "slider"), slider);
            slider.implicitHeight = 180;
            tryVerify(() => reveal.height > 100 && reveal.height < 180);
            tryCompare(reveal, "animating", false);
            compare(reveal.height, 180);
            model.expanded = false;
            tryCompare(reveal, "animating", false);
            compare(reveal.height, 0);
            verify(!slider.visible);
        }

        function test_gentle_coordinated_motion_reverses_without_reset_and_optout_settles() {
            const frame = makeFrame();
            const model = frame.menu;
            const reveal = findChild(model, "reveal");
            const slider = findChild(model, "slider");
            compare(Style.disclosureMotionDuration, 180);
            model.expanded = true;
            wait(45);
            // At one quarter, InOutCubic is 0.0625, not OutCubic's 0.578125.
            // Allow frame scheduling jitter without accepting the old fast start.
            verify(reveal.height > 0 && reveal.height < 30);
            fuzzyCompare(slider.parent.opacity, reveal.height / reveal.contentHeight, 0.02);
            const openingHeight = reveal.height;
            const openingOpacity = slider.parent.opacity;
            model.expanded = false;
            compare(reveal.height, openingHeight);
            compare(slider.parent.opacity, openingOpacity);
            verify(!slider.enabled);
            wait(45);
            verify(reveal.height > 0 && reveal.height < openingHeight);
            const closingHeight = reveal.height;
            model.expanded = true;
            compare(reveal.height, closingHeight);
            verify(slider.enabled);
            tryCompare(reveal, "animating", false);
            compare(reveal.height, 100);
            compare(slider.parent.opacity, 1);
            model.expanded = false;
            wait(45);
            verify(reveal.animating && reveal.visible);
            reveal.animationsEnabled = false;
            compare(reveal.height, 0);
            compare(slider.parent.opacity, 0);
            verify(!reveal.animating && !reveal.visible && !slider.enabled);
            compare(findChild(model, "slider"), slider);
            model.expanded = true;
            compare(reveal.height, 100);
            compare(slider.parent.opacity, 1);
            verify(!reveal.animating);
        }

        function test_collapse_preserves_focus_modality_data() {
            return [
                {
                    tag: "mouse",
                    reason: Qt.MouseFocusReason,
                    keyboard: false
                },
                {
                    tag: "keyboard",
                    reason: Qt.TabFocusReason,
                    keyboard: true
                }
            ];
        }
        function test_collapse_preserves_focus_modality(data) {
            const frame = makeFrame();
            const model = frame.menu;
            const reveal = findChild(model, "reveal");
            const trigger = findChild(model, "trigger");
            model.expanded = true;
            tryCompare(reveal, "animating", false);
            findChild(model, "slider").forceActiveFocus(data.reason);
            model.expanded = false;
            verify(trigger.activeFocus);
            compare(trigger.visualFocus, data.keyboard);
            verify(!trigger.down);
        }
        function test_collapse_evacuates_only_interior_focus_and_reopen_keeps_controls() {
            const frame = makeFrame();
            const model = frame.menu;
            const reveal = findChild(model, "reveal");
            const button = findChild(model, "trigger");
            const slider = findChild(model, "slider");
            const footer = findChild(model, "footer");
            model.expanded = true;
            tryCompare(reveal, "animating", false);
            slider.forceActiveFocus(Qt.TabFocusReason);
            verify(slider.activeFocus);
            model.expanded = false;
            verify(button.activeFocus);
            verify(!slider.enabled);
            keyClick(Qt.Key_Tab);
            verify(footer.activeFocus, "closing content must leave tab chain immediately");
            model.expanded = true;
            tryCompare(reveal, "animating", false);
            verify(footer.activeFocus, "reopen must not steal focus");
            compare(findChild(model, "slider"), slider);
            model.expanded = false;
            verify(footer.activeFocus, "external collapse must not steal outside focus");
            tryCompare(reveal, "animating", false);
            reveal.animationsEnabled = false;
            model.expanded = true;
            compare(reveal.height, 100);
            verify(!reveal.animating);
            model.expanded = false;
            compare(reveal.height, 0);
        }
    }
}
