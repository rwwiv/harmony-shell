import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style

Item {
    id: fixture

    width: 400
    height: 400

    Component {
        id: modelComponent

        Column {
            id: model

            width: 328
            property bool expanded: false
            property alias trigger: trigger
            property alias reveal: reveal
            property alias interior: interior

            Shared.PopupDisclosure {
                id: trigger

                text: "Details"
                expanded: model.expanded
                onClicked: model.expanded = !model.expanded
            }
            Shared.ExpandingSection {
                id: reveal

                width: parent.width
                expanded: model.expanded
                focusTarget: trigger
                Controls.Button {
                    id: interior

                    text: "Interior"
                }
            }
        }
    }

    TestCase {
        name: "PopupDisclosure"
        when: windowShown

        function makeModel() {
            const model = createTemporaryObject(modelComponent, fixture);
            verify(model !== null);
            verify(waitForRendering(model));
            return model;
        }

        function test_glyph_swaps_on_frame_without_rotation() {
            const model = makeModel();
            const trigger = model.trigger;
            const chevron = findChild(trigger, "disclosureChevron");
            verify(chevron !== null);
            compare(chevron.kind, "down");
            compare(chevron.rotation, 0);
            compare(trigger.Accessible.name, "Details");
            verify(trigger.Accessible.checkable);
            verify(!trigger.Accessible.checked);
            model.expanded = true;
            compare(chevron.kind, "up");
            compare(chevron.rotation, 0);
            verify(trigger.Accessible.checked);
            model.expanded = false;
            compare(chevron.kind, "down");
            compare(chevron.rotation, 0);
            verify(!trigger.Accessible.checked);
        }

        function test_content_edge_and_heading_style() {
            const model = makeModel();
            const trigger = model.trigger;
            compare(trigger.label.mapToItem(trigger, 0, 0).x, 0);
            compare(trigger.background.x, -Style.popupQuietPaintInsetX);
            compare(trigger.background.width, trigger.width + 2 * Style.popupQuietPaintInsetX);
            compare(trigger.label.color, Shared.PopupStyle.foreground);
            compare(trigger.font.pixelSize, Style.contentSize);
            compare(trigger.font.weight, Font.Normal);
            trigger.heading = true;
            compare(trigger.font.pixelSize, Style.groupHeadingSize);
            compare(trigger.font.weight, Style.groupHeadingWeight);
            compare(trigger.label.color, Shared.PopupStyle.foreground);
        }

        function test_focus_restore_keeps_modality_data() {
            return [
                {
                    tag: "keyboard",
                    reason: Qt.TabFocusReason,
                    keyboard: true
                },
                {
                    tag: "pointer",
                    reason: Qt.MouseFocusReason,
                    keyboard: false
                }
            ];
        }

        function test_focus_restore_keeps_modality(data) {
            const model = makeModel();
            model.expanded = true;
            tryCompare(model.reveal, "animating", false);
            model.interior.forceActiveFocus(data.reason);
            verify(model.interior.activeFocus);
            model.expanded = false;
            verify(model.trigger.activeFocus);
            compare(model.trigger.visualFocus, data.keyboard);
            verify(!model.interior.enabled);
        }
    }
}
