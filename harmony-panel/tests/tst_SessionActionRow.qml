import QtQuick
import QtTest
import ".."
import "../components" as Shared
import "../components/PanelStyle.js" as Style
import "../components/PopupPalette.js" as Palette

Rectangle {
    width: 360
    height: 100
    color: "#080808"
    SessionActionRow {
        id: button
        animationsEnabled: false
        x: 16
        y: 16
        width: 328
        text: "Sleep"
    }
    TestCase {
        name: "SessionActionRow"
        when: windowShown

        function init() {
            mouseMove(parent, 350, 90);
            button.enabled = true;
            button.focus = false;
            Shared.PopupStyle.palette = Palette.defaults();
        }

        function cleanup() {
            Shared.PopupStyle.palette = Palette.defaults();
        }

        function setFillOpacity(opacity) {
            const palette = JSON.parse(JSON.stringify(Palette.defaults()));
            palette.button.opacity = opacity;
            Shared.PopupStyle.palette = palette;
        }

        function test_command_states_preserve_opaque_content() {
            const background = button.background as Rectangle;
            compare(background.color.a, 1);
            compare(background.border.width, 0);
            verify(button.height >= 36);
            compare(button.opacity, 1);
            compare(button.label.opacity, 1);
            compare(button.textColor.a, 1);
            setFillOpacity(0.8);
            mouseMove(button, button.width - 2, button.height / 2);
            tryCompare(button, "hovered", true);
            fuzzyCompare(background.color.a, 1, 0.005);
            compare(background.width, button.width);
            compare(background.border.width, 0);
            const hoverLuminance = luminance(background.color);
            button.forceActiveFocus(Qt.TabFocusReason);
            verify(button.visualFocus);
            compare(background.border.width, 0);
            compare(background.color, Shared.PopupStyle.buttonColor(true, false, true, false, 1));
            compare(background.border.color, Qt.tint(background.color, Style.buttonEdge));
            verify(background.color !== Shared.PopupStyle.buttonColor(true, false, false, true, 1));
            mousePress(button, 160, 16);
            verify(button.down);
            verify(luminance(background.color) > hoverLuminance);
            mouseRelease(button, 160, 16);
            button.enabled = false;
            fuzzyCompare(background.color.a, 1, 0.005);
            compare(background.border.width, 0);
            compare(button.label.opacity, 1);
            compare(button.textColor.a, 1);
        }

        function luminance(color) {
            const channels = [color.r, color.g, color.b].map(v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4));
            return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722;
        }
        function contrast(a, b) {
            const x = luminance(a);
            const y = luminance(b);
            return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
        }
        function test_readability_and_state_cues() {
            mouseMove(parent, 350, 90);
            button.enabled = true;
            button.focus = false;
            verify(waitForRendering(button));
            const background = button.background as Rectangle;
            compare(background.color.a, 1);
            compare(button.label.opacity, 1);
            setFillOpacity(0.86);
            fuzzyCompare(background.color.a, 1, 0.005, "Session fills ignore shared or explicit opacity");
            setFillOpacity(1);
            const idle = background.color;
            const idleHex = idle.toString();
            verify(contrast(button.textColor, idle) >= 4.5, "normal label contrast");
            const image = grabImage(button);
            verify(image.red(4, 4) > 40, "fill remains visible on dark backdrop");
            compare(background.border.width, 0, "Session buttons are borderless");
            compare(background.border.color.a, 1, "edge is composited over the opaque fill");
            mouseMove(button, 160, 16);
            tryCompare(button, "hovered", true);
            verify(background.color.toString() !== idleHex);
            verify(contrast(button.textColor, background.color) >= 4.5, "hover contrast: " + contrast(button.textColor, background.color) + " " + button.textColor + " " + background.color);
            button.forceActiveFocus(Qt.TabFocusReason);
            verify(button.visualFocus);
            compare(background.border.width, 0, "focus retains borderless fill");
            verify(findChild(button, "popupFocusRing").visible);
            compare(background.border.color, Qt.tint(background.color, Style.buttonEdge));
            compare(background.color, Shared.PopupStyle.buttonFocus);
            verify(contrast(button.textColor, background.color) >= 4.5, "focus contrast: " + contrast(button.textColor, background.color) + " " + button.textColor + " " + background.color);
            mousePress(button, 160, 16);
            verify(luminance(background.color) > luminance(Qt.color(idleHex)), "pressed state is brighter than normal");
            verify(contrast(button.textColor, background.color) >= 4.5);
            mouseRelease(button, 160, 16);
            button.enabled = false;
            compare(button.textColor, Shared.PopupStyle.disabledText);
            verify(button.textColor !== Shared.PopupStyle.foreground, "disabled label remains distinct");
            compare(background.color, Shared.PopupStyle.buttonColor(false, false, false, false, 1));
        }
    }
}
