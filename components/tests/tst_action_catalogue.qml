import QtQuick
import QtTest
import "../ActionCatalogue.js" as Catalogue

Item {
    TestCase {
        name: "ActionCatalogue"
        when: windowShown

        function context() {
            const result = {
                commands: {},
                features: {},
                state: {},
                handlers: {}
            };
            for (const entry of Catalogue.all()) {
                if (entry.execution.kind === "command")
                    result.commands[entry.execution.argv[0]] = true;
                else
                    result.handlers[entry.execution.kind + "." + entry.execution.target] = true;
                for (const feature of entry.features)
                    result.features[feature] = true;
                if (entry.stateRequired)
                    result.state[entry.stateKey] = entry.stateType === "string" ? "dwindle" : false;
            }
            return result;
        }

        function ids(rows) {
            return rows.map(row => row.id);
        }

        function test_definitions_have_unique_immutable_schema() {
            const definitions = Catalogue.all();
            const seen = {};

            verify(Object.isFrozen(definitions));
            for (const entry of definitions) {
                verify(!seen[entry.id], "duplicate action id: " + entry.id);
                seen[entry.id] = true;
                verify(typeof entry.id === "string" && entry.id.length > 0);
                verify(typeof entry.label === "string" && entry.label.length > 0);
                verify(typeof entry.category === "string" && entry.category.length > 0);
                verify(Array.isArray(entry.keywords) && entry.keywords.length > 0);
                verify(Object.isFrozen(entry));
                verify(Object.isFrozen(entry.keywords));
                verify(Object.isFrozen(entry.features));
                verify(Object.isFrozen(entry.execution));
                verify(entry.execution.kind === "command" || typeof entry.execution.target === "string");
                if (entry.execution.kind === "command") {
                    verify(Array.isArray(entry.execution.argv) && entry.execution.argv.length > 0);
                    verify(Object.isFrozen(entry.execution.argv));
                }
            }
        }

        function test_get_returns_entry_or_null() {
            compare(Catalogue.get("capture.color").label, "Pick color");
            compare(Catalogue.get("not.an.action"), null);
        }

        function test_online_accounts_prepares_fixed_launch_handoff() {
            const entry = Catalogue.get("accounts.online");
            verify(entry !== null);
            compare(entry.label, "Open Online Accounts");
            const plan = Catalogue.prepare("accounts.online", context(), false);
            verify(plan.ok);
            compare(plan.execution.kind, "command");
            compare(plan.execution.argv, ["launch-or-focus", "gnome-online-accounts-gtk"]);
            compare(plan.execution, entry.execution);
            verify(Object.isFrozen(plan.execution.argv));
            verify(ids(Catalogue.search("Online Accounts", context())).includes("accounts.online"));
            const unavailable = context();
            unavailable.commands["launch-or-focus"] = false;
            compare(Catalogue.prepare("accounts.online", unavailable, false).error, "unavailable");
        }

        function test_reminder_clear_question_names_the_confirming_verb() {
            compare(Catalogue.get("reminder.clear").confirmation, "Clear all pending reminders?");
            const request = Catalogue.prepare("reminder.clear", context(), false);
            compare(request.ok, false);
            compare(request.error, "confirmation-required");
            compare(request.message, "Clear all pending reminders?");
            verify(Catalogue.prepare("reminder.clear", context(), true).ok);
        }

        function test_search_empty_query_returns_every_definition() {
            const definitions = Catalogue.all();
            const cases = [Catalogue.search("", context()), Catalogue.search("   ", context())];

            for (const results of cases) {
                const resultIds = ids(results);
                compare(resultIds.length, definitions.length);
                for (const entry of definitions)
                    verify(resultIds.indexOf(entry.id) !== -1, "missing from empty search: " + entry.id);
            }
        }

        function test_search_matches_keywords_case_terms_and_label_prefix_rank() {
            const cases = [
                {
                    name: "keyword case insensitive",
                    query: "EYEDROPPER",
                    expected: "capture.color"
                },
                {
                    name: "multiple keywords",
                    query: "colour hex",
                    expected: "capture.color"
                },
                {
                    name: "identifier terms",
                    query: "power idle",
                    expected: "settings.power-idle"
                }
            ];
            const available = context();

            for (const testCase of cases) {
                const results = Catalogue.search(testCase.query, available);
                verify(results.length > 0, testCase.name);
                compare(results[0].id, testCase.expected, testCase.name);
            }

            const recording = Catalogue.search("record", available);
            compare(recording[0].id, "capture.record");
            verify(!recording[0].description.includes("webcam"));
            verify(!Catalogue.definitions.find(action => action.id === "capture.record").keywords.includes("webcam"));
            verify(recording.some(row => row.id === "capture.stop"));
        }

        function test_search_retains_disabled_result_and_rows_do_not_mutate_definitions() {
            const unavailable = context();
            unavailable.commands["hyprpicker"] = false;
            const row = Catalogue.search("eyedropper", unavailable)[0];

            compare(row.id, "capture.color");
            compare(row.available, false);
            compare(row.unavailableReason, "Command unavailable: hyprpicker");
            row.text = "corrupted cached row";
            compare(Catalogue.get("capture.color").label, "Pick color");
            compare(Catalogue.describe("capture.color", unavailable).text, "Pick color");
        }

        function test_describe_reports_command_and_handler_registration_failures() {
            const cases = [
                {
                    name: "command missing",
                    id: "capture.color",
                    mutate: function (c) {
                        delete c.commands["hyprpicker"];
                    },
                    reason: "Command availability unknown: hyprpicker"
                },
                {
                    name: "command disabled",
                    id: "capture.color",
                    mutate: function (c) {
                        c.commands["hyprpicker"] = false;
                    },
                    reason: "Command unavailable: hyprpicker"
                },
                {
                    name: "handler missing",
                    id: "panel.audio",
                    mutate: function (c) {
                        delete c.handlers["panel.audio"];
                    },
                    reason: "Not connected yet: panel.audio"
                },
                {
                    name: "handler disabled",
                    id: "panel.audio",
                    mutate: function (c) {
                        c.handlers["panel.audio"] = false;
                    },
                    reason: "Not connected yet: panel.audio"
                }
            ];

            for (const testCase of cases) {
                const current = context();
                testCase.mutate(current);
                const row = Catalogue.describe(testCase.id, current);
                compare(row.available, false, testCase.name);
                compare(row.unavailableReason, testCase.reason, testCase.name);
            }

            const registered = context();
            delete registered.handlers["panel.audio"];
            compare(Catalogue.describe("panel.audio", registered).available, false);
            registered.handlers["panel.audio"] = true;
            compare(Catalogue.describe("panel.audio", registered).available, true);
        }

        function test_describe_handles_features_state_types_and_dynamic_labels() {
            const cases = [
                {
                    name: "feature unknown",
                    id: "display.internal",
                    mutate: function (c) {
                        delete c.features.internalDisplay;
                    },
                    available: false,
                    reason: "Capability unknown: internalDisplay"
                },
                {
                    name: "feature unavailable",
                    id: "display.internal",
                    mutate: function (c) {
                        c.features.internalDisplay = false;
                    },
                    available: false,
                    reason: "Capability unavailable: internalDisplay"
                },
                {
                    name: "feature available",
                    id: "display.internal",
                    mutate: function (c) {},
                    available: true,
                    reason: ""
                },
                {
                    name: "wrong boolean type",
                    id: "toggle.dnd",
                    mutate: function (c) {
                        c.state.dnd = "true";
                    },
                    available: false,
                    reason: "Current state unknown: dnd"
                }
            ];

            for (const testCase of cases) {
                const current = context();
                testCase.mutate(current);
                const row = Catalogue.describe(testCase.id, current);
                compare(row.available, testCase.available, testCase.name);
                compare(row.unavailableReason, testCase.reason, testCase.name);
            }

            const off = context();
            off.state.dnd = false;
            compare(Catalogue.describe("toggle.dnd", off).text, "Silence notifications");
            const on = context();
            on.state.dnd = true;
            compare(Catalogue.describe("toggle.dnd", on).text, "Allow notifications");
        }

        function test_recording_actions_have_separate_start_and_stop_state_rules() {
            const stopped = context();
            stopped.state.recording = false;
            const stopRow = Catalogue.describe("capture.stop", stopped);
            compare(stopRow.available, false);
            compare(stopRow.unavailableReason, "Not applicable in the current state: recording");

            const recording = context();
            recording.state.recording = true;
            compare(Catalogue.describe("capture.stop", recording).available, true);
            const start = Catalogue.prepare("capture.record", recording, false);
            compare(start.ok, true);
            compare(start.execution.kind, "workflow");
            compare(start.execution.target, "recording");
            compare(recording.state.recording, true);
        }

        function test_prepare_rechecks_snapshot_and_enforces_confirmation() {
            const changed = context();
            compare(Catalogue.describe("session.lock", changed).available, true);
            changed.commands["system-lock"] = false;
            const unavailable = Catalogue.prepare("session.lock", changed, true);
            compare(unavailable.ok, false);
            compare(unavailable.error, "unavailable");
            compare(unavailable.message, "Command unavailable: system-lock");

            const unknown = Catalogue.prepare("not.an.action", context(), true);
            compare(unknown.ok, false);
            compare(unknown.error, "unknown-action");

            const shutdownUnavailable = context();
            shutdownUnavailable.commands["system-shutdown"] = false;
            const bypass = Catalogue.prepare("session.shutdown", shutdownUnavailable, true);
            compare(bypass.ok, false);
            compare(bypass.error, "unavailable");

            const shutdown = context();
            const unconfirmed = Catalogue.prepare("session.shutdown", shutdown, false);
            compare(unconfirmed.ok, false);
            compare(unconfirmed.error, "confirmation-required");
            compare(unconfirmed.message, "Shut down?");
            compare(Catalogue.prepare("session.shutdown", shutdown, true).ok, true);
        }

        function test_prepare_returns_immutable_literal_argv() {
            const plan = Catalogue.prepare("help.hyprland", context(), true);

            compare(plan.ok, true);
            compare(plan.execution.kind, "command");
            compare(plan.execution.argv[0], "launch-webapp");
            compare(plan.execution.argv[1], "https://wiki.hypr.land/");
            verify(Object.isFrozen(plan.execution));
            verify(Object.isFrozen(plan.execution.argv));
            compare(plan.execution, Catalogue.get("help.hyprland").execution);
        }

        function test_destructive_actions_require_explicit_confirmation() {
            const commands = {
                "system-logout": true,
                "system-reboot": true,
                "system-shutdown": true,
                "harmony-reminder": true
            };
            for (const id of ["session.logout", "session.restart", "session.shutdown", "reminder.clear"]) {
                for (const consent of [undefined, false, 1, "true",
                    {},
                    []])
                    compare(Catalogue.prepare(id, {
                        commands: commands
                    }, consent).error, "confirmation-required", id);
                verify(Catalogue.prepare(id, {
                    commands: commands
                }, true).ok);
            }
        }

        function test_missing_observations_never_guess_active_state() {
            const snapshot = {
                handlers: {
                    "control.dnd.toggle": true
                }
            };
            const row = Catalogue.describe("toggle.dnd", snapshot);
            compare(row.state, null);
            verify(!row.available);
            snapshot.state = {
                dnd: null
            };
            verify(!Catalogue.describe("toggle.dnd", snapshot).available);
            snapshot.state = {
                dnd: false
            };
            verify(Catalogue.describe("toggle.dnd", snapshot).available);
        }

        function test_inherited_command_is_not_an_availability_probe() {
            const commands = Object.create({
                "system-lock": true
            });
            compare(Catalogue.prepare("session.lock", {
                commands: commands
            }).error, "unavailable");
            commands["system-lock"] = true;
            verify(Catalogue.prepare("session.lock", {
                commands: commands
            }).ok);
        }

        function test_unmatched_search_returns_no_actions() {
            compare(Catalogue.search("unmatched-executable; $(echo unsafe)", {}).length, 0);
        }
    }
}
