import ".."
import QtQuick
import QtTest

TestCase {
    id: test

    function makeState() {
        return createTemporaryObject(stateFactory, test, {
            "observing": false,
            "monitors": [
                {
                    "name": "DP-1",
                    "description": "Display A"
                },
                {
                    "name": "DP-2",
                    "description": "Display B"
                }
            ],
            "helperProcess": createTemporaryObject(processFactory, test)
        });
    }

    function snapshot(state) {
        return {
            "rows": state.inventory().map(monitor => {
                return ({
                        "id": monitor.id,
                        "name": monitor.name,
                        "supported": true,
                        "available": true,
                        "value": 40,
                        "error": "",
                        "busy": false
                    });
            }),
            "identities": {
                "DP-1": {
                    "edid": "a",
                    "bus": 11
                },
                "DP-2": {
                    "edid": "b",
                    "bus": 12
                }
            }
        };
    }

    function test_unobserved_rows_are_unknown_and_identical_models_remain_distinct() {
        const state = makeState();
        state.monitors = [
            {
                "name": "DP-1",
                "description": "Identical model"
            },
            {
                "name": "DP-2",
                "description": "Identical model"
            }
        ];
        compare(state.rows[0].supported, null);
        compare(state.rows[1].supported, null);
        verify(state.rows[0].name.startsWith("DP-1"));
        verify(state.rows[1].name.startsWith("DP-2"));
        verify(state.rows[0].name !== state.rows[1].name);
        verify(!state.rows[0].available && !state.rows[1].available);
    }

    function finish(state, value, exitCode) {
        state.helperProcess.started();
        state.response = JSON.stringify(value);
        state.helperProcess.running = false;
        state.helperProcess.exited(exitCode || 0, 0);
    }

    function readyState() {
        const state = makeState();
        state.observing = true;
        finish(state, snapshot(state));
        verify(!state.busy);
        return state;
    }

    function test_disabled_observer_never_launches() {
        const state = makeState();
        compare(state.helperProcess.launches, 0);
        verify(!state.refresh());
        verify(!state.setBrightness("DP-2", 70));
        compare(state.rows[0].value, null);
    }

    function test_observation_waits_for_interaction_then_resumes_once() {
        const state = readyState();
        const launches = state.helperProcess.launches;
        state.beginInteraction();
        verify(!state.refresh());
        verify(!state.refresh());
        compare(state.helperProcess.launches, launches);
        verify(state.queuedRefresh);
        state.endInteraction();
        tryCompare(state.helperProcess, "launches", launches + 1);
        finish(state, snapshot(state));
        verify(!state.interactionActive && !state.busy && !state.queuedRefresh);
    }

    function test_explicit_target_and_global_busy_guard() {
        const state = readyState();
        verify(state.setBrightness("DP-2", 70));
        verify(state.mutationBusy && !state.observationBusy);
        const argv = state.helperProcess.command;
        compare(argv.slice(0, 6), ["timeout", "--kill-after=1s", "8s", "python3", "-B", argv[5]]);
        const request = JSON.parse(argv[6]);
        compare(request.id, "DP-2");
        compare(request.identity.bus, 12);
        compare(request.percent, 70);
        verify(state.rows[1].busy);
        verify(!state.rows[0].busy);
        verify(!state.setBrightness("DP-1", 20));
        const value = snapshot(state);
        value.rows = [Object.assign({}, value.rows[1], {
                "value": 70
            })];
        finish(state, value);
        compare(state.rows[0].value, 40);
        compare(state.rows[1].value, 70);
        verify(!state.busy);
        verify(!state.mutationBusy && !state.observationBusy);
    }

    function test_routine_observation_retains_confirmed_values_but_rejects_mutation() {
        const state = readyState();
        const confirmed = JSON.stringify(state.rows);
        verify(state.refresh());
        verify(state.observationBusy && !state.mutationBusy && state.busy);
        compare(JSON.stringify(state.rows), confirmed);
        verify(!state.setBrightness("DP-1", 75));
        compare(state.helperProcess.launches, 2);
        finish(state, snapshot(state));
        compare(JSON.stringify(state.rows), confirmed);
        verify(!state.observationBusy && !state.mutationBusy);
    }

    function test_failed_routine_observation_clears_confirmed_values_and_write_identity() {
        const state = readyState();
        verify(state.refresh());
        finish(state, {}, 124);
        verify(state.rows.every(row => !row.available && row.value === null));
        compare(Object.keys(state.identities).length, 0);
        verify(!state.observationBusy && !state.mutationBusy);
        verify(!state.setBrightness("DP-1", 75));
    }

    function test_removed_inventory_discards_old_response_and_refreshes() {
        const state = readyState();
        verify(state.setBrightness("DP-2", 70));
        const stale = snapshot(state);
        stale.rows = [stale.rows[1]];
        state.monitors = [
            {
                "name": "DP-1",
                "description": "Display A"
            }
        ];
        finish(state, stale);
        compare(state.rows.length, 1);
        compare(state.rows[0].value, null);
        wait(0);
        verify(state.busy);
        compare(JSON.parse(state.helperProcess.command[6]).operation, "refresh");
    }

    function test_failure_unknown_not_stale_or_zero() {
        const state = readyState();
        verify(state.setBrightness("DP-2", 70));
        finish(state, {}, 124);
        compare(state.rows[0].value, 40);
        compare(state.rows[1].value, null);
        verify(!state.rows[1].available);
        verify(state.rows[1].error.length > 0);
        verify(!state.setBrightness("DP-2", 70));
    }

    function test_invalid_values_never_launch() {
        const state = readyState();
        const launches = state.helperProcess.launches;
        for (const value of [-1, 101, NaN, Infinity, "50", null])
            verify(!state.setBrightness("DP-2", value));
        verify(!state.setBrightness("focused", 50));
        compare(state.helperProcess.launches, launches);
    }

    function test_invalid_schema_is_rejected_atomically() {
        const state = readyState();
        verify(state.refresh());
        const value = snapshot(state);
        value.rows[1].value = 101;
        finish(state, value);
        verify(state.rows.every(row => {
            return !row.available && row.value === null;
        }));
        compare(Object.keys(state.identities).length, 0);
    }

    function test_disable_reenable_does_not_accept_old_generation() {
        const state = readyState();
        verify(state.refresh());
        const stale = snapshot(state);
        state.observing = false;
        state.observing = true;
        finish(state, stale);
        compare(state.rows[0].value, null);
        wait(0);
        verify(state.busy);
        compare(JSON.parse(state.helperProcess.command[6]).operation, "refresh");
    }

    function test_start_failure_releases_busy_and_clears_status() {
        const state = readyState();
        verify(state.refresh());
        state.helperProcess.running = false;
        wait(0);
        verify(!state.busy);
        verify(state.rows.every(row => {
            return !row.available && row.value === null;
        }));
    }

    function test_partial_failure_preserves_other_display_and_real_zero() {
        const state = makeState();
        state.observing = true;
        const value = snapshot(state);
        value.rows[0].value = 0;
        value.rows[1] = Object.assign({}, value.rows[1], {
            "available": false,
            "value": null,
            "error": "DDC timed out"
        });
        delete value.identities["DP-2"];
        finish(state, value);
        compare(state.rows[0].value, 0);
        verify(state.rows[0].available);
        compare(state.rows[1].value, null);
        verify(state.rows[1].supported);
        verify(!state.rows[1].available);
        verify(!state.setBrightness("DP-2", 50));
    }

    function test_disabling_while_running_discards_reply_without_polling() {
        const state = readyState();
        verify(state.refresh());
        const value = snapshot(state);
        state.observing = false;
        finish(state, value);
        const launches = state.helperProcess.launches;
        wait(0);
        compare(state.helperProcess.launches, launches);
        verify(state.rows.every(row => {
            return !row.available && row.value === null;
        }));
        verify(!state.busy);
    }

    name: "BrightnessState"

    Component {
        id: processFactory

        QtObject {
            property var command: []
            property bool running: false
            property int launches: 0

            signal started
            signal exited(int exitCode, int exitStatus)

            onRunningChanged: {
                if (running)
                    launches++;
            }
        }
    }

    Component {
        id: stateFactory

        BrightnessState {}
    }
}
