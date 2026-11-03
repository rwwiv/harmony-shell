pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Panel
import "../Dictation.js" as Dictation
import "../components" as Shared
import "../components/PanelStyle.js" as Style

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
        property bool available: true
        property var snapshot: Dictation.empty()
        property var requests: []
        property var held: ({})
        property bool lostRequest: false
        property string feedback: Dictation.feedback(snapshot, true)
        property string settingsFeedback: Dictation.settingsFeedback(snapshot, lostRequest)
        function shownValue(key) {
            return Dictation.shownValue(snapshot, held, key);
        }
        function pendingFor(key) {
            return Dictation.pendingFor(snapshot, key);
        }
        function blockedReason(key) {
            return Dictation.blockedReason(snapshot, key);
        }
        function select(key, value) {
            lostRequest = false;
            const decision = Dictation.selectDecision(snapshot, held, key, value);
            if (!decision.send)
                return false;
            if (decision.hold && !Object.prototype.hasOwnProperty.call(held, key))
                held = Object.assign({}, held, {
                    [key]: shownValue(key)
                });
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
        Shared.PopupSelector {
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
        fake.available = true;
        fake.requests = [];
        fake.held = ({});
        fake.lostRequest = false;
    }
    function makeMenu() {
        const menu = createTemporaryObject(menuComponent, tests);
        verify(waitForRendering(menu));
        wait(0);
        return menu;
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
        const menu = makeMenu();
        mouseClick(findChild(menu, "dictationDisclosure"));
        const language = findChild(menu, "dictationChoice1");
        verify(language.reading);
        compare(language.displayText, "English");
        const model = findChild(menu, "dictationChoice0");
        verify(model.reading);
        model.choose(0);
        compare(fake.requests.length, 0);
        compare(Dictation.selectDecision(value, {}, "parakeet.model", value.configured["parakeet.model"]).reason, "unchanged");
        model.openList();
        verify(!model.dropdown.visible);
        fake.snapshot = snapshot();
        verify(!model.reading);
        model.openList();
        tryCompare(model.dropdown, "visible", true);
        value.configured["parakeet.model"] = "parakeet-tdt-0.6b-v3";
        fake.snapshot = value;
        compare(language.displayText, "Automatic");
        tryCompare(model.dropdown, "visible", false);
        value.pending = {
            "whisper.language": "en"
        };
        verify(!Dictation.valid(value));
    }
    function test_settings_autoqueue_and_readback_remain_distinct() {
        const menu = makeMenu();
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
        compare(choice.displayText, "Automatic");
        compare(choice.field.Accessible.description, "");
        verify(!feedback.visible);
        choice.choose(1);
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
        compare(choice.displayText, "Automatic");
        compare(choice.currentIndex, 0);
        compare(choice.field.Accessible.description, "Pending: English");
        verify(!choice.waitingMark.visible);
        tryCompare(choice.waitingMark, "visible", true, 400);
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
        compare(choice.field.Accessible.description, "");
        compare(feedback.text, "");
        compare(choice.displayText, "English");
    }
    function test_label_above_fields_share_geometry_and_group_gap() {
        const menu = makeMenu();
        mouseClick(findChild(menu, "dictationDisclosure"));
        wait(0);
        verify(waitForRendering(menu));
        let previous;
        for (let i = 0; i < 4; ++i) {
            const label = findChild(menu, "dictationLabel" + i);
            const choice = findChild(menu, "dictationChoice" + i);
            compare(choice.commit, "request");
            verify(choice.field.background.color.a > 0);
            const labelOrigin = label.mapToItem(menu, 0, 0);
            const valueOrigin = choice.field.mapToItem(menu, 0, 0);
            const choiceOrigin = choice.mapToItem(menu, 0, 0);
            compare(labelOrigin.x, valueOrigin.x);
            compare(valueOrigin.y - labelOrigin.y - label.height, Style.spaceAttached);
            verify(choiceOrigin.x + choice.width <= menu.width);
            if (previous)
                compare(choiceOrigin.y - previous.bottom, i === 2 ? Style.popupGroupSpacing : Style.spaceRelated);
            previous = {
                bottom: choiceOrigin.y + choice.height
            };
        }
        const settings = findChild(menu, "dictationSettings");
        const disclosure = findChild(menu, "dictationDisclosure");
        verify(disclosure instanceof Shared.PopupDisclosure);
        compare(disclosure.height, disclosure.implicitHeight);
        compare(findChild(menu, "dictationChoice0").mapToItem(menu, 0, 0).y - disclosure.mapToItem(menu, 0, disclosure.height).y, Style.popupDisclosureSpacing);
        compare(settings.mapToItem(menu, 0, settings.height).y, previous.bottom);
    }
    function test_all_dropdowns_render_visible_choice_labels() {
        const menu = makeMenu();
        mouseClick(findChild(menu, "dictationDisclosure"));
        for (let pass = 0; pass < 2 * Dictation.keys.length; ++pass) {
            const i = pass % Dictation.keys.length;
            const choice = findChild(menu, "dictationChoice" + i);
            const values = fake.snapshot.choices[Dictation.keys[i]];
            compare(choice.model.length, values.length);
            choice.openList();
            tryCompare(choice.dropdown, "opened", true);
            const list = choice.choiceList;
            tryCompare(list, "count", values.length);
            wait(20);
            verify(list.width > 0 && list.height > 0, JSON.stringify({
                width: list.width,
                height: list.height,
                contentHeight: list.contentHeight,
                popupHeight: choice.dropdown.height,
                implicitHeight: choice.dropdown.implicitHeight,
                hostHeight: choice.dropdown.host.height
            }));
            const option = list.itemAtIndex(0);
            verify(option !== null);
            compare(option.label.text, Dictation.valueLabel(Dictation.keys[i], values[0]));
            verify(option.visible && option.width > 0 && option.height > 0);
            verify(option.contentItem.visible && option.contentItem.width > 0);
            const value = snapshot();
            value.choices[Dictation.keys[i]] = ["Updated fixture choice"];
            fake.snapshot = value;
            tryCompare(list, "count", 1);
            tryCompare(list.itemAtIndex(0).label, "text", "Updated fixture choice");
            verify(list.height > 0);
            choice.dropdown.close();
            fake.snapshot = snapshot();
        }
    }
    function test_pending_error_and_collapse_preserve_focus_and_requests() {
        const menu = makeMenu();
        const disclosure = findChild(menu, "dictationDisclosure");
        mouseClick(disclosure);
        const choice = findChild(menu, "dictationChoice2");
        let value = snapshot();
        value.pending = {
            "audio.device": "USB"
        };
        value.phase = "failed";
        value.settingsError = "config_conflict";
        fake.snapshot = value;
        const feedback = findChild(menu, "dictationFeedback");
        verify(feedback.visible);
        compare(feedback.text, "Settings changed elsewhere. Choose again.");
        compare(choice.displayText, "System default");
        choice.field.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        tryCompare(choice.dropdown, "visible", true);
        const list = choice.choiceList;
        tryVerify(() => list.itemAtIndex(1) !== null);
        verify(list.itemAtIndex(0).selectionMarked);
        verify(!list.itemAtIndex(1).selectionMarked);
        keyClick(Qt.Key_Down);
        compare(list.currentIndex, 1);
        verify(list.itemAtIndex(0).selectionMarked);
        findChild(menu, "dictationSettings").expanded = false;
        tryCompare(choice.dropdown, "visible", false);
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
    function test_shared_selector_defaults_and_dictation_uses_filled_selector() {
        const original = createTemporaryObject(defaultChoiceComponent, tests);
        compare(original.commit, "draft");
        verify(original.field.background.color.a > 0);
        compare(original.valueLabel.horizontalAlignment, Text.AlignLeft);
        compare(original.valueLabel.color, Shared.PopupStyle.foreground);
        original.enabled = false;
        compare(original.valueLabel.color, Shared.PopupStyle.disabledText);
        const menu = makeMenu();
        mouseClick(findChild(menu, "dictationDisclosure"));
        const choice = findChild(menu, "dictationChoice0");
        choice.field.forceActiveFocus(Qt.TabFocusReason);
        verify(choice.field.background.color.a > 0);
        const backgroundOrigin = choice.field.background.mapToItem(menu, 0, 0);
        const labelOrigin = choice.valueLabel.mapToItem(menu, 0, 0);
        verify(backgroundOrigin.x <= labelOrigin.x);
        verify(backgroundOrigin.x + choice.field.background.width >= labelOrigin.x + choice.valueLabel.width);
        keyClick(Qt.Key_Space);
        tryCompare(choice.dropdown, "visible", true);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        tryCompare(choice.dropdown, "visible", false);
        compare(fake.requests.length, 1);
        compare(fake.requests[0].key, "whisper.model");
        compare(fake.requests[0].value, "small");
        compare(choice.displayText, "base.en");
        verify(choice.field.activeFocus);
    }
    function test_presence_is_decided_at_opening() {
        const menu = createTemporaryObject(menuComponent, tests);
        const disclosure = findChild(menu, "dictationDisclosure");
        verify(disclosure.visible);
        menu.microphone = false;
        menu.reset();
        verify(!disclosure.visible);
        menu.microphone = true;
        menu.reset();
        fake.settingsAvailable = false;
        verify(disclosure.visible);
        menu.reset();
        verify(!disclosure.visible);
        fake.settingsAvailable = true;
        verify(!disclosure.visible);
        menu.reset();
        verify(disclosure.visible);
        compare(fake.requests.length, 0);
    }
    function test_dropdown_mask_close_and_focus_restore() {
        const menu = makeMenu();
        mouseClick(findChild(menu, "dictationDisclosure"));
        const choice = findChild(menu, "dictationChoice0");
        choice.field.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        tryCompare(choice.dropdown, "visible", true);
        verify(menu.dropdownSurface !== null);
        keyClick(Qt.Key_Escape);
        tryCompare(choice.dropdown, "visible", false);
        verify(choice.field.activeFocus);
        choice.openList();
        menu.closeDropdown();
        verify(!choice.dropdown.visible);
    }
    function test_omitted_at_initial_open_and_arrival_waits_for_reopen() {
        fake.settingsAvailable = false;
        fake.available = false;
        const menu = makeMenu();
        const settings = findChild(menu, "dictationSettings");
        verify(!settings.visible);
        fake.available = true;
        verify(!settings.visible);
        fake.settingsAvailable = true;
        verify(!settings.visible);
        menu.reset();
        verify(settings.visible);
        menu.closed();
        compare(fake.requests.length, 0);
        fake.settingsAvailable = false;
        menu.reset();
        verify(!settings.visible);
        const output = createTemporaryObject(menuComponent, tests, {
            microphone: false
        });
        fake.settingsAvailable = true;
        output.reset();
        verify(!findChild(output, "dictationSettings").visible);
    }
    function test_reading_inventory_refresh_preserves_mapped_geometry() {
        const menu = makeMenu();
        mouseClick(findChild(menu, "dictationDisclosure"));
        verify(waitForRendering(menu));
        const choice = findChild(menu, "dictationChoice0");
        const next = findChild(menu, "dictationChoice1");
        const before = choice.field.mapToItem(menu, 0, 0);
        const nextBefore = next.mapToItem(menu, 0, 0);
        const height = choice.height;
        let value = snapshot();
        value.choices["whisper.model"] = ["base.en"];
        fake.snapshot = value;
        verify(choice.reading);
        choice.openList();
        verify(!choice.dropdown.visible);
        compare(choice.field.Accessible.role, Accessible.StaticText);
        verify(waitForRendering(menu));
        compare(choice.field.mapToItem(menu, 0, 0), before);
        compare(next.mapToItem(menu, 0, 0), nextBefore);
        compare(choice.height, height);
        fake.snapshot = snapshot();
        verify(!choice.reading);
        compare(choice.field.mapToItem(menu, 0, 0), before);
        compare(next.mapToItem(menu, 0, 0), nextBefore);
    }
    function test_wait_failure_priority_unknown_and_record_outcomes() {
        const menu = makeMenu();
        const line = findChild(menu, "dictationFeedback");
        const choice = findChild(menu, "dictationChoice0");
        for (const pair of [["dictation", "Waiting for dictation to finish."], ["meeting", "Waiting for the meeting to end."], ["service", "Waiting for the dictation service."]]) {
            const value = snapshot();
            value.waitingFor = pair[0];
            value.phase = "queued";
            fake.snapshot = value;
            compare(line.text, pair[1]);
            verify(line.visible);
            verify(!findChild(menu, "dictationSettings").expanded);
        }
        let value = snapshot();
        value.waitingFor = "meeting";
        value.settingsError = "config_conflict";
        fake.snapshot = value;
        compare(line.text, "Settings changed elsewhere. Choose again.");
        mouseClick(findChild(menu, "dictationDisclosure"));
        verify(waitForRendering(menu));
        const before = choice.field.mapToItem(menu, 0, 0);
        fake.settingsAvailable = false;
        for (let i = 0; i < 4; ++i) {
            const unknown = findChild(menu, "dictationChoice" + i);
            compare(unknown.displayText, "Unknown");
            verify(!unknown.ready);
            unknown.openList();
            verify(!unknown.dropdown.visible);
        }
        compare(line.text, "Settings changed elsewhere.");
        verify(!choice.ready);
        choice.openList();
        verify(!choice.dropdown.visible);
        compare(choice.field.mapToItem(menu, 0, 0), before);
        fake.settingsAvailable = true;
        compare(line.text, "Settings changed elsewhere. Choose again.");
        value = snapshot();
        value.error = "record_unconfirmed";
        fake.snapshot = value;
        compare(line.text, "");
        fake.lostRequest = true;
        compare(line.text, "Settings not confirmed.");
    }
    function test_batch_pending_peers_block_after_delay_and_fence_blocks_all() {
        const menu = makeMenu();
        mouseClick(findChild(menu, "dictationDisclosure"));
        verify(waitForRendering(menu));
        let value = snapshot();
        value.pending = {
            "whisper.model": "small",
            "whisper.language": "en"
        };
        value.inFlight = ["whisper.model", "whisper.language"];
        value.phase = "applying";
        fake.snapshot = value;
        const line = findChild(menu, "dictationFeedback");
        const peer = findChild(menu, "dictationChoice2");
        const model = findChild(menu, "dictationChoice0");
        verify(model.pending && !model.blocked);
        verify(peer.blocked && peer.field.enabled);
        compare(peer.field.Accessible.description, "Restarting dictation…");
        compare(peer.valueLabel.color, Shared.PopupStyle.foreground);
        compare(line.text, "");
        peer.field.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(!peer.dropdown.visible);
        mouseClick(peer.field);
        verify(!peer.dropdown.visible);
        compare(fake.requests.length, 0);
        tryCompare(peer.valueLabel, "color", Shared.PopupStyle.disabledText, 400);
        compare(line.text, "Restarting dictation…");
        verify(model.waitingMark.visible);
        verify(findChild(menu, "dictationChoice1").waitingMark.visible);
        peer.field.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        verify(findChild(menu, "dictationChoice3").field.activeFocus);
        value.settingsError = "restart_unconfirmed";
        fake.snapshot = Object.assign({}, value);
        for (let i = 0; i < 4; ++i) {
            const choice = findChild(menu, "dictationChoice" + i);
            verify(choice.blocked);
            compare(choice.field.Accessible.description, "Dictation restart not confirmed yet.");
            choice.openList();
            verify(!choice.dropdown.visible);
        }
        compare(line.text, "Dictation restart not confirmed yet.");
        menu.closed();
        compare(fake.snapshot.pending["whisper.model"], "small");
        menu.reset();
        compare(line.text, "Dictation restart not confirmed yet.");
        compare(fake.requests.length, 0);
    }
    function test_lost_worker_returns_focus_keeps_trigger_and_recovery_line() {
        const menu = makeMenu();
        const disclosure = findChild(menu, "dictationDisclosure");
        const settings = findChild(menu, "dictationSettings");
        mouseClick(disclosure);
        verify(waitForRendering(menu));
        const choice = findChild(menu, "dictationChoice0");
        choice.field.forceActiveFocus(Qt.TabFocusReason);
        choice.openList();
        verify(choice.dropdown.visible);
        fake.available = false;
        fake.settingsAvailable = false;
        fake.snapshot = Dictation.empty();
        fake.lostRequest = true;
        verify(settings.visible && disclosure.visible);
        verify(!choice.visible);
        verify(!choice.dropdown.visible);
        tryVerify(() => disclosure.activeFocus);
        compare(findChild(menu, "dictationFeedback").text, "Dictation unavailable.");
        fake.snapshot = snapshot();
        fake.available = true;
        fake.settingsAvailable = true;
        verify(choice.visible);
        compare(findChild(menu, "dictationFeedback").text, "Settings not confirmed.");
        choice.field.forceActiveFocus(Qt.TabFocusReason);
        choice.openList();
        keyClick(Qt.Key_Escape);
        verify(settings.expanded);
        verify(choice.field.activeFocus);
        keyClick(Qt.Key_Escape);
        verify(!settings.expanded);
        verify(disclosure.activeFocus);
    }
    function test_lost_worker_without_dropdown_returns_field_focus_to_trigger() {
        const menu = makeMenu();
        const disclosure = findChild(menu, "dictationDisclosure");
        mouseClick(disclosure);
        verify(waitForRendering(menu));
        const choice = findChild(menu, "dictationChoice2");
        choice.field.forceActiveFocus(Qt.TabFocusReason);
        verify(choice.field.activeFocus);
        fake.available = false;
        fake.settingsAvailable = false;
        fake.snapshot = Dictation.empty();
        tryVerify(() => disclosure.activeFocus);
        verify(disclosure.visible);
        menu.reset();
        verify(!disclosure.visible);
    }
    function test_queued_behind_write_mark_starts_on_settling_frame() {
        const menu = makeMenu();
        mouseClick(findChild(menu, "dictationDisclosure"));
        let value = snapshot();
        value.pending = {
            "whisper.model": "small",
            "audio.device": "USB"
        };
        value.inFlight = ["whisper.model"];
        fake.snapshot = value;
        const queued = findChild(menu, "dictationChoice2");
        verify(queued.pending && queued.blocked && !queued.inFlight);
        wait(Style.pendingDelay + 40);
        verify(!queued.waitingMark.visible);
        value.inFlight = [];
        value.pending = {
            "audio.device": "USB"
        };
        fake.snapshot = Object.assign({}, value);
        verify(!queued.blocked && queued.inFlight);
        verify(!queued.waitingMark.visible);
        tryCompare(queued.waitingMark, "visible", true, 400);
        value.pending = ({});
        value.configured["audio.device"] = "USB";
        fake.snapshot = Object.assign({}, value);
        verify(!queued.waitingMark.visible);
        compare(queued.displayText, "USB");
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
        for (const entry of [
            {
                waitingFor: "unknown"
            },
            {
                waitingFor: null
            },
            {
                inFlight: {}
            },
            {
                inFlight: ["parakeet.model"]
            },
            {
                inFlight: ["audio.device", "audio.device"]
            },
            {
                settingsError: null
            },
            {
                settingsError: "Bad error"
            }
        ]) {
            verify(!Dictation.valid(Object.assign({}, snapshot(), entry)));
        }
        verify(Dictation.valid(Object.assign({}, snapshot(), {
            inFlight: ["audio.device"],
            settingsError: "config_conflict"
        })));
    }
    function test_select_decisions_retry_cancel_and_restart_lockout() {
        const key = "whisper.language";
        compare(Dictation.selectDecision(fake.snapshot, {}, key, "auto"), {
            send: false,
            hold: false,
            reason: "unchanged"
        });
        compare(Dictation.selectDecision(fake.snapshot, {}, "bad", "auto").reason, "invalid");
        compare(Dictation.selectDecision(fake.snapshot, {}, key, "bad").reason, "invalid");
        verify(fake.select(key, "en"));
        compare(fake.held[key], "auto");
        let value = snapshot();
        value.pending[key] = "en";
        value.phase = "queued";
        fake.snapshot = value;
        verify(fake.pendingFor(key));
        compare(Dictation.selectDecision(value, fake.held, key, "auto"), {
            send: true,
            hold: false,
            reason: ""
        });
        verify(fake.select(key, "auto"));
        compare(fake.requests[1], {
            key: key,
            value: "auto"
        });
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
        compare(fake.requests[2], {
            key: key,
            value: "auto"
        });
        compare(fake.snapshot.pending["audio.device"], "USB");
        compare(fake.held[key], "auto");
    }
    function test_hold_ends_only_when_neither_pending_nor_in_flight() {
        const held = {
            "whisper.language": "auto",
            "audio.device": "default"
        };
        let value = snapshot();
        value.configured["whisper.language"] = "en";
        value.pending["whisper.language"] = "en";
        value.inFlight = ["audio.device"];
        compare(Dictation.pruneHeld(value, held), held);
        compare(Dictation.shownValue(value, held, "whisper.language"), "auto");
        value.pending = ({});
        const remaining = Dictation.pruneHeld(value, held);
        compare(remaining, {
            "audio.device": "default"
        });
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
        const held = {
            [first]: "auto",
            [second]: "default"
        };
        const outstanding = {
            [first]: {
                id: 1,
                value: "en"
            },
            [second]: {
                id: 2,
                value: "USB"
            }
        };
        const value = snapshot();
        value.id = 1;
        value.pending[first] = "en";
        let result = Dictation.reconcileAdmissions(value, outstanding);
        compare(result.outstanding, {
            [second]: outstanding[second]
        });
        compare(result.snapshot.pending, {
            [first]: "en",
            [second]: "USB"
        });
        compare(Dictation.pruneHeld(result.snapshot, held), held);
        // A newer choice of the same key, including cancellation to the held
        // value, must not be retired by the first choice's acknowledgement.
        for (const desired of ["en", "auto"]) {
            result = Dictation.reconcileAdmissions(value, {
                [first]: {
                    id: 3,
                    value: desired
                }
            });
            compare(result.snapshot.pending[first], desired);
            compare(result.outstanding[first].id, 3);
        }
        // A refusal for id 2 clears its admission and hold, not a later id 3.
        value.id = 2;
        value.pending = ({});
        value.inFlight = [first];
        result = Dictation.reconcileAdmissions(value, {
            [first]: {
                id: 3,
                value: "auto"
            },
            [second]: outstanding[second]
        });
        compare(result.snapshot.pending, {
            [first]: "auto"
        });
        compare(Dictation.pruneHeld(result.snapshot, held), {
            [first]: "auto"
        });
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
            compare(Dictation.languageLabel(Object.assign({}, value, {
                configured: {
                    "parakeet.model": model
                }
            })), "English");
        for (const model of ["parakeet-tdt-0.6b-v3", "parakeet-tdt-0.6b-v3-int8"])
            compare(Dictation.languageLabel(Object.assign({}, value, {
                configured: {
                    "parakeet.model": model
                }
            })), "Automatic");
        value.configured = {
            "parakeet.model": "custom"
        };
        value.pending = {
            "parakeet.model": "parakeet-tdt-0.6b-v3"
        };
        compare(Dictation.languageLabel(value), "Unknown");
        compare(Dictation.languageLabel(value, {
            "parakeet.model": "parakeet-unified-en-0.6b"
        }), "English");
    }
}
