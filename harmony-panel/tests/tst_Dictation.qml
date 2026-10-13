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
        property string feedback: Dictation.feedback(snapshot, true)
        function select(key, value) {
            requests = requests.concat([
                {
                    key: key,
                    value: value
                }
            ]);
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
        compare(fake.requests[0].key, "parakeet.model");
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
        compare(fake.requests[0].key, "whisper.language");
        compare(fake.requests[0].value, "en");
        let value = snapshot();
        value.pending = {
            "whisper.language": "en"
        };
        value.phase = "queued";
        fake.snapshot = value;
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
        compare(feedback.text, "Configuration changed elsewhere. Select again to retry.");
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
}
