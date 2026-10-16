import ".."
import "../components"
import "../components/PopupPalette.js" as PopupColors
import "../CaptureRules.js" as CaptureRules
import "../CaptureGlyphs.js" as CaptureGlyphs
import QtQuick
import QtTest
import "../components/PanelStyle.js" as Style
import "../components/ActionCatalogue.js" as Actions

TestCase {
    id: testCase

    function cleanup() {
        PopupStyle.palette = PopupColors.defaults();
    }

    function test_bell_readiness_count_geometry_tab_and_handoff_data() {
        return [{tag: "absent", ready: false}, {tag: "present", ready: true}];
    }

    function test_bell_readiness_count_geometry_tab_and_handoff(data) {
        const controller = createTemporaryObject(notificationsFactory, testCase, {ready: data.ready, unseen: 3});
        const button = createTemporaryObject(buttonFactory, testCase, {
            desktopStudyEnabled: true, notificationController: controller,
            dndEnabled: false, inhibited: false,
            recordingController: createTemporaryObject(recordingFactory, testCase),
            captureController: createTemporaryObject(captureFactory, testCase)
        });
        const menu = button.menuComponent.createObject(testCase);
        verify(menu);
        verify(waitForPolish(menu));
        const bell = findChild(menu, "notificationsEntry");
        const session = findChild(menu, "sessionEntry");
        const row = findChild(menu, "controlsEntryRow");
        const geometry = [menu.implicitHeight, row.y, session.x, session.y];
        compare(bell.visible, data.ready);
        compare(bell.Accessible.name, "Notifications");
        compare(bell.tooltip.text, "Notifications");
        compare(bell.Accessible.description, (data.ready ? 3 : 0) + " missed");
        compare(findChild(menu, "attentionDot").visible, data.ready);
        if (data.ready) {
            compare(bell.width, Style.popupTrailingActionWidth);
            compare(bell.x + bell.width + Style.spaceRelated, session.x);
            verify(findChild(menu, "reminderEntry").x + findChild(menu, "reminderEntry").width < bell.x);
            const badge = findChild(menu, "bellAttention");
            const dot = findChild(badge, "attentionDot");
            const halo = findChild(badge, "attentionHalo").children[0];
            const glyph = findChild(menu, "notificationsEntryGlyph");
            for (const scale of [1, 1.33, 2]) {
                badge.scale = scale;
                const center = dot.mapToItem(menu, 2.5, 2.5);
                compare(center, halo.mapToItem(menu, 3.1, 3.1));
                compare(center, glyph.mapToItem(menu, 21 * 16 / 24 + 0.75, 2 * 16 / 24 - 0.75));
                compare(dot.width, 5);
                fuzzyCompare((halo.width - dot.width) / 2, 0.6, 0.000001);
            }
            badge.scale = 1;
        }
        const path = ["dndToggle", "idleToggle", "captureCommand", "recordCommand", "reminderEntry"];
        if (data.ready)
            path.push("notificationsEntry");
        path.push("sessionEntry", "dndToggle");
        findChild(menu, path[0]).forceActiveFocus(Qt.TabFocusReason);
        for (const name of path.slice(1)) {
            keyClick(Qt.Key_Tab);
            tryCompare(findChild(menu, name), "activeFocus", true, 1000, name);
        }
        if (data.ready) {
            notificationsSpy.target = button;
            notificationsSpy.clear();
            bell.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Return);
            compare(notificationsSpy.count, 1);
            compare(notificationsSpy.signalArguments[0][0], true);
            mouseClick(bell);
            compare(notificationsSpy.count, 2);
            compare(notificationsSpy.signalArguments[1][0], false);
            controller.unseen = 0;
            compare(bell.Accessible.description, "0 missed");
            verify(!findChild(menu, "attentionDot").visible);
        }
        controller.ready = !data.ready;
        verify(waitForPolish(menu));
        compare([menu.implicitHeight, row.y, session.x, session.y], geometry);
        menu.destroy();
    }

    function test_mode_copy_and_degraded_conditions() {
        const menu = createTemporaryObject(menuFactory, testCase, {dndEnabled: true, inhibited: true});
        const dnd = findChild(menu, "dndToggle");
        const idle = findChild(menu, "idleToggle");
        compare(dnd.Accessible.description, "Hides notifications except notify-send's, and mutes notification sounds.");
        compare(idle.Accessible.description, "Pauses automatic lock and sleep for apps that honor idle inhibitors. Manual sleep still works.");
        for (const entry of [{name: "dndModeTooltip", tile: dnd}, {name: "idleModeTooltip", tile: idle}]) {
            const tooltip = findChild(menu, entry.name);
            compare(tooltip.text, entry.tile.Accessible.description);
            verify(tooltip.eligible, "Explanatory copy is available even with an unelided tile label");
        }
        const degraded = findChild(menu, "modeDegraded");
        verify(!degraded.visible, "Keep awake alone does not mean the daemon is stopped");
        menu.daemonStopped = true;
        compare(degraded.text, "Keep awake: hypridle is stopped; lock and sleep won't run");
        verify(degraded.visible);
        menu.inhibited = false;
        compare(degraded.text, "Keep awake: hypridle is stopped; lock and sleep won't run");
        menu.soundSyncFailed = true;
        compare(degraded.text, "Keep awake: hypridle is stopped; lock and sleep won't run\nDo not disturb: Notification sounds not muted");
        compare(degraded.width, menu.width);
        compare(degraded.color, PopupStyle.error);
        verify(waitForPolish(menu));
        tryVerify(() => degraded.mapToItem(menu, 0, 0).y >= dnd.mapToItem(menu, 0, dnd.height).y);
        verify(degraded.mapToItem(menu, 0, degraded.height).y <= findChild(menu, "captureCommands").mapToItem(menu, 0, 0).y);
        menu.daemonStopped = false;
        compare(degraded.text, "Do not disturb: Notification sounds not muted");
        menu.soundSyncFailed = false;
        verify(!degraded.visible);
    }

    function test_mode_degradation_is_defaulted_and_forwarded() {
        const button = createTemporaryObject(buttonFactory, testCase, {desktopStudyEnabled: true});
        const menu = button.menuComponent.createObject(testCase);
        compare(menu.soundSyncFailed, false);
        compare(menu.daemonStopped, false);
        button.soundSyncFailed = true;
        button.daemonStopped = true;
        compare(menu.soundSyncFailed, true);
        compare(menu.daemonStopped, true);
        menu.destroy();
    }

    function test_mode_degradation_survives_layout_rollback_data() {
        return [{tag: "legacy", study: false}, {tag: "study", study: true}];
    }

    function test_mode_degradation_survives_layout_rollback(data) {
        const button = createTemporaryObject(buttonFactory, testCase, {
            desktopStudyEnabled: data.study, soundSyncFailed: true, daemonStopped: true,
            dndEnabled: true, inhibited: false
        });
        const menu = button.menuComponent.createObject(testCase);
        verify(menu);
        const degraded = data.study ? findChild(menu, "modeDegraded") : null;
        const dndError = findChild(menu, data.study ? "controlsError" : "dndError");
        const idleError = data.study ? dndError : findChild(menu, "idleError");
        const warnings = "Keep awake: hypridle is stopped; lock and sleep won't run\nDo not disturb: Notification sounds not muted";
        if (data.study) {
            compare(degraded.text, warnings);
            verify(degraded.visible);
            verify(!dndError.visible);
        } else {
            compare(dndError.text, "Do not disturb: Notification sounds not muted");
            compare(idleError.text, "Keep awake: hypridle is stopped; lock and sleep won't run");
            verify(dndError.visible && idleError.visible);
        }
        button.soundSyncFailed = false;
        if (data.study)
            compare(degraded.text, "Keep awake: hypridle is stopped; lock and sleep won't run");
        else
            verify(!dndError.visible && idleError.visible);
        button.soundSyncFailed = true;
        button.daemonStopped = false;
        if (data.study)
            compare(degraded.text, "Do not disturb: Notification sounds not muted");
        else
            verify(dndError.visible && !idleError.visible);
        button.daemonStopped = true;
        button.dndError = "DND change not confirmed.";
        button.idleError = "Keep awake intent could not be loaded.";
        if (data.study) {
            compare(degraded.text, warnings, "Physical conditions survive unrelated errors");
            compare(dndError.text, "Do not disturb: DND change not confirmed.\nKeep awake: Keep awake intent could not be loaded.");
        } else {
            compare(dndError.text, "Do not disturb: DND change not confirmed.");
            compare(idleError.text, "Keep awake: Keep awake intent could not be loaded.");
        }
        button.soundSyncFailed = false;
        button.daemonStopped = false;
        if (data.study)
            verify(!degraded.visible);
        verify(dndError.visible && idleError.visible, "Existing errors retain precedence and visibility");
        button.dndError = "";
        button.idleError = "";
        verify(!dndError.visible && !idleError.visible);
        button.soundSyncFailed = true;
        button.daemonStopped = true;
        if (data.study)
            compare(degraded.text, warnings);
        else
            verify(dndError.visible && idleError.visible);
        button.soundSyncFailed = false;
        button.daemonStopped = false;
        if (data.study)
            verify(!degraded.visible);
        else
            verify(!dndError.visible && !idleError.visible);
        menu.destroy();
    }

    function test_session_entry_geometry_name_tooltip_and_tab_path() {
        const recorder = createTemporaryObject(recordingFactory, testCase);
        const capture = createTemporaryObject(captureFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, {
            recordingController: recorder, captureController: capture,
            dndEnabled: false, inhibited: false
        });
        verify(waitForPolish(menu));
        const row = findChild(menu, "controlsEntryRow");
        const divider = findChild(menu, "controlsEntrySeparator");
        const entry = findChild(menu, "sessionEntry");
        const glyph = findChild(menu, "sessionEntryGlyph");
        compare(findChild(menu, "controlsTraySeparator"), null);
        compare(menu.contentItem.children.filter(child => child.visible && child.height === 1).length, 1);
        compare(row.width, menu.width);
        compare(divider.width, menu.width);
        compare(divider.height, 1);
        verify(divider.y > findChild(menu, "captureCommands").y);
        compare(row.y, divider.y + divider.height + Style.spacing);
        compare(row.height, 32);
        compare(entry.width, 32);
        compare(entry.height, 32);
        fuzzyCompare(entry.x + entry.width - entry.inkInsetEnd, row.width, 0.00001);
        fuzzyCompare(glyph.mapToItem(row, 14.75, 8).x, row.width, 0.00001);
        compare(glyph.kind, "power");
        compare(glyph.strokeWidth, 1.5);
        compare(entry.Accessible.name, "Session");
        compare(entry.Accessible.description, "Opens a dialog");
        compare(entry.tooltip.text, "Session");
        verify(entry.activeFocusOnTab);
        findChild(menu, "dndToggle").forceActiveFocus(Qt.TabFocusReason);
        for (const name of ["idleToggle", "captureCommand", "recordCommand", "reminderEntry", "sessionEntry"]) {
            keyClick(Qt.Key_Tab);
            tryCompare(findChild(menu, name), "activeFocus", true);
        }
        keyClick(Qt.Key_Backtab);
        tryCompare(findChild(menu, "reminderEntry"), "activeFocus", true);
        compare(findChild(menu, "controlsTrayGrid"), null);
        compare(divider.y, findChild(menu, "captureCommands").y + findChild(menu, "captureCommands").height + Style.spacing);
        compare(row.y + row.height, menu.implicitHeight);
        compare(menu.contentItem.children.filter(child => child.visible && child.height === 1).length, 1);
    }

    function test_session_tab_path_is_independent_of_tray_inventory_data() {
        const rows = [];
        for (const active of [false, true, null]) {
            for (const populated of [false, true])
                rows.push({tag: String(active) + "/" + (populated ? "tray" : "empty"), active: active, populated: populated});
        }
        return rows;
    }

    function test_session_tab_path_is_independent_of_tray_inventory(data) {
        const recorder = createTemporaryObject(recordingFactory, testCase, {active: data.active});
        const capture = createTemporaryObject(captureFactory, testCase);
        const app = createTemporaryObject(trayAppFactory, testCase);
        const button = createTemporaryObject(buttonFactory, testCase, {
            desktopStudyEnabled: true, trayItems: data.populated ? [app] : [],
            recordingController: recorder, captureController: capture,
            dndEnabled: false, inhibited: false
        });
        const menu = button.menuComponent.createObject(testCase);
        verify(menu);
        verify(waitForPolish(menu));
        sessionSpy.target = menu;
        sessionSpy.clear();
        captureSpy.target = menu;
        captureSpy.clear();
        const path = ["dndToggle", "idleToggle"];
        if (data.active === true) {
            path.push("stopRecordingCommand");
        } else {
            path.push("captureCommand");
            if (data.active === false)
                path.push("recordCommand");
            else
                verify(!findChild(menu, "recordCommand").enabled);
        }
        compare(findChild(menu, "controlsTrayGrid"), null);
        compare(findChild(menu, "controlsTraySeparator"), null);
        compare(menu.trayItems, undefined);
        compare(menu.trayMenuSourceComponent, undefined);
        compare(menu.trayMenuRequested, undefined);
        compare(menu.dropdownSurface, undefined);
        compare(menu.closeDropdown, undefined);
        compare(menu.handleEscape, undefined);
        path.push("reminderEntry", "sessionEntry");
        findChild(menu, path[0]).forceActiveFocus(Qt.TabFocusReason);
        for (const name of path.slice(1)) {
            keyClick(Qt.Key_Tab);
            const target = findChild(menu, name);
            tryCompare(target, "activeFocus", true, 500, path.join(" → "));
        }
        for (const name of path.slice(0, -1).reverse()) {
            keyClick(Qt.Key_Backtab);
            tryCompare(findChild(menu, name), "activeFocus", true, 500, "Reverse: " + path.join(" ← "));
        }
        keyClick(Qt.Key_Backtab);
        tryCompare(findChild(menu, "sessionEntry"), "activeFocus", true);
        keyClick(Qt.Key_Tab);
        tryCompare(findChild(menu, "dndToggle"), "activeFocus", true);
        compare(app.activations, 0);
        compare(captureSpy.count, 0);
        compare(recorder.stops, 0);
        compare(sessionSpy.count, 0);
        menu.destroy();
    }

    function test_session_entry_forwards_once_without_arming_a_command() {
        const button = createTemporaryObject(buttonFactory, testCase, {desktopStudyEnabled: true});
        const menu = button.menuComponent.createObject(testCase);
        verify(menu);
        sessionSpy.target = button;
        sessionSpy.clear();
        const entry = findChild(menu, "sessionEntry");
        entry.forceActiveFocus(Qt.TabFocusReason);
        keyPress(Qt.Key_Return);
        compare(sessionSpy.count, 1);
        keyRelease(Qt.Key_Return);
        compare(sessionSpy.count, 1);
        entry.forceActiveFocus(Qt.TabFocusReason);
        keyPress(Qt.Key_Space);
        compare(sessionSpy.count, 1);
        keyRelease(Qt.Key_Space);
        compare(sessionSpy.count, 2);
        menu.destroy();
    }

    function test_reminder_entry_catalogue_geometry_accessibility_and_feedback() {
        const menu = createTemporaryObject(menuFactory, testCase);
        verify(waitForPolish(menu));
        const row = findChild(menu, "controlsEntryRow");
        const entry = findChild(menu, "reminderEntry");
        const session = findChild(menu, "sessionEntry");
        compare(entry.text, Actions.get("reminder.create").label);
        compare(entry.Accessible.name, "Set reminder");
        compare(entry.Accessible.role, Accessible.Button);
        compare(entry.Accessible.description, "Opens a dialog");
        verify(entry.activeFocusOnTab);
        compare(entry.tier, "quiet");
        compare(entry.disclosure, false);
        compare(entry.trailingComponent, null);
        compare(findChild(entry, "popupTooltip"), null);
        compare(entry.tooltip, undefined);
        compare(entry.x, 0);
        compare(entry.y, 0);
        compare(entry.height, row.height);
        compare(entry.label.mapToItem(row, 0, 0).x, 0);
        compare(entry.paintInsetX, -Style.popupQuietFeedbackOutset);
        compare(entry.background.x, -12);
        verify(entry.x + entry.width < session.x);
        const sessionX = session.x;
        const sessionY = session.mapToItem(menu, 0, 0).y;
        entry.visible = false;
        verify(waitForPolish(menu));
        compare(session.x, sessionX);
        compare(session.mapToItem(menu, 0, 0).y, sessionY);
        entry.visible = true;
        mouseMove(entry, entry.width / 2, entry.height / 2);
        tryCompare(entry, "hovered", true);
        compare(entry.background.color, PopupStyle.hoverFill);
        mousePress(entry);
        compare(entry.background.color, PopupStyle.buttonPressed);
        mouseRelease(entry);
    }

    function test_reminder_entry_forwards_once_per_activation_data() {
        return [{tag: "pointer", key: 0}, {tag: "return", key: Qt.Key_Return}, {tag: "space", key: Qt.Key_Space}];
    }

    function test_reminder_entry_forwards_once_per_activation(data) {
        const button = createTemporaryObject(buttonFactory, testCase, {desktopStudyEnabled: true, animationsEnabled: false});
        const menu = button.menuComponent.createObject(testCase);
        verify(menu);
        reminderSpy.target = button;
        reminderSpy.clear();
        const entry = findChild(menu, "reminderEntry");
        if (data.key) {
            entry.forceActiveFocus(Qt.TabFocusReason);
            keyPress(data.key);
            compare(reminderSpy.count, data.key === Qt.Key_Return ? 1 : 0);
            keyRelease(data.key);
        } else {
            mouseClick(entry);
        }
        compare(reminderSpy.count, 1);
        menu.destroy();
    }

    function test_headerless_geometry_mode_readback_busy_and_accent() {
        const neutralPalette = JSON.parse(JSON.stringify(PopupColors.defaults()));
        neutralPalette.accent.enabled = false;
        PopupStyle.palette = neutralPalette;
        const menu = createTemporaryObject(menuFactory, testCase, {
            "dndEnabled": false,
            "inhibited": true
        });
        compare(findChild(menu, "controlsTitle"), null);
        compare(findChild(menu, "bluetoothTile"), null);
        for (const name of ["dndToggle", "idleToggle"]) {
            const tile = findChild(menu, name);
            const label = findChild(tile, "toggleLabel");
            compare(tile.width, 160);
            compare(tile.height, tile.contentItem.implicitHeight + 2 * Style.compactSpacing);
            compare(tile.cornerRadius, 6);
            compare(label.font.pixelSize, 15);
            verify(label.width >= label.implicitWidth);
            verify(label.mapToItem(tile, 0, 0).y >= 0);
            verify(label.mapToItem(tile, label.width, label.height).y <= tile.height);
        }
        const tile = findChild(menu, "dndToggle");
        modeSpy.target = menu;
        modeSpy.clear();
        mouseClick(tile);
        compare(modeSpy.count, 1);
        compare(menu.dndEnabled, false);
        menu.dndEnabled = true;
        compare(tile.stateAmount, 1);
        verify(!tile.usesAccent);
        compare(tile.activeFill, PopupStyle.foreground);
        const palette = JSON.parse(JSON.stringify(PopupColors.defaults()));
        palette.accent = {
            "enabled": true,
            "color": "#a86040",
            "foreground": "#101010"
        };
        PopupStyle.palette = palette;
        compare(tile.activeFill.toString(), "#a86040");
        compare(tile.foregroundColor.toString(), "#101010");
        palette.accent.enabled = false;
        PopupStyle.palette = Object.assign({}, palette);
        compare(tile.activeFill, PopupStyle.foreground);
        menu.dndBusy = true;
        verify(tile.enabled);
        compare(tile.inverted, true);
        mouseClick(tile);
        compare(modeSpy.count, 2);
        menu.cornerScale = 0;
        compare(tile.cornerRadius, 0);
    }

    function test_commands_unknown_busy_active_and_held_return() {
        const recorder = createTemporaryObject(recordingFactory, testCase);
        const capture = createTemporaryObject(captureFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, {
            "recordingController": recorder,
            "captureController": capture
        });
        const start = findChild(menu, "recordCommand");
        const screenshot = findChild(menu, "captureCommand");
        const stop = findChild(menu, "stopRecordingCommand");
        captureSpy.target = menu;
        captureSpy.clear();
        recorder.active = null;
        verify(!start.enabled && screenshot.enabled && !stop.visible);
        compare(start.text, "Record");
        verify(start.Accessible.name.includes("Recording status unknown"));
        const unknown = findChild(menu, "recordingUnknown");
        verify(unknown.visible);
        compare(unknown.text, "Recording status unknown");
        compare(unknown.width, menu.width);
        mouseClick(start);
        compare(captureSpy.count, 0);
        screenshot.clicked();
        compare(captureSpy.signalArguments[0][0], "screenshot");
        captureSpy.clear();
        recorder.active = false;
        capture.busy = true;
        verify(!start.enabled);
        capture.busy = false;
        screenshot.clicked();
        compare(captureSpy.signalArguments[0][0], "screenshot");
        start.forceActiveFocus(Qt.TabFocusReason);
        keyPress(Qt.Key_Return);
        compare(captureSpy.signalArguments[1][0], "record");
        recorder.active = true;
        verify(!start.visible && !screenshot.visible && stop.visible);
        keyRelease(Qt.Key_Return);
        compare(recorder.stops, 0);
        compare(findChild(menu, "captureCommands").height, 44);
        compare(findChild(menu, "recordingStatus").text, "Recording");
        recorder.elapsedSeconds = 42;
        compare(findChild(menu, "recordingStatus").text, "Recording");
        recorder.stopBusy = true;
        verify(!stop.enabled);
        stop.clicked();
        compare(recorder.stops, 0);
        recorder.stopBusy = false;
        tryCompare(stop, "x", 168);
        mouseClick(stop);
        compare(recorder.stops, 1);
        recorder.active = null;
        menu.stopRecording();
        compare(recorder.stops, 1);
    }

    function test_capture_guards_data() {
        const rows = [];
        for (const active of [false, null, true]) {
            for (const mode of ["screenshot", "record", "text", "color", "invalid", ""]) {
                for (const recordingBusy of [false, true]) {
                    for (const captureBusy of [false, true]) {
                        for (const launchPending of [false, true])
                            rows.push({ tag: [mode, String(active), recordingBusy, captureBusy, launchPending].join("/"),
                                mode: mode, active: active, recordingBusy: recordingBusy, captureBusy: captureBusy, launchPending: launchPending });
                    }
                }
            }
        }
        return rows;
    }

    function test_capture_guards(data) {
        const expected = !data.recordingBusy && !data.captureBusy && !data.launchPending
            && (data.mode === "record" ? data.active === false : data.mode === "screenshot" && data.active !== true);
        compare(CaptureRules.allowed(data.mode, data.active, data.recordingBusy, data.captureBusy, data.launchPending), expected);
        const recorder = createTemporaryObject(recordingFactory, testCase, { active: data.active, stopBusy: data.recordingBusy });
        const capture = createTemporaryObject(captureFactory, testCase, { busy: data.captureBusy, launchPending: data.launchPending });
        const menu = createTemporaryObject(menuFactory, testCase, {
            recordingController: recorder, captureController: capture
        });
        captureSpy.target = menu;
        captureSpy.clear();
        compare(menu.requestCapture(data.mode), expected);
        compare(captureSpy.count, expected ? 1 : 0);
        if (expected)
            compare(captureSpy.signalArguments[0][0], data.mode);
        compare(findChild(menu, "captureCommand").enabled, CaptureRules.allowed("screenshot", data.active, data.recordingBusy, data.captureBusy, data.launchPending));
        compare(findChild(menu, "recordCommand").enabled, CaptureRules.allowed("record", data.active, data.recordingBusy, data.captureBusy, data.launchPending));
    }

    function test_glyphs_unknown_normalization_and_failure_lines() {
        const recorder = createTemporaryObject(recordingFactory, testCase);
        const capture = createTemporaryObject(captureFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, { recordingController: recorder, captureController: capture });
        verify(waitForPolish(menu));
        verify(waitForRendering(menu));
        for (const entry of [{ name: "captureCommandGlyph", kind: "corners" }, { name: "recordCommandGlyph", kind: "ring" }]) {
            const glyph = findChild(menu, entry.name);
            verify(glyph);
            compare(glyph.paths, CaptureGlyphs.paths[entry.kind]);
            verify(glyph.paths === CaptureGlyphs.paths[entry.kind]);
            compare(glyph.size, 16);
            fuzzyCompare(glyph.geometryScale, 16 / 22, 0.00001);
            const path = findChild(glyph, "captureGlyphPath");
            fuzzyCompare(path.strokeWidth * glyph.geometryScale, 1.5, 0.00001);
            const image = grabImage(glyph.parent);
            let inkPixels = 0;
            for (let y = 0; y < image.height; ++y) {
                for (let x = 0; x < image.width; ++x) {
                    if (image.pixel(x, y) !== image.pixel(8, 8))
                        inkPixels++;
                }
            }
            verify(inkPixels > 16, entry.kind + " paints outline ink around its empty centre");
            for (const size of [22, 32]) {
                glyph.size = size;
                fuzzyCompare(glyph.geometryScale, size / 22, 0.00001);
                fuzzyCompare(path.strokeWidth * glyph.geometryScale, 1.5, 0.00001);
            }
            glyph.size = 16;
        }
        recorder.active = undefined;
        compare(menu.recordingActive, null);
        verify(findChild(menu, "captureCommand").enabled);
        verify(!findChild(menu, "recordCommand").enabled);
        recorder.active = false;
        recorder.errorText = "Could not stop";
        capture.errorText = "Could not start";
        const error = findChild(menu, "captureError");
        compare(error.text, "Capture: Could not start\nRecord: Could not stop");
        compare(error.width, menu.width);
        compare(error.color, PopupStyle.error);
        verify(error.visible);
        recorder.active = null;
        compare(error.text, "Capture: Could not start");
        capture.errorText = "";
        verify(!error.visible);
        menu.dndError = "Could not change";
        compare(findChild(menu, "controlsError").color, PopupStyle.error);
    }

    function test_held_space_release_after_replacement_cannot_stop() {
        const recorder = createTemporaryObject(recordingFactory, testCase);
        const capture = createTemporaryObject(captureFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, {
            "recordingController": recorder,
            "captureController": capture
        });
        const start = findChild(menu, "recordCommand");
        start.forceActiveFocus(Qt.TabFocusReason);
        keyPress(Qt.Key_Space);
        recorder.active = true;
        keyRelease(Qt.Key_Space);
        compare(recorder.stops, 0);
    }

    function test_gate_retains_legacy_and_study_geometry_ignores_tray_changes() {
        const button = createTemporaryObject(buttonFactory, testCase);
        button.recordingController = createTemporaryObject(recordingFactory, testCase);
        button.dndEnabled = false;
        button.inhibited = false;
        compare(button.desktopStudyEnabled, false);
        let menu = button.menuComponent.createObject(testCase);
        verify(findChild(menu, "controlsTitle"));
        verify(findChild(menu, "controlsTrayGrid"));
        menu.destroy();
        button.desktopStudyEnabled = true;
        menu = button.menuComponent.createObject(testCase);
        compare(findChild(menu, "controlsTitle"), null);
        verify(waitForPolish(menu));
        const emptyHeight = menu.implicitHeight;
        const row = findChild(menu, "controlsEntryRow");
        const session = findChild(menu, "sessionEntry");
        const rowY = row.y;
        const sessionX = session.x;
        const sessionY = session.mapToItem(menu, 0, 0).y;
        button.trayItems = [
            {
                "id": "fixture",
                "title": "Fixture",
                "icon": "",
                "status": 0
            }
        ];
        verify(waitForPolish(menu));
        compare(menu.implicitHeight, emptyHeight);
        compare(row.y, rowY);
        compare(session.x, sessionX);
        compare(session.mapToItem(menu, 0, 0).y, sessionY);
        compare(emptyHeight, findChild(menu, "dndToggle").height + 3 * Style.spacing + findChild(menu, "captureCommands").height + 1 + row.height);
        button.trayItems = [];
        verify(waitForPolish(menu));
        compare(menu.implicitHeight, emptyHeight);
        compare(row.y, rowY);
        compare(session.x, sessionX);
        compare(session.mapToItem(menu, 0, 0).y, sessionY);
        menu.destroy();
    }

    name: "ControlsStudy"
    visible: true
    when: windowShown
    width: 420
    height: 520

    Component {
        id: notificationsFactory
        QtObject {
            property bool ready: true
            property int unseen: 0
        }
    }

    SignalSpy {
        id: notificationsSpy
        signalName: "notificationsRequested"
    }

    Component {
        id: menuFactory

        ControlsMenu {
            animationsEnabled: false
        }
    }

    Component {
        id: buttonFactory

        ControlsButton {}
    }

    Component {
        id: trayAppFactory

        QtObject {
            property string id: "fixture"
            property string title: "Fixture"
            property string icon: ""
            property int status: 0
            property bool onlyMenu: false
            property int activations: 0

            function activate() {
                activations++;
            }
        }
    }

    Component {
        id: recordingFactory

        QtObject {
            property var active: false
            property var elapsedSeconds: null
            property bool stopBusy: false
            property string errorText: ""
            property int stops: 0

            function stop() {
                stops++;
            }
        }
    }

    Component {
        id: captureFactory

        QtObject {
            property bool busy: false
            property bool launchPending: false
            property string errorText: ""
        }
    }

    SignalSpy {
        id: sessionSpy
        signalName: "sessionRequested"
    }

    SignalSpy {
        id: reminderSpy
        signalName: "reminderRequested"
    }

    SignalSpy {
        id: captureSpy

        signalName: "captureRequested"
    }

    SignalSpy {
        id: modeSpy

        signalName: "dndToggleRequested"
    }
}
