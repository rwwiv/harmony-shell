import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style

Item {
    id: fixture

    width: 500
    height: 500
    Text {
        id: applicationFontReference
        visible: false
    }

    Component {
        id: tooltipComponent

        Shared.PopupTooltip {}
    }

    Component {
        id: modelComponent

        Item {
            id: model

            width: 500
            height: 500
            property alias target: button
            property alias tooltip: tooltip
            property alias column: column

            Item {
                id: column

                x: 50
                width: 360
                height: 500
            }
            Controls.Button {
                id: button

                x: 200
                y: 200
                width: 32
                height: 32
                hoverEnabled: true
            }
            Shared.PopupTooltip {
                id: tooltip

                target: button
                host: model
                clampItem: column
                text: "More actions"
            }
        }
    }

    TestCase {
        name: "PopupTooltip"
        when: windowShown

        function makeModel() {
            const model = createTemporaryObject(modelComponent, fixture);
            verify(model !== null);
            mouseMove(fixture, 490, 490);
            verify(waitForRendering(model));
            return model;
        }

        function showByKeyboard(model) {
            model.target.forceActiveFocus(Qt.TabFocusReason);
            verify(model.tooltip.visible);
            compare(model.tooltip.opacity, 1);
        }
        function test_ui_text_inherits_application_and_explicit_popup_font() {
            const model = makeModel();
            model.tooltip.descriptionPlainText = "Description";
            model.tooltip.failurePlainText = "Failure";
            const label = findChild(model.tooltip.contentItem, "popupTooltipLabel");
            verify(label);
            const labels = [label, model.tooltip.descriptionLabel, model.tooltip.failureLabel];
            for (const item of labels) {
                compare(item.font.family, applicationFontReference.font.family);
                compare(item.font.pixelSize, 13);
            }
            model.tooltip.font.family = "serif";
            for (const item of labels)
                compare(item.font.family, model.tooltip.font.family);
        }

        function test_hover_delay_and_fade() {
            const model = makeModel();
            mouseMove(model.target, 16, 16);
            verify(model.target.hovered);
            wait(700);
            verify(!model.tooltip.visible);
            tryCompare(model.tooltip, "visible", true, 100);
            tryCompare(model.tooltip, "opacity", 1, Style.hoverMotionDuration + 100);
            mouseMove(fixture, 490, 490);
            verify(!model.tooltip.visible);
        }

        function test_keyboard_immediate_and_blur() {
            const model = makeModel();
            showByKeyboard(model);
            model.target.focus = false;
            verify(!model.tooltip.visible);
        }

        function test_leave_hides_even_with_keyboard_focus() {
            const model = makeModel();
            mouseMove(model.target, 16, 16);
            showByKeyboard(model);
            mouseMove(fixture, 490, 490);
            verify(model.target.visualFocus);
            verify(!model.tooltip.visible);
        }

        function test_keyboard_focus_finishes_running_hover_fade() {
            const model = makeModel();
            mouseMove(model.target, 16, 16);
            tryCompare(model.tooltip, "visible", true, 800);
            verify(model.tooltip.opacity < 1);
            showByKeyboard(model);
        }

        function test_press_hides_on_frame() {
            const model = makeModel();
            showByKeyboard(model);
            mousePress(model.target, 16, 16);
            verify(!model.tooltip.visible);
            mouseRelease(model.target, 16, 16);
            verify(!model.tooltip.visible);
        }

        function test_suppression_and_text_eligibility() {
            const model = makeModel();
            showByKeyboard(model);
            model.tooltip.suppressed = true;
            verify(!model.tooltip.visible);
            model.tooltip.suppressed = false;
            verify(model.tooltip.visible);
            model.target.text = "A visible command";
            verify(!model.tooltip.visible);
            model.tooltip.textElided = true;
            verify(model.tooltip.visible);
            model.tooltip.text = "";
            verify(!model.tooltip.visible);
        }

        function test_quiet_focus_clears_on_loss_and_hover_still_works() {
            const model = makeModel();
            model.tooltip.quietFocus = true;
            model.target.forceActiveFocus(Qt.TabFocusReason);
            verify(!model.tooltip.visible);
            mouseMove(model.target, 16, 16);
            wait(700);
            verify(!model.tooltip.visible);
            tryCompare(model.tooltip, "visible", true, 100);
            model.target.focus = false;
            verify(!model.tooltip.quietFocus);
            verify(!model.tooltip.visible);
            mouseMove(fixture, 490, 490);
            showByKeyboard(model);
        }

        function test_geometry_and_material() {
            const model = makeModel();
            showByKeyboard(model);
            const tooltip = model.tooltip;
            fuzzyCompare(tooltip.x + tooltip.width / 2, model.target.x + model.target.width / 2, 0.001);
            fuzzyCompare(tooltip.y + tooltip.height, model.target.y - Style.tooltipGap, 0.001);
            compare(tooltip.horizontalPadding, 8);
            compare(tooltip.verticalPadding, 4);
            compare(tooltip.background.radius, 4 * Shared.PopupStyle.cornerScale);
            compare(tooltip.background.color, Shared.PopupStyle.popupSurface);
            compare(tooltip.background.border.width, 1);
            compare(tooltip.background.border.color, Shared.PopupStyle.popupEdge);
            verify(findChild(tooltip.background, "popupShadow") !== null);
            compare(tooltip.label.font.pixelSize, 13);
            compare(tooltip.label.color, Shared.PopupStyle.foreground);
            compare(tooltip.label.wrapMode, Text.Wrap);
            compare(tooltip.label.elide, Text.ElideNone);
            verify(!tooltip.focus && !tooltip.modal && !tooltip.dim);
            compare(tooltip.popupType, Controls.Popup.Item);
            tooltip.placement = "below";
            fuzzyCompare(tooltip.y, model.target.y + model.target.height + 6, 0.001);
            tooltip.placement = "above";
            model.target.y = 8;
            fuzzyCompare(tooltip.y, model.target.y + model.target.height + 6, 0.001);
        }

        function test_wrap_and_column_clamp() {
            const model = makeModel();
            const tooltip = model.tooltip;
            tooltip.text = "A long application name with details that wrap completely";
            compare(tooltip.text.length, 57);
            showByKeyboard(model);
            verify(waitForRendering(tooltip.contentItem));
            compare(tooltip.width, 280);
            verify(tooltip.label.lineCount > 1);
            compare(tooltip.label.text, tooltip.text);
            verify(tooltip.label.paintedWidth <= tooltip.availableWidth);
            model.target.x = model.column.x + model.column.width - model.target.width;
            fuzzyCompare(tooltip.x + tooltip.width, model.column.x + model.column.width, 0.001);
            model.target.x = model.column.x;
            fuzzyCompare(tooltip.x, model.column.x, 0.001);
        }

        function test_motion_optout_keeps_hover_delay() {
            const model = makeModel();
            model.tooltip.animationsEnabled = false;
            mouseMove(model.target, 16, 16);
            wait(700);
            verify(!model.tooltip.visible);
            tryCompare(model.tooltip, "visible", true, 100);
            compare(model.tooltip.opacity, 1);
        }

        function test_default_overlay_host() {
            const model = makeModel();
            model.tooltip.suppressed = true;
            const tooltip = createTemporaryObject(tooltipComponent, model.target, {
                target: model.target,
                text: "More actions"
            });
            verify(tooltip !== null);
            verify(tooltip.host !== null);
            model.target.forceActiveFocus(Qt.TabFocusReason);
            verify(tooltip.visible);
            compare(tooltip.parent, tooltip.host);
            compare(tooltip.opacity, 1);
        }

        function test_plain_description_and_failure_lines_wrap_in_error_ink() {
            const model = makeModel();
            const tooltip = model.tooltip;
            tooltip.descriptionPlainText = "<b>Application description</b> with enough words to wrap onto another line in the tooltip";
            tooltip.failurePlainText = "Activation failed";
            tooltip.immediate = true;
            verify(tooltip.visible);
            compare(tooltip.opacity, 1);
            compare(tooltip.descriptionLabel.textFormat, Text.PlainText);
            compare(tooltip.descriptionLabel.color, Shared.PopupStyle.secondary);
            compare(tooltip.failureLabel.textFormat, Text.PlainText);
            compare(tooltip.failureLabel.color, Shared.PopupStyle.error);
            verify(waitForRendering(tooltip.contentItem));
            verify(tooltip.descriptionLabel.lineCount > 1);
            compare(tooltip.width, 280);
            verify(tooltip.failureLabel.y >= tooltip.descriptionLabel.y + tooltip.descriptionLabel.height);
            compare(tooltip.height, tooltip.label.height + tooltip.descriptionLabel.height + tooltip.failureLabel.height + 8);
            tooltip.pressed = true;
            verify(!tooltip.visible);
            tooltip.pressed = false;
            tooltip.suppressed = true;
            verify(!tooltip.visible);
        }

        function test_warm_opt_in_skips_delay_and_fade_without_leaking_to_other_tooltips() {
            const model = makeModel();
            model.tooltip.warm = true;
            mouseMove(model.target, 16, 16);
            verify(model.tooltip.visible);
            compare(model.tooltip.opacity, 1);
            mouseMove(fixture, 490, 490);
            verify(!model.tooltip.visible);
            const other = createTemporaryObject(tooltipComponent, model.target, {
                target: model.target,
                host: model,
                text: "Unrelated popup"
            });
            mouseMove(model.target, 16, 16);
            verify(model.tooltip.visible);
            verify(!other.warm && !other.visible);
            other.suppressed = true;
            model.tooltip.warm = false;
            mouseMove(fixture, 490, 490);
            mouseMove(model.target, 16, 16);
            verify(!model.tooltip.visible);
        }
        function test_warm_keyboard_blur_still_hides_while_hovered() {
            const model = makeModel();
            model.tooltip.warm = true;
            mouseMove(model.target, 16, 16);
            showByKeyboard(model);
            model.target.focus = false;
            verify(model.target.hovered);
            verify(!model.tooltip.visible);
        }
    }
}
