import ".."
import QtQuick
import QtTest
import "../components/PanelStyle.js" as Style
import "../components" as Shared
import "../OsdPlacement.js" as Placement

TestCase {
    id: test
    name: "CaptureView"
    visible: true
    when: windowShown
    width: 1000
    height: 960
    QtObject {
        id: recorderState
        property var active: false
        property bool stopBusy: false
    }
    CaptureView {
        id: view
        recording: recorderState
        anchors.horizontalCenter: parent.horizontalCenter
        y: Placement.slot(test.height, height, sizeScale, stripHeight)
        width: implicitWidth
        height: implicitHeight
        animationsEnabled: false
    }
    SignalSpy {
        id: committed
        target: view
        signalName: "committed"
    }
    SignalSpy {
        id: stopped
        target: view
        signalName: "stopRequested"
    }
    SignalSpy {
        id: dismissed
        target: view
        signalName: "dismissed"
    }

    function command(mode) {
        return findChild(view, "capture.command." + mode);
    }
    function row(name) {
        return findChild(view, "capture." + name);
    }
    function choose(index) {
        view.focusCurrent();
        keyClick(Qt.Key_Home);
        for (let i = 0; i < index; ++i)
            keyClick(Qt.Key_Right);
        compare(view.selectedIndex, index);
    }
    function init() {
        view.focusFollowsPointer = false;
        view.popupHost = view;
        recorderState.active = false;
        recorderState.stopBusy = false;
        view.sizeScale = 1;
        view.busy = false;
        view.errorText = "";
        view.failure = "";
        view.cachedMode = "screenshot";
        view.reset();
        committed.clear();
        stopped.clear();
        dismissed.clear();
    }
    function test_pointer_focus_reaches_audio_switches_without_activation_or_drag_takeover() {
        view.Window.window.requestActivate();
        tryCompare(view.Window.window, "active", true);
        view.popupHost = test;
        view.focusFollowsPointer = true;
        mouseMove(test, 5, 5);
        mouseMove(test, 6, 6);
        const record = command("record");
        mouseMove(record, record.width / 2, record.height / 2);
        mouseMove(record, record.width / 2 + 1, record.height / 2);
        tryCompare(view, "mode", "record");
        const audio = row("desktop");
        mouseMove(audio, audio.width / 2, audio.height / 2);
        tryCompare(audio, "activeFocus", true);
        verify(!view.desktopAudio);
        compare(committed.count, 0);
        mouseMove(record, record.width / 2, record.height / 2);
        tryCompare(record, "activeFocus", true);
        mousePress(record, record.width / 2, record.height / 2, Qt.LeftButton);
        const color = command("color");
        mouseMove(color, color.width / 2, color.height / 2);
        compare(view.mode, "record");
        mouseRelease(color, color.width / 2, color.height / 2, Qt.LeftButton);
        compare(committed.count, 0);
    }
    function test_defaults_and_peer_commit() {
        compare(view.mode, "screenshot");
        verify(!view.desktopAudio && !view.microphoneAudio);
        verify(command("screenshot").activeFocus);
        compare(row("commands").Accessible.name, "Capture");
        compare(row("commands").Accessible.role, Accessible.Grouping);
        verify(row("reading").Accessible.ignored);
        verify(!row("options").visible);
        for (const mode of ["record", "text", "color", "screenshot"]) {
            mouseClick(command(mode));
            compare(committed.signalArguments[committed.count - 1][0], mode);
        }
        compare(committed.count, 4);
    }
    function test_keyboard_roving_wrap_home_end_and_one_tab_stop() {
        keyClick(Qt.Key_Left);
        compare(view.mode, "color");
        keyClick(Qt.Key_Right);
        compare(view.mode, "screenshot");
        keyClick(Qt.Key_End);
        compare(view.mode, "color");
        keyClick(Qt.Key_Home);
        compare(view.mode, "screenshot");
        for (let i = 0; i < 4; ++i)
            compare(command(view.candidates[i].mode).activeFocusOnTab, i === 0);
        compare(committed.count, 0);
    }
    function test_fresh_activation_data() {
        return [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].map(key => ({
                    tag: String(key),
                    key: key
                }));
    }
    function test_fresh_activation(data) {
        keyClick(data.key);
        compare(committed.count, 1);
        compare(Array.from(committed.signalArguments[0]), ["screenshot", false, false]);
    }
    function test_draft_switch_keys_toggle_only_and_failure_keeps_draft() {
        choose(1);
        keyClick(Qt.Key_Tab);
        verify(row("desktop").activeFocus);
        keyClick(Qt.Key_Return);
        verify(view.desktopAudio);
        keyClick(Qt.Key_Space);
        verify(!view.desktopAudio);
        keyClick(Qt.Key_Return);
        verify(view.desktopAudio);
        keyClick(Qt.Key_Tab);
        verify(row("microphone").activeFocus);
        keyClick(Qt.Key_Enter);
        verify(view.microphoneAudio);
        compare(committed.count, 0);
        view.reset("record", true);
        verify(view.desktopAudio && view.microphoneAudio);
        view.commit();
        compare(Array.from(committed.signalArguments[0]), ["record", true, true]);
        view.reset("record");
        verify(!view.desktopAudio && !view.microphoneAudio);
    }
    function test_explicit_and_cached_modes_never_default_to_stop_data() {
        const rows = [];
        for (const active of [false, true, null])
            for (const requested of ["", "record"])
                rows.push({
                    tag: String(active) + requested,
                    active: active,
                    requested: requested
                });
        return rows;
    }
    function test_explicit_and_cached_modes_never_default_to_stop(data) {
        recorderState.active = data.active;
        view.cachedMode = "record";
        view.reset(data.requested);
        compare(view.mode, data.active === false ? "record" : "screenshot");
        compare(view.cachedMode, "record");
        compare(stopped.count, 0);
        compare(committed.count, 0);
    }
    function test_cue_is_reading_not_cache_write() {
        view.cachedMode = "text";
        view.reset("record");
        compare(view.cachedMode, "text");
        choose(3);
        compare(view.reading, "Pick color");
        compare(view.cachedMode, "text");
        view.reset();
        compare(view.mode, "text");
        view.cachedMode = "invalid";
        view.reset();
        compare(view.mode, "screenshot");
    }
    function test_live_unknown_busy_and_stop() {
        recorderState.active = true;
        view.reset("record");
        compare(view.mode, "screenshot");
        choose(1);
        compare(view.reading, "Stop recording");
        compare(command("record").glyph, "disc");
        compare(findChild(command("record"), "capture.glyphPath").fillColor, Shared.PopupStyle.attention);
        verify(!row("options").visible);
        keyClick(Qt.Key_Return);
        compare(stopped.count, 1);
        compare(committed.count, 0);
        recorderState.stopBusy = true;
        compare(view.reading, "Saving recording");
        keyClick(Qt.Key_Return);
        compare(stopped.count, 1);
        recorderState.active = null;
        compare(command("record").glyph, "ring");
        compare(findChild(command("record"), "capture.glyphPath").strokeColor, Shared.PopupStyle.disabledText);
        compare(view.fragment, "Recording status unknown");
        compare(command("record").Accessible.name, "Record, unavailable: recording status unknown");
        keyClick(Qt.Key_Return);
        compare(committed.count, 0);
        choose(2);
        keyClick(Qt.Key_Return);
        compare(committed.count, 1);
        view.busy = true;
        keyClick(Qt.Key_Return);
        mouseClick(command("screenshot"));
        compare(committed.count, 1);
    }
    function test_waiting_mark_delayed_static_foreground() {
        recorderState.active = true;
        recorderState.stopBusy = true;
        const mark = findChild(command("record"), "capture.waiting");
        verify(!mark.visible);
        wait(Style.pendingDelay + 30);
        verify(mark.visible);
        compare(mark.dotSize, 3.3 * view.sizeScale);
        compare(mark.gap, mark.dotSize);
        compare(mark.color, Qt.color(Style.foreground));
        recorderState.stopBusy = false;
        verify(!mark.visible);
    }
    function test_fragments_data() {
        const phrases = {
            screenshot: "Screenshot failed",
            record: "Recording didn't start",
            text: "Text extraction failed",
            color: "Color pick failed"
        };
        const rows = [];
        for (const mode of Object.keys(phrases))
            for (const failure of ["failed", "noText"])
                rows.push({
                    tag: mode + failure,
                    mode: mode,
                    failure: failure,
                    phrase: mode === "text" && failure === "noText" ? "No text found" : phrases[mode]
                });
        return rows;
    }
    function test_fragments(data) {
        view.reset(data.mode);
        view.failure = data.failure;
        compare(view.fragment, data.phrase);
        compare(row("error").text, data.phrase);
        view.errorText = "Capture didn't start";
        compare(view.fragment, "Capture didn't start");
        verify(!view.fragment.includes("raw stderr"));
    }
    function test_geometry_data() {
        return [
            {
                tag: "1",
                scale: 1
            },
            {
                tag: "1.2247",
                scale: 1.2247
            }
        ];
    }
    function test_geometry(data) {
        view.sizeScale = data.scale;
        const frame = findChild(view, "captureFrame");
        const top = frame.mapToItem(test, 0, 0).y;
        const width = frame.width;
        fuzzyCompare(frame.height, Style.osdHeight * data.scale, 0.001);
        fuzzyCompare(frame.radius, frame.height / 2, 0.001);
        fuzzyCompare(view.readingX, 171.6 * data.scale, 0.001);
        const measure = createTemporaryObject(textMeasure, test, {
            text: "Saving recording",
            pixelSize: Math.max(1, Math.round(Style.contentSize * Style.osdScale * data.scale))
        });
        fuzzyCompare(view.widestPhrase, measure.advanceWidth, 0.001);
        fuzzyCompare(frame.width, view.readingX + measure.advanceWidth + view.readingInset, 0.001);
        for (let i = 0; i < 4; ++i) {
            choose(i);
            fuzzyCompare(frame.width, width, 0.001);
            fuzzyCompare(frame.mapToItem(test, 0, 0).y, top, 0.001);
            fuzzyCompare(command(view.mode).width, Style.osdCommandSize * data.scale, 0.001);
        }
        choose(1);
        verify(row("options").x >= 0);
        verify(row("options").x + row("options").width <= view.width);
        view.failure = "failed";
        verify(row("options").y + row("options").height < row("status").y);
        verify(row("status").y + row("status").height < frame.y);
        const optionsY = row("options").mapToItem(test, 0, 0).y;
        view.failure = "";
        fuzzyCompare(row("options").mapToItem(test, 0, 0).y, optionsY, 0.001);
        fuzzyCompare(frame.mapToItem(test, 0, 0).y, top, 0.001);
        verify(Placement.slot(50, 200, data.scale, 44 * data.scale) >= 0);
    }
    function test_pointer_real_motion_holds_options_keyboard_reclaims() {
        const record = command("record");
        mouseMove(record, 10, 10);
        mouseMove(record, 11, 10);
        compare(view.mode, "record");
        mouseMove(command("color"), 10, 10);
        compare(view.mode, "color");
        verify(row("options").visible);
        view.focusCurrent();
        keyClick(Qt.Key_Left);
        verify(!view.pointerActive);
        verify(!row("options").visible);
        view.reset("text");
        wait(30);
        compare(view.mode, "text");
        keyClick(Qt.Key_Escape);
        compare(dismissed.count, 1);
        compare(committed.count, 0);
    }
    Component {
        id: textMeasure
        TextMetrics {
            property real pixelSize: 16.5
            font.pixelSize: pixelSize
        }
    }
}
