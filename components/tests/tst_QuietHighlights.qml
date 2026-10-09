import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".." as Shared
import "../PopupPalette.js" as Palette

Controls.Control {
    id: fixture
    width: 440
    height: 700
    background: Rectangle {
        color: "#171717"
    }
    Component {
        id: commandComponent
        Shared.PopupCommand {
            text: "Pair device"
            width: 180
            flat: true
            animationsEnabled: false
        }
    }
    Component {
        id: rowComponent
        Shared.PopupActionRow {
            text: "Connect"
            compact: true
            animationsEnabled: false
        }
    }
    Component {
        id: navigationComponent
        Shared.PopupNavigation {
            text: "Bluetooth settings"
            width: 328
            animationsEnabled: false
        }
    }
    TestCase {
        name: "QuietHighlights"
        when: windowShown
        SignalSpy {
            id: clicks
            signalName: "clicked"
        }
        function init() {
            failOnWarning(/TypeError|Binding loop/);
            fixture.forceActiveFocus();
            mouseMove(fixture, 430, 690);
        }
        function cleanup() {
            Shared.PopupStyle.palette = Palette.defaults();
        }
        function bounds(item) {
            return Qt.rect(item.x, item.y, item.width, item.height);
        }
        function test_hover_press_focus_and_outside_paint_activation_data() {
            return [
                {
                    tag: "flat-command",
                    component: commandComponent,
                    props: {},
                    quiet: true
                },
                {
                    tag: "filled-command",
                    component: commandComponent,
                    props: {
                        flat: false
                    },
                    quiet: false
                },
                {
                    tag: "compact-row",
                    component: rowComponent,
                    props: {},
                    quiet: true
                },
                {
                    tag: "compact-40px-target",
                    component: rowComponent,
                    props: {
                        implicitHeight: 40
                    },
                    quiet: true
                },
                {
                    tag: "grouped-row",
                    component: rowComponent,
                    props: {
                        compact: false,
                        grouped: true,
                        width: 180
                    },
                    quiet: true
                },
                {
                    tag: "non-tonal-row",
                    component: rowComponent,
                    props: {
                        compact: false,
                        tonal: false,
                        width: 180
                    },
                    quiet: true
                },
                {
                    tag: "tonal-row",
                    component: rowComponent,
                    props: {
                        compact: false,
                        tonal: true,
                        width: 180
                    },
                    quiet: false
                },
                {
                    tag: "navigation",
                    component: navigationComponent,
                    props: {},
                    quiet: true
                }
            ];
        }
        function test_hover_press_focus_and_outside_paint_activation(data) {
            const control = createTemporaryObject(data.component, fixture, data.props);
            verify(waitForRendering(control));
            clicks.target = control;
            clicks.clear();
            const hit = bounds(control);
            const label = control.label.mapToItem(control, 0, 0);
            const paint = bounds(control.background);
            const offset = control instanceof Shared.PopupNavigation ? control.separatorSpace : 0;
            compare(paint.x, data.quiet ? -12 : 0);
            compare(paint.width, control.width + (data.quiet ? 24 : 0));
            verify(paint.y >= offset);
            compare(control.leftPadding, data.quiet ? 0 : 12);
            compare(control.rightPadding, data.quiet ? 0 : 12);
            compare(control.background.color.a, data.quiet ? 0 : 1);
            verify(!control.background.layer.enabled, "resting controls allocate no blur layer");
            if (data.quiet)
                compare(control.background.border.width, 0);
            mouseMove(control, 1, control.height / 2);
            tryCompare(control, "hovered", true);
            verify(!control.background.layer.enabled, "default hover uses a crisp state layer");
            verify(!control.contentItem.layer.enabled, "text and icons remain unlayered");
            if (data.quiet) {
                compare(control.background.color, Shared.PopupStyle.hoverFill);
                compare(control.textColor, Shared.PopupStyle.quietHoverText);
                wait(20);
                const image = grabImage(control);
                // Flat labels stay edge-aligned; feedback has its own outsets.
                compare(image.red(Math.floor(control.width / 2), Math.ceil(control.background.y) + 1), Math.round(Shared.PopupStyle.hoverFill.r * 255));
            } else {
                compare(control.background.color, Shared.PopupStyle.buttonHover);
                compare(bounds(control.background), Qt.rect(0, 0, control.width, control.height));
            }
            mousePress(control, 1, control.height / 2);
            verify(control.down);
            verify(!control.background.layer.enabled, "default press allocates no effect layer");
            compare(control.background.color, Shared.PopupStyle.buttonPressed);
            if (data.quiet)
                compare(control.textColor, Shared.PopupStyle.quietPressedText);
            mouseRelease(control, 1, control.height / 2);
            compare(clicks.count, 1, "click outside painted highlight still activates once");
            compare(bounds(control), hit);
            compare(control.label.mapToItem(control, 0, 0), label);
            compare(bounds(control.background), paint);
            mouseMove(fixture, 430, 690);
            const palette = JSON.parse(JSON.stringify(Palette.defaults()));
            palette.button.opacity = 0.1;
            palette.button.focus = "#554433";
            Shared.PopupStyle.palette = palette;
            fixture.forceActiveFocus();
            control.forceActiveFocus(Qt.TabFocusReason);
            verify(control.visualFocus);
            verify(!control.background.layer.enabled, "default keyboard cue keeps a crisp edge");
            verify(!control.contentItem.layer.enabled, "keyboard focus leaves text and icons unlayered");
            if (data.quiet) {
                compare(control.background.blurEnabled, false);
                compare(control.background.blurStrength, 1);
                compare(control.background.effectiveBlurMax, 2);
            }
            compare(control.background.color, data.quiet ? Shared.PopupStyle.quietFocus : Shared.PopupStyle.translucent("#554433", 0.8));
            if (data.quiet) {
                fuzzyCompare(control.background.color.a, 0.03, 0.001);
                verify(control.background.color.a > 0 && control.background.color.a < 0.05);
                compare(control.textColor, Shared.PopupStyle.quietHoverText);
            }
            compare(bounds(control.background), paint, "focus uses the same stable paint footprint");
            keyClick(Qt.Key_Space);
            compare(clicks.count, 2);
            mouseClick(control, 1, control.height / 2);
            compare(clicks.count, 3);
            verify(!control.visualFocus);
            mouseMove(fixture, 430, 690);
            if (data.quiet)
                compare(control.background.color.a, 0);
            control.enabled = false;
            verify(!control.background.layer.enabled);
            mouseClick(control, 1, control.height / 2);
            compare(clicks.count, 3);
            if (data.quiet)
                compare(control.background.color.a, 0);
        }
        function test_wrapping_preserves_content_and_hit_bounds_data() {
            const cases = [];
            for (const width of [120, 304]) {
                for (const component of [commandComponent, rowComponent, navigationComponent])
                    cases.push({
                        tag: width + "-" + cases.length,
                        width: width,
                        component: component
                    });
            }
            return cases;
        }
        function test_wrapping_preserves_content_and_hit_bounds(data) {
            const control = createTemporaryObject(data.component, fixture, {
                width: data.width,
                text: "Long settings destination with wrapping",
                "font.pixelSize": 26
            });
            verify(waitForRendering(control));
            const origin = control.label.mapToItem(control.background, 0, 0);
            const bottom = control.label.mapToItem(control.background, control.label.width, control.label.height);
            verify(origin.x >= 12);
            verify(origin.y >= 2);
            verify(bottom.x <= control.background.width - 12);
            verify(bottom.y <= control.background.height - 2);
            compare(control.label.mapToItem(control, 0, 0).x, 0);
            if (control instanceof Shared.PopupCommand)
                verify(control.height - (control.backgroundTopInset || 0) >= 40);
            const before = bounds(control);
            mouseMove(control, 1, 1);
            control.forceActiveFocus(Qt.TabFocusReason);
            compare(bounds(control), before);
            if (control instanceof Shared.PopupNavigation) {
                const divider = findChild(control, "navigationSeparator");
                verify(divider.y + divider.height < control.background.y);
            }
        }
        function test_checked_command_preserves_selected_palette() {
            const control = createTemporaryObject(commandComponent, fixture, {
                checked: true
            });
            compare(control.background.color, Shared.PopupStyle.buttonFocus);
            mouseMove(control, 1, 1);
            compare(control.background.color, Shared.PopupStyle.buttonFocus);
            verify(!control.background.layer.enabled);
            control.forceActiveFocus(Qt.TabFocusReason);
            compare(control.background.color, Shared.PopupStyle.buttonFocus);
            verify(control.background.color.a >= 0.8);
            verify(!control.background.quietFeedback);
        }
        function test_soft_paint_tuning_and_containment_data() {
            return [
                {
                    tag: "command",
                    component: commandComponent
                },
                {
                    tag: "compact-row",
                    component: rowComponent
                },
                {
                    tag: "navigation",
                    component: navigationComponent
                }
            ];
        }
        function test_soft_paint_tuning_and_containment(data) {
            const control = createTemporaryObject(data.component, fixture, {
                x: 40,
                y: 40
            });
            control.background.blurEnabled = true;
            verify(waitForRendering(control));
            const idle = grabImage(fixture);
            const hit = bounds(control);
            const content = bounds(control.contentItem);
            const paint = bounds(control.background);
            mouseMove(control, 1, control.height / 2);
            verify(!control.background.layer.enabled, "hover fill stays crisp, even with focus blur enabled");
            control.forceActiveFocus(Qt.TabFocusReason);
            tryCompare(control.background.layer, "enabled", true);
            wait(20);
            const soft = grabImage(fixture);
            const top = control.y + (control.separatorSpace || 0);
            let differences = 0;
            // Compare the whole surrounding area, including divider and adjacent targets.
            for (let y = 0; y < fixture.height; ++y) {
                for (let x = 0; x < fixture.width; ++x) {
                    if (soft.pixel(x, y) !== idle.pixel(x, y)) {
                        ++differences;
                        const blur = control.background.effectiveBlurMax;
                        verify(x >= control.x + control.paintInsetX - blur && x < control.x + control.width - control.paintInsetX + blur && y >= top && y < control.y + control.height, "blur escaped feedback clearance or entered divider space at " + x + "," + y);
                    }
                }
            }
            verify(differences > 0);
            control.background.blurStrength = 0;
            verify(!control.background.layer.enabled);
            wait(20);
            const crisp = grabImage(fixture);
            verify(!soft.equals(crisp), "real rendered blur differs from crisp paint");
            control.background.blurStrength = 0.5;
            verify(control.background.layer.enabled);
            wait(20);
            const half = grabImage(fixture);
            verify(!half.equals(soft), "strength changes rendered softness");
            control.background.blurStrength = 1;
            control.background.blurMaximum = 0;
            verify(!control.background.layer.enabled);
            wait(20);
            verify(grabImage(fixture).equals(crisp), "zero maximum restores crisp rendering");
            control.background.blurMaximum = 20;
            compare(control.background.effectiveBlurMax, Math.floor(Math.min(Math.abs(control.paintInsetX), control.paintInsetY)));
            control.background.blurEnabled = false;
            verify(!control.background.layer.enabled);
            wait(20);
            verify(grabImage(fixture).equals(crisp), "disabled effect restores crisp rendering");
            control.background.blurMaximum = 2;
            control.background.blurEnabled = true;
            control.forceActiveFocus(Qt.TabFocusReason);
            verify(control.visualFocus);
            verify(control.background.layer.enabled);
            fuzzyCompare(control.background.color.a, 0.03, 0.001, "soft focus retains its faint fill");
            compare(control.background.blurStrength, 1);
            compare(control.background.effectiveBlurMax, 2);
            verify(!control.contentItem.layer.enabled);
            wait(20);
            const softFocus = grabImage(fixture);
            control.background.blurStrength = 0;
            verify(!control.background.layer.enabled);
            wait(20);
            verify(!grabImage(fixture).equals(softFocus), "focus background uses real blur too");
            compare(bounds(control), hit);
            compare(bounds(control.contentItem), content);
            compare(bounds(control.background), paint);
        }
        function test_pointer_transition_and_keyboard_takeover_are_immediate() {
            const control = createTemporaryObject(commandComponent, fixture, {
                animationsEnabled: true
            });
            control.background.blurEnabled = true;
            verify(waitForRendering(control));
            mouseMove(control, 1, control.height / 2);
            tryCompare(control.pointerMotion, "hoverAmount", 1);
            verify(!control.background.layer.enabled);
            compare(control.background.color, Shared.PopupStyle.hoverFill);
            compare(control.textColor, Shared.PopupStyle.quietHoverText);
            mouseMove(fixture, 430, 690);
            verify(!control.background.layer.enabled);
            control.forceActiveFocus(Qt.TabFocusReason);
            compare(control.background.color, Shared.PopupStyle.quietFocus);
            compare(control.textColor, Shared.PopupStyle.quietHoverText);
            mousePress(control, 1, control.height / 2);
            verify(!control.visualFocus);
            tryCompare(control.background, "color", Shared.PopupStyle.buttonPressed);
            mouseRelease(control, 1, control.height / 2);
            mouseMove(fixture, 430, 690);
            tryCompare(control.pointerMotion, "hoverAmount", 0);
            tryCompare(control.pointerMotion, "pressAmount", 0);
            verify(!control.background.layer.enabled, "transparent idle releases the offscreen layer");
            compare(control.background.color.a, 0);
        }
    }
}
