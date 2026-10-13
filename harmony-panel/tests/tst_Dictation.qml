pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Panel
import "../Dictation.js" as Dictation
import "../components" as Shared

TestCase {
    id: tests
    name: "Dictation"
    when: windowShown
    width: 400
    height: 850
    visible: true

    QtObject {
        id: fake
        property bool settingsAvailable: true
        property var snapshot: Dictation.empty()
        property var requests: []
        property var held: ({})
        property bool lostRequest: false
        property string feedback: Dictation.feedback(snapshot, true)
        function shownValue(key) { return Dictation.shownValue(snapshot, held, key); }
        function pendingFor(key) { return Dictation.pendingFor(snapshot, key); }
        function blockedReason(key) { return Dictation.blockedReason(snapshot, key); }
        function select(key, value) {
            lostRequest = false;
            const decision = Dictation.selectDecision(snapshot, held, key, value);
            if (!decision.send) return false;
            if (decision.hold && !Object.prototype.hasOwnProperty.call(held, key))
                held = Object.assign({}, held, { [key]: shownValue(key) });
            requests = requests.concat([
                {
                    key: key,
                    value: value
                }
            ]);
            return true;
        }
    }
    Component {
        id: menuComponent
        Panel.AudioMenu {
            width: 360
            animationsEnabled: false
            microphone: true
            dictationController: fake
        }
    }
    Component {
        id: indicatorComponent
        Panel.DictationIndicator {
            controller: fake
        }
    }
    Component {
        id: defaultChoiceComponent
        Shared.PopupChoice {
            model: ["One", "Two"]
            animationsEnabled: false
        }
    }
    function snapshot() {
        const value = Dictation.empty();
        value.available = true;
        value.engine = "whisper";
        value.settingsAvailable = true;
        value.state = "idle";
        value.configured = {
            "whisper.model": "base.en",
            "whisper.language": "auto",
            "audio.device": "default",
            "output.mode": "type"
        };
        value.choices = {
            "whisper.model": ["base.en", "small"],
            "whisper.language": ["auto", "en"],
            "audio.device": ["default", "USB"],
            "output.mode": ["type", "clipboard"]
        };
        return value;
    }
    function init() {
        failOnWarning(/.*/);
        fake.snapshot = snapshot();
        fake.settingsAvailable = true;
        fake.requests = [];
        fake.held = ({});
        fake.lostRequest = false;
    }
    function test_parser_rejects_unapproved_keys_and_malformed_snapshots() {
        verify(Dictation.valid(fake.snapshot));
        let value = snapshot();
        value.configured["whisper.remote_api_key"] = "fixture";
        verify(!Dictation.valid(value));
        value = snapshot();
        value.elapsed = -1;
        verify(!Dictation.valid(value));
        value = snapshot();
        value.state = "new-state";
        verify(!Dictation.valid(value));
        value = snapshot();
        value.choices["whisper.model"] = ["bad\nvalue"];
        verify(!Dictation.valid(value));
    }
    function test_parakeet_fixed_language_and_engine_aware_choices() {
        let value = snapshot();
        value.engine = "parakeet";
        value.configured = {
            "parakeet.model": "parakeet-unified-en-0.6b",
            "audio.device": "default",
            "output.mode": "type"
        };
        value.choices = {
            "parakeet.model": ["parakeet-unified-en-0.6b"],
            "audio.device": ["default", "USB"],
            "output.mode": ["type", "clipboard"]
        };
        verify(Dictation.valid(value));
        fake.snapshot = value;
        const menu = createTemporaryObject(menuComponent, tests);
        mouseClick(findChild(menu, "dictationDisclosure"));
        const language = findChild(menu, "dictationFixedLanguage1");
        verify(language.visible);
        compare(language.text, "English");
        verify(!findChild(menu, "dictationChoice1").visible);
        const model = findChild(menu, "dictationChoice0");
        model.activated(0);
        compare(fake.requests.length, 0);
        compare(Dictation.selectDecision(value, {}, "parakeet.model", value.configured["parakeet.model"]).reason, "unchanged");
        model.popup.open();
        tryCompare(model.popup, "visible", true);
        fake.snapshot = snapshot();
        tryCompare(model.popup, "visible", false);
        value.configured["parakeet.model"] = "parakeet-tdt-0.6b-v3";
        fake.snapshot = value;
        compare(language.text, "Automatic");
        value.pending = {
            "whisper.language": "en"
        };
        verify(!Dictation.valid(value));
    }
    function test_settings_autoqueue_and_readback_remain_distinct() {
        const menu = createTemporaryObject(menuComponent, tests);
        verify(menu);
        const disclosure = findChild(menu, "dictationDisclosure");
        verify(disclosure.visible);
        const chevron = findChild(disclosure, "disclosureChevron");
        verify(chevron);
        compare(chevron.kind, "down");
        compare(disclosure.Accessible.checked, false);
        mouseClick(disclosure);
        compare(chevron.kind, "up");
        compare(chevron.color, disclosure.textColor);
        compare(disclosure.Accessible.checked, true);
        const choice = findChild(menu, "dictationChoice1");
        const feedback = findChild(menu, "dictationFeedback");
        compare(choice.displayText, "auto");
        verify(choice.Accessible.description.includes("Running value unverified"));
        verify(!feedback.visible);
        choice.activated(1);
        compare(fake.requests.length, 1);
        compare(fake.shownValue("whisper.language"), "auto");
        verify(!fake.shownValue("whisper.language").includes(" · Pending"));
        compare(fake.requests[0].key, "whisper.language");
        compare(fake.requests[0].value, "en");
        let value = snapshot();
        value.pending = {
            "whisper.language": "en"
        };
        value.phase = "queued";
        fake.snapshot = value;
        verify(fake.pendingFor("whisper.language"));
        compare(fake.shownValue("whisper.language"), "auto");
        compare(choice.displayText, "en · Pending");
        compare(choice.currentIndex, 1);
        verify(choice.Accessible.description.includes("Pending: en"));
        verify(choice.Accessible.description.includes("Configured: auto"));
        verify(feedback.visible);
        compare(findChild(menu, "dictationChoice0").displayText, "base.en");
        menu.reset();
        compare(fake.snapshot.pending["whisper.language"], "en");
        compare(fake.requests.length, 1);
        value = snapshot();
        value.configured["whisper.language"] = "en";
        value.applied = value.configured;
        fake.snapshot = value;
        fake.held = Dictation.pruneHeld(value, fake.held);
        compare(fake.shownValue("whisper.language"), "en");
        verify(choice.Accessible.description.includes("Running value confirmed"));
        compare(feedback.text, "");
        compare(choice.displayText, "en");
    }
    function test_flat_fields_share_rows_and_group_gap() {
        const menu = createTemporaryObject(menuComponent, tests);
        mouseClick(findChild(menu, "dictationDisclosure"));
        wait(0);
        let previous;
        for (let i = 0; i < 4; ++i) {
            const label = findChild(menu, "dictationLabel" + i);
            const choice = findChild(menu, "dictationChoice" + i);
            verify(choice.flat);
            compare(choice.background.color.a, 0);
            compare(choice.contentItem.horizontalAlignment, Text.AlignRight);
            const labelOrigin = label.mapToItem(menu, 0, 0);
            const valueOrigin = choice.contentItem.mapToItem(menu, 0, 0);
            const choiceOrigin = choice.mapToItem(menu, 0, 0);
            fuzzyCompare(labelOrigin.y + label.height / 2, valueOrigin.y + choice.contentItem.height / 2, 1);
            verify(labelOrigin.x + label.width <= valueOrigin.x);
            verify(choiceOrigin.x + choice.width <= menu.width);
            if (previous)
                compare(choiceOrigin.y - previous.bottom, i === 2 ? 12 : 0);
            previous = {
                bottom: choiceOrigin.y + choice.height
            };
        }
        const settings = findChild(menu, "dictationSettings");
        const disclosure = findChild(menu, "dictationDisclosure");
        verify(disclosure instanceof Shared.PopupDisclosure);
        compare(disclosure.height, disclosure.implicitHeight);
        compare(settings.mapToItem(menu, 0, settings.height).y, previous.bottom);
    }
    function test_all_dropdowns_render_visible_choice_labels() {
        const menu = createTemporaryObject(menuComponent, tests);
        mouseClick(findChild(menu, "dictationDisclosure"));
        for (let pass = 0; pass < 2 * Dictation.keys.length; ++pass) {
            const i = pass % Dictation.keys.length;
            const choice = findChild(menu, "dictationChoice" + i);
            const values = fake.snapshot.choices[Dictation.keys[i]];
            compare(choice.count, values.length);
            choice.popup.open();
            tryCompare(choice.popup, "opened", true);
            const list = choice.popup.list;
            tryCompare(list, "count", values.length);
            wait(20);
            verify(list.width > 0 && list.height > 0, JSON.stringify({
                width: list.width,
                height: list.height,
                contentHeight: list.contentHeight,
                popupHeight: choice.popup.height,
                implicitHeight: choice.popup.implicitHeight,
                hostHeight: choice.popup.host.height
            }));
            const option = list.itemAtIndex(0);
            verify(option !== null);
            compare(option.label.text, values[0]);
            verify(option.visible && option.width > 0 && option.height > 0);
            verify(option.contentItem.visible && option.contentItem.width > 0);
            const value = snapshot();
            value.choices[Dictation.keys[i]] = ["Updated fixture choice"];
            fake.snapshot = value;
            tryCompare(list, "count", 1);
            tryCompare(list.itemAtIndex(0).label, "text", "Updated fixture choice");
            verify(list.height > 0);
            choice.popup.close();
            fake.snapshot = snapshot();
        }
    }
    function test_pending_error_and_collapse_preserve_focus_and_requests() {
        const menu = createTemporaryObject(menuComponent, tests);
        const disclosure = findChild(menu, "dictationDisclosure");
        mouseClick(disclosure);
        const choice = findChild(menu, "dictationChoice2");
        let value = snapshot();
        value.pending = {
            "audio.device": "USB"
        };
        value.phase = "failed";
        value.error = "config_conflict";
        fake.snapshot = value;
        const feedback = findChild(menu, "dictationFeedback");
        verify(feedback.visible);
        compare(feedback.text, "Settings changed elsewhere. Choose again.");
        compare(choice.displayText, "USB · Pending");
        choice.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        tryCompare(choice.popup, "visible", true);
        const list = choice.popup.list;
        tryVerify(() => list.itemAtIndex(1) !== null);
        verify(list.itemAtIndex(1).selectionMarked);
        verify(!list.itemAtIndex(0).selectionMarked);
        keyClick(Qt.Key_Up);
        compare(choice.highlightedIndex, 0);
        verify(list.itemAtIndex(1).selectionMarked);
        findChild(menu, "dictationSettings").expanded = false;
        tryCompare(choice.popup, "visible", false);
        verify(disclosure.activeFocus);
        compare(fake.requests.length, 0);
        compare(fake.snapshot.pending["audio.device"], "USB");
    }
    function test_disclosure_inherits_audio_icon_profile() {
        const menu = createTemporaryObject(menuComponent, tests);
        menu.iconProfile = "waybar";
        const chevron = findChild(findChild(menu, "dictationDisclosure"), "disclosureChevron");
        compare(chevron.profile, menu.iconProfile);
        compare(chevron.fontFamily, menu.iconFontFamily);
    }
    function test_shared_choice_retains_filled_default_and_quiet_focus_is_local() {
        const original = createTemporaryObject(defaultChoiceComponent, tests);
        verify(!original.flat);
        verify(original.background.color.a > 0);
        compare(original.contentItem.horizontalAlignment, Text.AlignLeft);
        const foreground = original.contentItem.color;
        original.enabled = false;
        compare(original.contentItem.color, foreground);
        const menu = createTemporaryObject(menuComponent, tests);
        mouseClick(findChild(menu, "dictationDisclosure"));
        const choice = findChild(menu, "dictationChoice0");
        choice.forceActiveFocus(Qt.TabFocusReason);
        verify(choice.background.color.a > 0);
        verify(choice.background.color.a < 0.05);
        const backgroundOrigin = choice.background.mapToItem(menu, 0, 0);
        const labelOrigin = choice.contentItem.mapToItem(menu, 0, 0);
        verify(backgroundOrigin.x <= labelOrigin.x);
        verify(backgroundOrigin.x + choice.background.width >= labelOrigin.x + choice.contentItem.width);
        keyClick(Qt.Key_Space);
        tryCompare(choice.popup, "visible", true);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        tryCompare(choice.popup, "visible", false);
        compare(fake.requests.length, 1);
        compare(fake.requests[0].key, "whisper.model");
        compare(fake.requests[0].value, "small");
        compare(choice.displayText, "base.en");
        verify(choice.activeFocus);
    }
    function test_optional_settings_hidden_for_output_or_missing_tool() {
        const menu = createTemporaryObject(menuComponent, tests);
        const disclosure = findChild(menu, "dictationDisclosure");
        verify(disclosure.visible);
        menu.microphone = false;
        verify(!disclosure.visible);
        menu.microphone = true;
        fake.settingsAvailable = false;
        verify(!disclosure.visible);
        compare(fake.requests.length, 0);
    }
    function test_dropdown_mask_close_and_focus_restore() {
        const menu = createTemporaryObject(menuComponent, tests);
        mouseClick(findChild(menu, "dictationDisclosure"));
        const choice = findChild(menu, "dictationChoice0");
        choice.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        tryCompare(choice.popup, "visible", true);
        verify(menu.dropdownSurface !== null);
        keyClick(Qt.Key_Escape);
        tryCompare(choice.popup, "visible", false);
        verify(choice.activeFocus);
        choice.popup.open();
        menu.closeDropdown();
        verify(!choice.popup.visible);
    }
    function test_recording_feedback_never_invents_elapsed_and_unknown_is_visible() {
        const indicator = createTemporaryObject(indicatorComponent, tests);
        verify(!indicator.visible);
        let value = snapshot();
        value.state = "recording";
        fake.snapshot = value;
        compare(indicator.label, "Recording");
        verify(indicator.recording);
        value = Object.assign({}, value, {
            elapsed: 65
        });
        fake.snapshot = value;
        compare(indicator.label, "1:05");
        fake.snapshot = Object.assign({}, value, {
            state: "transcribing",
            elapsed: null
        });
        compare(indicator.label, "Transcribing");
        verify(!indicator.recording);
        fake.snapshot = Dictation.empty();
        compare(indicator.label, "Dictation unknown");
        verify(indicator.visible);
        fake.snapshot = snapshot();
        verify(!indicator.visible);
    }
    function test_optional_worker_fields_validate_and_normalize_for_rollback() {
        let value = snapshot();
        delete value.waitingFor;
        delete value.inFlight;
        delete value.settingsError;
        verify(Dictation.valid(value));
        const normalized = Dictation.normalize(value);
        compare(normalized.waitingFor, "");
        compare(normalized.inFlight, []);
        compare(normalized.settingsError, "");
        for (const waiting of ["", "dictation", "meeting", "service"]) {
            value.waitingFor = waiting;
            verify(Dictation.valid(value));
        }
        for (const entry of [{waitingFor: "unknown"}, {waitingFor: null}, {inFlight: {}},
                {inFlight: ["parakeet.model"]}, {inFlight: ["audio.device", "audio.device"]},
                {settingsError: null}, {settingsError: "Bad error"}]) {
            verify(!Dictation.valid(Object.assign({}, snapshot(), entry)));
        }
        verify(Dictation.valid(Object.assign({}, snapshot(), {inFlight: ["audio.device"], settingsError: "config_conflict"})));
    }
    function test_select_decisions_retry_cancel_and_restart_lockout() {
        const key = "whisper.language";
        compare(Dictation.selectDecision(fake.snapshot, {}, key, "auto"), {send: false, hold: false, reason: "unchanged"});
        compare(Dictation.selectDecision(fake.snapshot, {}, "bad", "auto").reason, "invalid");
        compare(Dictation.selectDecision(fake.snapshot, {}, key, "bad").reason, "invalid");
        verify(fake.select(key, "en"));
        compare(fake.held[key], "auto");
        let value = snapshot();
        value.pending[key] = "en";
        value.phase = "queued";
        fake.snapshot = value;
        verify(fake.pendingFor(key));
        compare(Dictation.selectDecision(value, fake.held, key, "auto"), {send: true, hold: false, reason: ""});
        verify(fake.select(key, "auto"));
        compare(fake.requests[1], {key: key, value: "auto"});
        value.inFlight = [key];
        value.phase = "applying";
        fake.snapshot = Object.assign({}, value);
        compare(fake.blockedReason("audio.device"), "Restarting dictation…");
        compare(fake.blockedReason(key), "");
        verify(!fake.select("audio.device", "USB"));
        verify(!fake.select(key, "auto"));
        compare(Dictation.selectDecision(value, fake.held, key, "auto").reason, "in-flight");
        compare(fake.requests.length, 2);
        value.settingsError = "restart_unconfirmed";
        compare(Dictation.blockedReason(value, key), "Dictation restart not confirmed yet.");
        compare(Dictation.selectDecision(value, fake.held, key, "en").reason, "blocked");
        value.inFlight = [];
        value.settingsError = "config_conflict";
        value.phase = "failed";
        value.pending["audio.device"] = "USB";
        fake.snapshot = Object.assign({}, value);
        verify(!fake.pendingFor(key));
        verify(fake.select(key, "auto"));
        compare(fake.requests[2], {key: key, value: "auto"});
        compare(fake.snapshot.pending["audio.device"], "USB");
        compare(fake.held[key], "auto");
    }
    function test_hold_ends_only_when_neither_pending_nor_in_flight() {
        const held = {"whisper.language": "auto", "audio.device": "default"};
        let value = snapshot();
        value.configured["whisper.language"] = "en";
        value.pending["whisper.language"] = "en";
        value.inFlight = ["audio.device"];
        compare(Dictation.pruneHeld(value, held), held);
        compare(Dictation.shownValue(value, held, "whisper.language"), "auto");
        value.pending = ({});
        const remaining = Dictation.pruneHeld(value, held);
        compare(remaining, {"audio.device": "default"});
        compare(Dictation.shownValue(value, remaining, "whisper.language"), "en");
        value.inFlight = [];
        value.error = "write_in_flight";
        compare(Dictation.pruneHeld(value, remaining), {});
        verify(!Dictation.pendingFor(value, "audio.device"));
        compare(Dictation.settingsFeedback(value, false), "");
        compare(Dictation.shownValue(value, {}, "missing"), "");
    }
    function test_admission_acknowledgements_preserve_newer_choices_and_cancels() {
        const first = "whisper.language";
        const second = "audio.device";
        const held = {[first]: "auto", [second]: "default"};
        const outstanding = {[first]: {id: 1, value: "en"}, [second]: {id: 2, value: "USB"}};
        const value = snapshot();
        value.id = 1;
        value.pending[first] = "en";
        let result = Dictation.reconcileAdmissions(value, outstanding);
        compare(result.outstanding, {[second]: outstanding[second]});
        compare(result.snapshot.pending, {[first]: "en", [second]: "USB"});
        compare(Dictation.pruneHeld(result.snapshot, held), held);
        // A newer choice of the same key, including cancellation to the held
        // value, must not be retired by the first choice's acknowledgement.
        for (const desired of ["en", "auto"]) {
            result = Dictation.reconcileAdmissions(value, {[first]: {id: 3, value: desired}});
            compare(result.snapshot.pending[first], desired);
            compare(result.outstanding[first].id, 3);
        }
        // A refusal for id 2 clears its admission and hold, not a later id 3.
        value.id = 2;
        value.pending = ({});
        value.inFlight = [first];
        result = Dictation.reconcileAdmissions(value, {[first]: {id: 3, value: "auto"}, [second]: outstanding[second]});
        compare(result.snapshot.pending, {[first]: "auto"});
        compare(Dictation.pruneHeld(result.snapshot, held), {[first]: "auto"});
        // Record requests also advance the cumulative acknowledgement ID.
        value.id = 4;
        value.inFlight = [];
        result = Dictation.reconcileAdmissions(value, result.outstanding);
        compare(result.outstanding, {});
        compare(result.snapshot.pending, {});
        compare(Dictation.pruneHeld(result.snapshot, held), {});
    }
    function test_settings_feedback_ignores_record_outcomes_and_retains_lost_request() {
        let value = snapshot();
        value.settingsError = "config_conflict";
        for (const error of ["record_unconfirmed", ""]) {
            value.error = error;
            compare(Dictation.settingsFeedback(value, false), "Settings changed elsewhere. Choose again.");
        }
        value.settingsError = "";
        value.error = "record_unconfirmed";
        compare(Dictation.settingsFeedback(value, false), "");
        compare(Dictation.settingsFeedback(value, true), "Settings not confirmed.");
        compare(Dictation.errorLabel("command_failed"), "Settings not confirmed. Choose again to retry.");
        fake.lostRequest = true;
        verify(fake.select("whisper.language", "en"));
        verify(!fake.lostRequest);
    }
    function test_value_labels_and_parakeet_language_follow_shown_model() {
        const codes = ["auto", "en", "de", "es", "fr", "it", "pt", "nl", "ru", "ja", "ko", "zh"];
        const labels = ["Automatic", "English", "German", "Spanish", "French", "Italian", "Portuguese", "Dutch", "Russian", "Japanese", "Korean", "Chinese"];
        for (let i = 0; i < codes.length; ++i)
            compare(Dictation.valueLabel("whisper.language", codes[i]), labels[i]);
        compare(Dictation.valueLabel("whisper.language", "pl"), "pl");
        compare(Dictation.valueLabel("whisper.language", "constructor"), "constructor");
        compare(Dictation.valueLabel("whisper.language", "en,fr"), "English, French");
        for (const pair of [["auto", "Automatic"], ["default", "System default"], ["type", "Type"], ["paste", "Paste"], ["clipboard", "Clipboard"], ["file", "File"], ["", "Unknown"], ["USB", "USB"]])
            compare(Dictation.valueLabel("audio.device", pair[0]), pair[1]);
        const value = snapshot();
        for (const model of ["parakeet-unified-en-0.6b", "parakeet-tdt-0.6b-v2", "parakeet-tdt-0.6b-v2-int8"])
            compare(Dictation.languageLabel(Object.assign({}, value, {configured: {"parakeet.model": model}})), "English");
        for (const model of ["parakeet-tdt-0.6b-v3", "parakeet-tdt-0.6b-v3-int8"])
            compare(Dictation.languageLabel(Object.assign({}, value, {configured: {"parakeet.model": model}})), "Automatic");
        value.configured = {"parakeet.model": "custom"};
        value.pending = {"parakeet.model": "parakeet-tdt-0.6b-v3"};
        compare(Dictation.languageLabel(value), "Unknown");
        compare(Dictation.languageLabel(value, {"parakeet.model": "parakeet-unified-en-0.6b"}), "English");
    }
}
