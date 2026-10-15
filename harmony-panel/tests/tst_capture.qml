import ".."
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import "../components/PanelStyle.js" as Style

TestCase {
    id: test

    function init() {
        test.width = 800;
        test.height = 600;
        view.busy = false;
        view.cachedMode = "screenshot";
        view.reset();
        committed.clear();
        dismissed.clear();
        wait(20);
    }

    function cleanup() {
        view.closeDropdown();
        view.popupHost = test;
        (view.actionDropdown.contentItem as ListView).model = view.candidates;
    }

    function test_candidates_content_sized_and_host_clamped_without_layer() {
        openDropdown();
        const choices = view.actionDropdown.contentItem as ListView;
        const rowHeight = Style.popupChoiceRowHeight;
        tryCompare(choices, "height", view.candidates.length * rowHeight);
        verify(choices.clip);
        verify(!choices.layer.enabled);
        choices.forceActiveFocus();
        for (let index = 0; index < choices.count; ++index) {
            compare(choices.currentIndex, index);
            const row = choices.itemAtIndex(index);
            verify(row !== null);
            verify(row.mapToItem(choices, 0, 0).y >= 0);
            verify(row.mapToItem(choices, 0, row.height).y <= choices.height);
            if (index + 1 < choices.count)
                keyClick(Qt.Key_Down);
        }
        view.closeDropdown();
        view.reset();
        const trigger = findChild(view, "capture.actions");
        const available = 2 * rowHeight + 2 * Style.compactSpacing;
        const clearance = Style.smallSpacing + Style.popupShadowPadding;
        const point = trigger.mapToItem(test, 0, 0);
        const host = createTemporaryObject(shortHost, test, {
            y: point.y - available - clearance,
            height: trigger.height + 2 * (available + clearance)
        });
        view.popupHost = host;
        openDropdown();
        tryCompare(choices, "height", 2 * rowHeight);
        verify(choices.contentHeight > choices.height);
        choices.positionViewAtBeginning();
        tryCompare(choices, "contentY", choices.originY);
        waitForRendering(choices);
        verify(!choices.layer.enabled);
        const indicator = choices.Controls.ScrollBar.vertical;
        verify(indicator !== null);
        choices.contentY = (choices.contentHeight - choices.height) / 2;
        waitForRendering(choices);
        verify(!choices.layer.enabled);
        verify(indicator.shown);
        choices.positionViewAtEnd();
        waitForRendering(choices);
        verify(!choices.layer.enabled);
        const last = choices.itemAtIndex(choices.count - 1);
        verify(last !== null);
        compare(last.mapToItem(choices, 0, last.height).y, choices.height);
        choices.currentIndex = 0;
        choices.positionViewAtBeginning();
        choices.forceActiveFocus();
        for (let index = 1; index < choices.count; ++index) {
            keyClick(Qt.Key_Down);
            const row = choices.itemAtIndex(index);
            verify(row !== null);
            tryVerify(() => row.mapToItem(choices, 0, 0).y >= 0 && row.mapToItem(choices, 0, row.height).y <= choices.height);
            verify(!choices.layer.enabled);
        }
        compare(choices.currentIndex, choices.count - 1);
        tryVerify(() => last.mapToItem(choices, 0, 0).y >= 0 && last.mapToItem(choices, 0, last.height).y <= choices.height);
        compare(last.mapToItem(choices, 0, last.height).y, choices.height);
    }

    function test_few_candidates_fit_exactly_data() {
        return [1, view.candidates.length - 1].map(count => ({
                    tag: String(count),
                    count: count
                }));
    }

    function test_few_candidates_fit_exactly(data) {
        const choices = view.actionDropdown.contentItem as ListView;
        choices.model = view.candidates.slice(0, data.count);
        openDropdown();
        tryCompare(choices, "count", data.count);
        tryCompare(choices, "height", data.count * Style.popupChoiceRowHeight);
        verify(!choices.layer.enabled);
    }

    function openDropdown() {
        mouseClick(findChild(view, "capture.actions"));
        tryCompare(view.actionDropdown, "opened", true);
    }

    function choose(mode) {
        openDropdown();
        const choices = view.actionDropdown.contentItem as ListView;
        choices.positionViewAtIndex(view.candidates.findIndex(candidate => candidate.mode === mode), ListView.Contain);
        waitForRendering(choices);
        mouseClick(findChild(choices, "capture.candidate." + mode));
        tryCompare(view.actionDropdown, "visible", false);
        compare(view.mode, mode);
        waitForRendering(view);
    }

    function test_defaults_and_submit() {
        compare(view.mode, "screenshot");
        verify(!view.desktopAudio && !view.microphoneAudio);
        verify(!findChild(view, "capture.desktop").visible);
        verify(!findChild(view, "capture.microphone").visible);
        compare(committed.count, 0);
        mouseClick(findChild(view, "capture.commit"));
        compare(committed.count, 1);
        compare(Array.from(committed.signalArguments[0]), ["screenshot", false, false]);
    }

    function test_all_candidates_pointer_only_choose() {
        for (const mode of ["record", "text", "color", "screenshot"]) {
            choose(mode);
            compare(committed.count, 0);
            compare(findChild(view, "capture.desktop").visible, mode === "record");
            compare(findChild(view, "capture.microphone").visible, mode === "record");
        }
    }

    function test_return_enter_guard_data() {
        return [
            {
                "tag": "Return",
                "key": Qt.Key_Return
            },
            {
                "tag": "Enter",
                "key": Qt.Key_Enter
            }
        ];
    }

    function test_return_enter_guard(data) {
        // Down opens the candidate list without submitting the default.
        findChild(view, "capture.actions").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Down);
        tryCompare(view.actionDropdown, "opened", true);
        keyClick(Qt.Key_Down);
        keyClick(data.key);
        compare(view.mode, "record");
        verify(!view.actionDropdown.visible);
        compare(committed.count, 0);
        keyClick(data.key);
        compare(committed.count, 1);
        compare(Array.from(committed.signalArguments[0]), ["record", false, false]);
    }

    function test_inline_audio_pointer_keyboard_and_reset() {
        choose("record");
        mouseClick(findChild(view, "capture.desktop"));
        const mic = findChild(view, "capture.microphone");
        mic.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        verify(view.desktopAudio, "Pointer enables desktop audio");
        verify(view.microphoneAudio, "Space enables microphone audio");
        compare(committed.count, 0);
        keyClick(Qt.Key_Return);
        compare(Array.from(committed.signalArguments[0]), ["record", true, true]);
        choose("text");
        mouseClick(findChild(view, "capture.commit"));
        compare(Array.from(committed.signalArguments[1]), ["text", false, false]);
        view.reset();
        compare(view.mode, "text");
        verify(!view.desktopAudio && !view.microphoneAudio);
    }

    function test_initial_ok_one_enter_data() {
        return test_return_enter_guard_data();
    }

    function test_initial_ok_one_enter(data) {
        const ok = findChild(view, "capture.commit");
        verify(ok.activeFocus);
        verify(ok.activeCue);
        compare(ok.background.border.width, 1);
        verify(ok.background.border.color !== Qt.color("#b4bdc3"));
        keyClick(data.key);
        compare(committed.count, 1);
    }

    function test_restore_action_and_invalid_cache() {
        for (const mode of ["record", "text", "color", "screenshot"]) {
            choose(mode);
            view.reset();
            compare(view.mode, mode);
            verify(!view.desktopAudio && !view.microphoneAudio);
        }
        view.cachedMode = "invalid";
        view.reset();
        compare(view.mode, "screenshot");
    }

    function test_explicit_controls_mode_selects_without_committing() {
        view.cachedMode = "text";
        for (const mode of ["screenshot", "record"]) {
            view.reset(mode);
            compare(view.mode, mode);
            compare(committed.count, 0);
            verify(!view.desktopAudio && !view.microphoneAudio);
        }
        // Opening Controls must not overwrite the independent capture cache.
        compare(view.cachedMode, "text");
        view.reset();
        compare(view.mode, "text");
    }

    function test_keyboard_wins_over_stationary_pointer() {
        const action = findChild(view, "capture.actions");
        const ok = findChild(view, "capture.commit");
        mouseMove(action, 10, 10);
        mouseMove(action, 20, 10);
        verify(action.activeCue);
        keyClick(Qt.Key_Backtab);
        verify(!view.pointerActive);
        view.reset();
        wait(30);
        verify(ok.activeCue);
        verify(!action.activeCue);
        mouseMove(action, 21, 10);
        verify(action.activeCue);
        verify(!ok.activeCue);
        openDropdown();
        const choices = view.actionDropdown.contentItem as ListView;
        const shot = findChild(choices, "capture.candidate.screenshot");
        const record = findChild(choices, "capture.candidate.record");
        mouseMove(shot, 10, 10);
        mouseMove(shot, 20, 10);
        keyClick(Qt.Key_Down);
        verify(record.activeCue);
        verify(!shot.activeCue);
        wait(30);
        verify(record.activeCue);
        mouseMove(shot, 21, 10);
        verify(shot.activeCue);
        verify(!record.activeCue);
        compare(shot.background.border.width, 0);
        // Re-map beneath the parked pointer. Mapping must not pick that row.
        view.closeDropdown();
        view.selectedIndex = 2;
        findChild(view, "capture.actions").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Down);
        tryCompare(view.actionDropdown, "opened", true);
        wait(30);
        compare(choices.currentIndex, 2);
        verify(!view.pointerActive);
        verify(!shot.activeCue);
        mouseMove(shot, 22, 10);
        verify(shot.activeCue);
        keyClick(Qt.Key_Down);
        verify(record.activeCue);
        mousePress(shot, 22, 10);
        verify(shot.activeCue);
        verify(!record.activeCue);
        mouseRelease(shot, 22, 10);
        compare(committed.count, 0);
    }

    function test_escape_cancel_data() {
        return [
            {
                "tag": "closed",
                "popup": false
            },
            {
                "tag": "open",
                "popup": true
            }
        ];
    }

    function test_escape_cancel(data) {
        if (data.popup)
            openDropdown();

        keyClick(Qt.Key_Escape);
        compare(dismissed.count, 1);
        compare(committed.count, 0);
    }

    function test_busy_no_submit() {
        view.busy = true;
        keyClick(Qt.Key_Return);
        mouseClick(findChild(view, "capture.commit"));
        compare(committed.count, 0);
    }

    function test_bottom_square_translucent_and_popup_bounds() {
        compare(view.y + view.height, test.height);
        const background = findChild(view, "captureFrame") as Rectangle;
        verify(view.background.clip);
        compare(background.radius, 8);
        compare(background.border.width, 1);
        verify(background.height - background.radius >= view.background.height, "lower rounded corners remain below square screen seam");
        verify(background.height - background.border.width >= view.background.height, "bottom outline remains below clipped screen edge");
        verify(background.color.a > 0 && background.color.a < 1);
        openDropdown();
        compare(view.actionDropdown.popupType, Controls.Popup.Item);
        verify(view.actionDropdown.flipped);
        const surface = view.dropdownSurface;
        verify(surface !== null);
        const top = surface.mapToItem(test, 0, 0);
        verify(top.x >= 0 && top.y >= 0);
        verify(top.x + surface.width <= test.width);
        verify(top.y + surface.height <= test.height);
    }

    function test_candidates_short_host_clips_without_fade() {
        const trigger = findChild(view, "capture.actions");
        const available = 2 * Style.popupChoiceRowHeight + 2 * Style.compactSpacing;
        const clearance = Style.smallSpacing + Style.popupShadowPadding;
        const point = trigger.mapToItem(test, 0, 0);
        const host = createTemporaryObject(shortHost, test, {
            y: point.y - available - clearance,
            height: trigger.height + 2 * (available + clearance)
        });
        view.popupHost = host;
        openDropdown();
        const choices = view.actionDropdown.contentItem as ListView;
        verify(choices.contentHeight > choices.height);
        tryCompare(choices, "height", 2 * Style.popupChoiceRowHeight);
        verify(!choices.layer.enabled);
        verify(findChild(choices.parent, "popupEdgeFadeEffect") === null);
        view.closeDropdown();
        view.popupHost = test;
    }

    Component {
        id: shortHost
        Item {
            width: parent.width
        }
    }

    name: "CaptureView"
    visible: true
    when: windowShown
    width: 800
    height: 600

    CaptureView {
        id: view

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: implicitWidth
        height: implicitHeight
        popupHost: test
    }

    SignalSpy {
        id: committed

        target: view
        signalName: "committed"
    }

    SignalSpy {
        id: dismissed

        target: view
        signalName: "dismissed"
    }
}
