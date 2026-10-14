import QtQuick
import QtTest
import ".."

Rectangle {
    id: fixture
    width: 160
    height: 140
    color: "black"

    Component {
        id: eye
        IdleIcon {}
    }
    Component {
        id: moon
        DndIcon {}
    }
    Component {
        id: shield
        VpnIcon {}
    }
    Component {
        id: idleButton
        IdleButton {}
    }
    Component {
        id: dndButton
        DndButton {}
    }

    TestCase {
        name: "StatusTransitions"
        when: windowShown

        function makeIcon(kind, state, extra) {
            const props = Object.assign({
                x: 24,
                y: 24,
                color: "white"
            }, extra || {});
            if (kind === "eye")
                props.inhibited = state;
            else if (kind === "moon")
                props.dndEnabled = state;
            else
                props.vpnState = {
                    connected: state === true,
                    partial: state === null
                };
            return createTemporaryObject(kind === "eye" ? eye : kind === "moon" ? moon : shield, fixture, props);
        }

        function setState(icon, kind, state) {
            if (kind === "eye")
                icon.inhibited = state;
            else if (kind === "moon")
                icon.dndEnabled = state;
            else
                icon.vpnState = {
                    connected: state === true,
                    partial: state === null
                };
        }

        function verifyStableImage(item, expected) {
            // grabImage renders the current state without waiting for an animation
            // to settle. Sample at 0, 80 and 160ms: through and up to the former
            // 140/160ms durations.
            verify(grabImage(item).equals(expected), "first render is already the endpoint");
            for (const delay of [80, 80]) {
                wait(delay);
                verify(grabImage(item).equals(expected), "no intermediate or delayed visual state");
            }
        }

        function test_state_and_color_changes_are_immediate_data() {
            const rows = [];
            for (const kind of ["eye", "moon", "shield"])
                for (const enabled of [true, false])
                    for (const style of kind === "eye" ? ["closed", "slashed"] : ["closed"])
                        rows.push({
                            tag: kind + "-" + enabled + "-" + style,
                            kind: kind,
                            enabled: enabled,
                            style: style
                        });
            return rows;
        }

        function test_state_and_color_changes_are_immediate(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI curve rendering");
            const props = {
                animationsEnabled: data.enabled
            };
            if (data.kind === "eye")
                props.inactiveStyle = data.style;
            const icon = makeIcon(data.kind, true, props);
            const bounds = icon.layoutBounds;
            verify(waitForRendering(icon));
            verifyStableImage(icon, grabImage(icon));
            // Every directed pair of known/unknown states, including reversals.
            for (const state of [false, null, true, null, false, true]) {
                const color = state === null ? "#4a4a4a" : state ? "white" : "#e0e0e0";
                const reference = makeIcon(data.kind, state, Object.assign({}, props, {
                    x: 80,
                    color: color
                }));
                verify(waitForRendering(reference));
                const expected = grabImage(reference);
                setState(icon, data.kind, state);
                icon.color = color;
                verifyStableImage(icon, expected);
                compare(icon.layoutBounds, bounds);
                reference.destroy();
            }
            // Palette-only changes must also bypass interpolation.
            const reference = makeIcon(data.kind, true, Object.assign({}, props, {
                x: 80,
                color: "#ff4040"
            }));
            verify(waitForRendering(reference));
            icon.color = "#ff4040";
            verifyStableImage(icon, grabImage(reference));
        }

        function test_inverse_colors_settle_and_error_visibility_is_immediate_data() {
            const rows = [];
            for (const kind of ["eye", "moon"])
                for (const enabled of [true, false])
                    rows.push({
                        tag: kind + "-" + enabled,
                        kind: kind,
                        enabled: enabled
                    });
            return rows;
        }

        function test_inverse_colors_settle_and_error_visibility_is_immediate(data) {
            const component = data.kind === "eye" ? idleButton : dndButton;
            const button = createTemporaryObject(component, fixture, {
                x: 24,
                y: 24,
                animationsEnabled: data.enabled
            });
            const background = findChild(button, "inverseBackground");
            const width = button.width;
            // Qt 6.12 recycles glyph nodes on color changes, which can change
            // their antialiasing. Compare equal rendering histories, not a
            // transitioned glyph against a freshly initialized text node.
            const reference = createTemporaryObject(component, fixture, {
                x: 80,
                y: 24,
                animationsEnabled: data.enabled
            });
            const referenceBackground = findChild(reference, "inverseBackground");
            verify(waitForRendering(button));
            for (const error of ["", "Read failed", ""]) {
                reference.errorText = error;
                for (const state of [true, false, null, true]) {
                    setState(reference, data.kind, state);
                    tryCompare(referenceBackground, "opacity", state === true ? 1 : 0);
                    tryCompare(reference.loadedContent, "color", state === true ? "#4a4a4a" : "#e0e0e0");
                    const expected = grabImage(reference);
                    button.errorText = error;
                    compare(button.loadedContent.visible, !error);
                    setState(button, data.kind, state);
                    compare(button.loadedContent.visible, !error);
                    if (!data.enabled)
                        compare(background.opacity, state === true ? 1 : 0);
                    tryCompare(background, "opacity", state === true ? 1 : 0);
                    tryCompare(button.loadedContent, "color", state === true ? "#4a4a4a" : "#e0e0e0");
                    verifyStableImage(button, expected);
                    compare(button.width, width);
                    compare(button.width, button.opticalBounds.width + 22);
                }
            }
        }

        function test_crescent_does_not_change_silhouette() {
            const icon = makeIcon("moon", false);
            verify(waitForRendering(icon));
            const off = grabImage(icon);
            icon.dndEnabled = true;
            verifyStableImage(icon, off);
        }
    }
}
