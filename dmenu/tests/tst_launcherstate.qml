import QtQuick
import QtTest
import ".."

Item {
    Component {
        id: stateComponent
        LauncherState {}
    }

    TestCase {
        name: "LauncherState"
        property var state
        property var initial: ({
                options: [],
                apps: true,
                palette: {
                    base: "#000"
                },
                width: 644,
                minHeight: 350,
                maxHeight: 350,
                prompt: "Launch…"
            })

        function init() {
            state = createTemporaryObject(stateComponent, this, {
                initialRequest: initial
            });
            verify(state !== null);
        }

        function test_open_close_toggle_resets_display_request() {
            compare(state.toggle(JSON.stringify({
                width: 700,
                minHeight: 0,
                maxHeight: 400,
                prompt: "Choose"
            })), "opened");
            verify(state.opened);
            compare(state.request.width, 700);
            compare(state.request.options, []);
            compare(state.toggle("{}"), "closed");
            verify(!state.opened);
        }

        function test_invalid_options_do_not_open_or_mutate_request() {
            const before = state.request;
            for (const options of ["{}", JSON.stringify({
                    width: 159,
                    minHeight: 0,
                    maxHeight: 350,
                    prompt: "x"
                }), JSON.stringify({
                    width: 644,
                    minHeight: 400,
                    maxHeight: 350,
                    prompt: "x"
                })]) {
                let threw = false;
                try {
                    state.toggle(options);
                } catch (error) {
                    threw = true;
                }
                verify(threw);
            }
            verify(!state.opened);
            compare(state.request, before);
        }

        function test_reset_signal_runs_before_window_is_opened() {
            let observedOpen = null;
            state.opening.connect(() => observedOpen = state.opened);
            compare(state.toggle(JSON.stringify(initial)), "opened");
            compare(observedOpen, false);
            verify(state.opened);
        }
    }
}
