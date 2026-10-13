import QtQuick
import QtTest
import ".." as Panel
import "../AudioStreams.js" as Streams
import "../InputLevel.js" as InputLevel
import "../AudioIcons.js" as AudioIcons
import "../components/PanelStyle.js" as Style
import "../components"
import "../components/PopupPalette.js" as PopupPalette

TestCase {
    id: testCase
    name: "AudioMenu"
    when: windowShown
    visible: true
    width: 400
    height: 600

    function init() {
        failOnWarning(/Binding loop detected/);
    }

    function test_input_level_fraction_and_wanted() {
        // Native peak is cube-root amplitude: dBFS = 60 * log10(peak).
        for (const sample of [{db: -60, fraction: 0}, {db: -20, fraction: 2 / 3}, {db: 0, fraction: 1}])
            fuzzyCompare(InputLevel.fraction(Math.pow(10, sample.db / 60)), sample.fraction, 0.000001);
        for (const peak of [0, -1, NaN])
            compare(InputLevel.fraction(peak), 0);
        compare(InputLevel.fraction(2), 1);
        for (const popup of [false, true])
            for (const available of [false, true])
                for (const muted of [false, true])
                    compare(InputLevel.wanted(popup, available, muted), popup && available && !muted);
    }

    function test_input_level_inside_row_jumps_and_hides() {
        const menu = createTemporaryObject(menuComponent, fixture, {
            available: true, microphone: true, devices: ordinaryDevices(),
            inputLevelKnown: true, inputLevel: 0.5, width: 328
        });
        verify(waitForRendering(menu));
        const row = childNamed(menu, "volumeRow");
        const slider = childNamed(menu, "volumeSlider");
        const meter = childNamed(menu, "inputLevel");
        compare(row.height, Style.popupTrailingActionWidth);
        compare(meter.height, 2);
        compare(meter.radius, meter.height / 2);
        compare(meter.mapToItem(row, 0, 0).y, 25);
        compare(meter.mapToItem(row, 0, meter.height).y, 27);
        compare(meter.y - (slider.handle.y + slider.handle.height), 2);
        compare(meter.x, slider.background.x);
        compare(meter.width, slider.background.width / 2);
        compare(meter.color, PopupStyle.secondary);
        compare(meter.Accessible.role, Accessible.Indicator);
        compare(meter.Accessible.name, "Input level");
        verify(!meter.activeFocusOnTab);
        menu.inputLevel = 1;
        compare(meter.width, slider.background.width, "Reading jumps on the update frame");
        menu.inputLevel = 2;
        compare(meter.width, slider.background.width);
        menu.inputLevel = -1;
        compare(meter.width, 0);
        for (const property of ["muted", "available", "inputLevelKnown", "microphone"]) {
            const initial = menu[property];
            menu[property] = !initial;
            verify(!meter.visible, property);
            menu[property] = initial;
            verify(meter.visible, property);
        }
        compare(row.height, Style.popupTrailingActionWidth);
        const fresh = createTemporaryObject(menuComponent, fixture, {
            available: true, microphone: true, devices: ordinaryDevices(), width: 328
        });
        verify(!childNamed(fresh, "inputLevel").visible, "Unknown before the first vector");
    }
    function cleanup() {
        PopupStyle.palette = PopupPalette.defaults();
    }

    function verifyBetweenInks(actual, first, second) {
        for (const channel of ["r", "g", "b"]) {
            if (first[channel] === second[channel])
                compare(actual[channel], first[channel]);
            else
                verify(actual[channel] > Math.min(first[channel], second[channel]) && actual[channel] < Math.max(first[channel], second[channel]), channel + " must be strictly between inks: " + actual + " between " + first + " and " + second);
        }
    }

    function test_mute_track_blends_own_flips_and_jumps_external_flips_data() {
        return [
            {tag: "output-own", microphone: false, own: true},
            {tag: "input-own", microphone: true, own: true},
            {tag: "output-external", microphone: false, own: false},
            {tag: "input-external", microphone: true, own: false}
        ];
    }

    function test_mute_track_blends_own_flips_and_jumps_external_flips(data) {
        const menu = createTemporaryObject(menuComponent, fixture, {
            available: true,
            microphone: data.microphone,
            ownFlip: data.own,
            animationsEnabled: true,
            volume: 0.5,
            devices: ordinaryDevices(),
            width: 328
        });
        verify(waitForRendering(menu));
        mouseMove(fixture, 390, 590);
        const button = childNamed(menu, "muteButton");
        const icon = childNamed(menu, "muteIconLabel").children[0];
        const slider = childNamed(menu, "volumeSlider");
        const fill = childNamed(slider, "sliderFill");
        const restFill = Qt.rgba(button.background.color.r, button.background.color.g, button.background.color.b, button.background.color.a);
        const restInk = Qt.rgba(icon.color.r, icon.color.g, icon.color.b, icon.color.a);
        const liveFill = Qt.rgba(fill.color.r, fill.color.g, fill.color.b, fill.color.a);
        const liveThumb = Qt.rgba(slider.handle.color.r, slider.handle.color.g, slider.handle.color.b, slider.handle.color.a);
        const muted = PopupStyle.disabledText;
        menu.muted = true;
        verify(icon.muted, "Glyph swaps on the request frame");
        compare(button.background.color, restFill);
        compare(icon.color, restInk);
        if (data.own) {
            // Controller clears its mark after observers consume the flip;
            // the already-started paint must still finish its 120ms blend.
            menu.ownFlip = false;
            wait(Style.stateMotionDuration / 4);
            verifyBetweenInks(fill.color, liveFill, muted);
            verifyBetweenInks(slider.handle.color, liveThumb, muted);
        } else {
            compare(fill.color, muted);
            compare(slider.handle.color, muted);
            menu.ownFlip = true;
            compare(fill.color, muted, "A late key mark cannot move paint twice");
        }
        tryCompare(fill, "color", muted);
        tryCompare(slider.handle, "color", muted);
        menu.ownFlip = false;
        menu.muted = false;
        compare(fill.color, liveFill);
        compare(slider.handle.color, liveThumb);
        compare(button.background.color, restFill);
        compare(icon.color, restInk);
    }

    Item {
        id: fixture
        visible: true
        width: 400
        height: 600
    }

    Component {
        id: menuComponent
        Panel.AudioMenu {}
    }

    Component {
        id: feedbackComponent
        Item {
            id: backend
            width: 400
            height: 600
            property int writes: 0
            property QtObject node: QtObject {
                property int id: 7
                property int type: 101
                property bool isStream: true
                property bool ready: true
                property string description: "Player"
                property string name: "player"
                property var properties: ({})
                property QtObject audio: QtObject {
                    property real volume: 0.4
                    property bool muted: false
                }
            }
            readonly property var nodes: [node]
            readonly property var rows: Streams.rows(nodes, 101)
            property alias menu: feedbackMenu
            Panel.AudioMenu {
                id: feedbackMenu
                available: true
                devices: [{id: 1, name: "Speakers", selected: true}]
                advancedExpanded: true
                streamRows: backend.rows
                onStreamVolumeRequested: (streamId, volume) => {
                    backend.writes++;
                    streamError = Streams.setVolume(backend.nodes, true, 101, streamId, volume);
                }
            }
        }
    }

    Component {
        id: liveNodeComponent
        QtObject {
            property bool ready: true
            property QtObject audio: QtObject {
                property real volume: 0.4
                property bool muted: false
            }
        }
    }

    Component {
        id: dictationControllerComponent
        QtObject {
            property bool settingsAvailable: true
            property bool available: true
            property string settingsFeedback: ""
            property var held: ({})
            function shownValue(key) {
                return snapshot.configured[key] || "";
            }
            function pendingFor(key) {
                return false;
            }
            function blockedReason(key) {
                return "";
            }
            property var snapshot: ({
                engine: "",
                configured: ({}),
                pending: ({}),
                choices: ({}),
                applied: ({}),
                error: "",
                phase: ""
            })
        }
    }

    // What an unavailable readout shows: an em dash, U+2014.
    readonly property string unavailableReadout: "\u2014"

    FontMetrics {
        id: readoutMetrics
    }

    SignalSpy {
        id: muteSpy
        signalName: "muteRequested"
    }
    SignalSpy {
        id: volumeSpy
        signalName: "volumeRequested"
    }
    SignalSpy {
        id: deviceSpy
        signalName: "deviceRequested"
    }
    SignalSpy {
        id: streamSpy
        signalName: "streamVolumeRequested"
    }
    SignalSpy {
        id: mixerSpy
        signalName: "mixerRequested"
    }

    function childNamed(item, name) {
        if (name === "mixerButton" && item.overflow) {
            item.overflow.clicked();
            wait(0);
            return findChild(item.popupHost, name);
        }
        if (item.deviceDropdown) {
            const popupResult = childNamed(item.deviceDropdown.list, name);
            if (popupResult !== null)
                return popupResult;
        }
        if (item.choiceList) {
            const listResult = childNamed(item.choiceList, name);
            if (listResult !== null)
                return listResult;
        }
        if (item.objectName === name)
            return item;
        if (item.contentItem) {
            const contentResult = childNamed(item.contentItem, name);
            if (contentResult !== null)
                return contentResult;
        }
        for (const child of item.children) {
            const result = childNamed(child, name);
            if (result !== null)
                return result;
        }
        return null;
    }

    function ordinaryDevices() {
        return [{
            id: 1,
            name: "Speakers",
            selected: true
        }];
    }

    function test_font_mute_and_level_changes_keep_target_and_track_geometry_data() {
        const rows = [];
        for (const profile of AudioIcons.availableProfiles.filter(profile => profile !== "ripple")) {
            for (const microphone of [false, true])
                rows.push({tag: profile + (microphone ? "-input" : "-output"), profile: profile, microphone: microphone});
        }
        return rows;
    }

    function test_font_mute_and_level_changes_keep_target_and_track_geometry(data) {
        const menu = createMenu({available: true, animationsEnabled: false, iconProfile: data.profile, iconFontFamily: AudioIcons.fontFamily(data.profile), microphone: data.microphone});
        verify(waitForRendering(menu));
        const button = childNamed(menu, "muteButton");
        const slider = childNamed(menu, "volumeSlider");
        const expected = [button.x, button.width, slider.x, slider.width, slider.background.width];
        for (const level of [0, 0.05, 0.5, 1]) {
            for (const muted of [false, true]) {
                const changed = menu.volume !== level || menu.muted !== muted;
                menu.volume = level;
                menu.muted = muted;
                if (changed)
                    verify(waitForRendering(menu));
                const actual = [button.x, button.width, slider.x, slider.width, slider.background.width];
                for (let i = 0; i < actual.length; ++i)
                    fuzzyCompare(actual[i], expected[i], 0.01, "Geometry must not follow current glyph bounds");
            }
        }
        destroyMenu(menu);
    }

    function audioSelector(menu) {
        const selector = childNamed(menu, "deviceSelector");
        verify(selector !== null, "Audio's device field uses PopupSelector");
        return selector;
    }

    function subjectError(menu, name) {
        const error = childNamed(menu, name + "Message");
        verify(error !== null, name + " is the subject error object's name");
        return error;
    }

    function audioVolumeRow(menu) {
        const row = childNamed(menu, "volumeRow");
        verify(row !== null, "Audio's volume control is one fixed-height row");
        return row;
    }

    function deviceChevron(menu, selector) {
        const chevron = childNamed(menu, "deviceChevron");
        verify(chevron !== null, "Audio selector caret is named deviceChevron");
        return chevron;
    }

    function createMenu(properties) {
        const supplied = properties || {};
        const initial = Object.assign({}, supplied);
        if (supplied.available === true && !Object.prototype.hasOwnProperty.call(supplied, "devices"))
            initial.devices = ordinaryDevices();
        const menu = menuComponent.createObject(fixture, initial);
        verify(menu !== null, "AudioMenu must be constructible with fake properties");
        muteSpy.target = menu;
        volumeSpy.target = menu;
        deviceSpy.target = menu;
        mixerSpy.target = menu;
        streamSpy.target = menu;
        return menu;
    }

    function destroyMenu(menu) {
        muteSpy.target = null;
        volumeSpy.target = null;
        deviceSpy.target = null;
        mixerSpy.target = null;
        streamSpy.target = null;
        menu.destroy();
    }

    // A readout's column is as wide as its widest value, "100%" in the label's own font.
    function readoutColumn(label) {
        readoutMetrics.font = label.font;
        return Math.ceil(readoutMetrics.advanceWidth("100%"));
    }

    // What a row draws for its slider and its readout, in the menu's coordinates.
    function readoutGeometry(menu, slider, label) {
        return {
            name: label.objectName + " at " + label.text,
            implicitWidth: label.implicitWidth,
            alignment: label.effectiveHorizontalAlignment,
            sliderWidth: slider.width,
            sliderEnd: slider.mapToItem(menu, slider.width, 0).x,
            trackEnd: slider.background.mapToItem(menu, slider.background.width, 0).x,
            labelX: label.mapToItem(menu, 0, 0).x,
            labelWidth: label.width,
            spacing: label.parent.spacing
        };
    }

    // Whatever the value, the slider and the readout's column sit where the first drawing put
    // them, and the column starts at the slider's end plus the row's spacing.
    function verifyReadoutColumn(label, drawn) {
        for (const now of drawn) {
            for (const key of ["sliderWidth", "sliderEnd", "trackEnd", "labelX", "labelWidth"])
                fuzzyCompare(now[key], drawn[0][key], 0.01, now.name + ": " + key + " moved");
        }
        for (const now of drawn) {
            fuzzyCompare(now.labelWidth, readoutColumn(label), 0.01, now.name + ": the column is as wide as the widest value");
            verify(now.labelWidth >= now.implicitWidth, now.name + ": the column holds the value");
            fuzzyCompare(now.labelX, now.sliderEnd + now.spacing, 0.01, now.name + ": the column starts where the slider ends");
            compare(now.alignment, Text.AlignLeft, now.name + ": the text starts at the column's start");
        }
    }

    function test_collapsed_on_creation_and_reset() {
        const menu = createMenu({
            available: true,
            devices: [
                {
                    id: 1,
                    name: "Speakers",
                    selected: true
                }
            ]
        });
        const selector = audioSelector(menu);
        const list = childNamed(menu, "deviceList");
        verify(list !== null);
        verify(selector !== null);
        compare(menu.devicesExpanded, false);
        compare(menu.deviceDropdown.visible, false);
        compare(menu.advancedExpanded, false);
        verify(childNamed(menu, "audioOverflow").visible);

        menu.devicesExpanded = true;
        menu.advancedExpanded = true;
        menu.reset();
        compare(menu.advancedExpanded, false);
        compare(menu.devicesExpanded, false);
        compare(menu.deviceDropdown.visible, false);
        verify(menu.activeFocus);
        destroyMenu(menu);
    }
    function test_overflow_escape_reset_and_selector_exclusion_do_not_dispatch() {
        const menu = createMenu({animationsEnabled: false, devices: [{id: 1, name: "Speakers", selected: true}]});
        mixerSpy.clear();
        menu.overflow.clicked();
        verify(menu.dropdownSurface !== null);
        verify(menu.handleEscape());
        compare(menu.dropdownSurface, null);
        verify(menu.overflow.activeFocus);
        menu.overflow.clicked();
        menu.devicesExpanded = true;
        verify(!menu.overflow.opened);
        menu.closeDropdown();
        menu.overflow.clicked();
        menu.reset();
        compare(menu.dropdownSurface, null);
        compare(mixerSpy.count, 0);
        destroyMenu(menu);
    }
    function test_flat_controls_inline_disclosure_and_terminal_navigation() {
        const menu = createMenu({available: true, deviceName: "Desk speakers", volume: 0.65, animationsEnabled: false});
        verify(waitForRendering(menu));
        const selector = audioSelector(menu);
        const volumeGroup = childNamed(menu, "audioVolumeControls");
        const tasks = childNamed(menu, "audioTasks");
        const header = childNamed(menu, "popupHeader");
        fuzzyCompare(volumeGroup.mapToItem(menu, 0, 0).y - selector.mapToItem(menu, 0, selector.height).y, Style.popupGroupSpacing, 0.5);
        fuzzyCompare(tasks.mapToItem(menu, 0, 0).y - volumeGroup.mapToItem(menu, 0, volumeGroup.height).y, Style.popupGroupSpacing, 0.5);
        compare(menu.popupRadius, 8);
        compare(childNamed(menu, "audioDeviceSection"), null);
        compare(childNamed(menu, "audioApplicationsSection"), null);
        verify(!childNamed(menu, "applicationSurface").background.visible);
        compare(header.titleLabel.font.pixelSize, 18);
        compare(header.titleLabel.font.bold, false);
        compare(header.iconSize, 26);
        const apps = childNamed(menu, "advancedButton");
        const mixer = childNamed(menu, "mixerButton");
        compare(apps.width, menu.width);
        compare(apps.font.pixelSize, Style.contentSize);
        compare(mixer.height, 40);
        verify(menu.dropdownSurface !== null);
        menu.closeDropdown();
        compare(childNamed(menu, "volumeLabel").font.family, selector.field.font.family);
        menu.cornerScale = 0;
        compare(menu.popupRadius, 0);
        compare(childNamed(menu, "volumeSlider").handle.radius, 7);
        compare(childNamed(menu, "volumeSlider").background.radius, 2);
        compare(menu.overflow.background.radius, 16);
        const controller = createTemporaryObject(dictationControllerComponent, fixture);
        menu.microphone = true;
        menu.dictationController = controller;
        menu.reset();
        const dictation = childNamed(menu, "dictationSettings");
        tryVerify(() => dictation.visible);
        tryVerify(() => dictation.mapToItem(menu, 0, 0).y >= tasks.mapToItem(menu, 0, tasks.height).y + Style.popupGroupSpacing, 1000, "Dictation is last, after Applications");
        controller.destroy();
        destroyMenu(menu);
    }
    function test_palette_is_shared_and_refreshes_never_write() {
        const menu = createMenu({available: true, volume: 0.5, animationsEnabled: false});
        volumeSpy.clear();
        muteSpy.clear();
        deviceSpy.clear();
        const palette = JSON.parse(JSON.stringify(PopupPalette.defaults()));
        palette.surface.color = "#294959";
        palette.list.opacity = 0;
        palette.button.normal = "#123456";
        palette.button.focus = "#345678";
        palette.button.opacity = 0.4;
        PopupStyle.palette = palette;
        const mixer = childNamed(menu, "mixerButton");
        menu.forceActiveFocus();
        mouseMove(fixture, 395, 595);
        const slider = childNamed(menu, "volumeSlider");
        compare(slider.background.color, Qt.tint("#123456", Qt.rgba(1, 1, 1, 0.12)));
        compare(childNamed(slider, "sliderFill").color, slider.fillColor);
        compare(mixer.background.color, Qt.rgba(0, 0, 0, 0));
        mixer.forceActiveFocus(Qt.TabFocusReason);
        compare(mixer.background.color, PopupStyle.quietFocus);
        menu.volume = 0.75;
        menu.muted = true;
        menu.reset();
        compare(volumeSpy.count, 0);
        compare(muteSpy.count, 0);
        compare(deviceSpy.count, 0);
        destroyMenu(menu);
    }
    function test_disclosure_clearance_and_reserved_percentage_width() {
        const menu = createMenu({available: true, volume: 0.64, animationsEnabled: false,
            streamRows: [{id: 1, label: "Player", node: {ready: true, audio: {volume: 0.3, muted: false}}}]});
        const trigger = childNamed(menu, "advancedButton");
        const applications = childNamed(menu, "audioApplications");
        verify(waitForRendering(menu));
        const collapsedHeight = menu.implicitHeight;
        menu.advancedExpanded = true;
        verify(waitForRendering(menu));
        fuzzyCompare(applications.mapToItem(menu, 0, 0).y - trigger.mapToItem(menu, 0, trigger.height).y, 12, 0.5);
        const value = childNamed(menu, "volumeLabel");
        const slider = childNamed(menu, "volumeSlider");
        fuzzyCompare(value.width, readoutColumn(value), 0.5);
        verify(value.width > Math.ceil(value.implicitWidth), "64% sits in the column of 100%");
        fuzzyCompare(value.mapToItem(menu, 0, 0).x - slider.background.mapToItem(menu, slider.background.width, 0).x, 9, 0.5);
        menu.advancedExpanded = false;
        verify(waitForRendering(menu));
        compare(menu.implicitHeight, collapsedHeight);
        destroyMenu(menu);
    }

    function test_expanding_and_selecting_device_emits_id_and_collapses() {
        const menu = createMenu({
            available: true,
            devices: [
                {
                    id: 7,
                    name: "Desk speakers",
                    selected: true
                },
                {
                    id: 42,
                    name: "Headphones",
                    selected: false
                }
            ]
        });
        const selector = audioSelector(menu);
        const button = selector.field;
        verify(button !== null);
        verify(waitForRendering(menu));
        const collapsedHeight = menu.implicitHeight;
        mouseClick(button, button.width / 2, button.height / 2);
        compare(menu.devicesExpanded, true);
        compare(menu.implicitHeight, collapsedHeight);

        const list = selector.choiceList;
        tryVerify(() => list.itemAtIndex(1) !== null, 1000, "expanded device rows must be available");
        const row = list.itemAtIndex(1);
        tryCompare(menu.deviceDropdown, "reveal", 1);
        deviceSpy.clear();
        mouseClick(row, row.width / 2, row.height / 2);
        compare(deviceSpy.count, 1);
        compare(deviceSpy.signalArguments[0][0], 42);
        compare(menu.devicesExpanded, false);
        destroyMenu(menu);
    }

    function test_shared_dropdown_keeps_readback_separate_from_keyboard_target_data() {
        return [{tag: "return", key: Qt.Key_Return}, {tag: "enter", key: Qt.Key_Enter}, {tag: "space", key: Qt.Key_Space}];
    }

    function test_shared_dropdown_keeps_readback_separate_from_keyboard_target(data) {
        const menu = createMenu({
            available: true,
            animationsEnabled: false,
            devices: [{id: 7, name: "Speakers", selected: true}, {id: 42, name: "Headphones", selected: false}]
        });
        const selector = audioSelector(menu);
        const button = selector.field;
        button.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        tryCompare(menu.deviceDropdown, "opened", true);
        const list = selector.choiceList;
        const first = list.itemAtIndex(0);
        const second = list.itemAtIndex(1);
        deviceSpy.clear();
        keyClick(Qt.Key_Down);
        compare(list.currentIndex, 1);
        verify(first.selectionMarked);
        verify(!second.selectionMarked);
        verify(second.keyboardHighlighted);
        verify(second.background.color.a > 0.2);
        compare(deviceSpy.count, 0);
        menu.cornerScale = 0;
        compare(second.background.radius, 0);
        compare(menu.deviceDropdown.inputSurface.radius, 0);
        keyClick(data.key);
        compare(deviceSpy.count, 1);
        compare(deviceSpy.signalArguments[0][0], 42);
        verify(!menu.devicesExpanded);
        verify(button.activeFocus);
        verify(first.selectionMarked, "request does not replace observed selection");
        menu.devices = [{id: 42, name: "Headphones", selected: true}, {id: 7, name: "Speakers", selected: false}];
        menu.devicesExpanded = true;
        tryCompare(menu.deviceDropdown, "opened", true);
        compare(selector.currentIndex, 0);
        tryVerify(() => list.itemAtIndex(0).selectionMarked);
        keyClick(Qt.Key_Escape);
        verify(!menu.devicesExpanded);
        verify(button.activeFocus);
        compare(deviceSpy.count, 1);
        destroyMenu(menu);
    }

    function test_external_state_updates_do_not_request_writes() {
        const menu = createMenu({
            available: true,
            volume: 0.25,
            muted: false,
            streamRows: [{id: 1, label: "Player", node: {ready: true, audio: {volume: 0.5, muted: false}}}]
        });
        const slider = childNamed(menu, "volumeSlider");
        verify(slider !== null);
        volumeSpy.clear();
        muteSpy.clear();

        menu.volume = 0.75;
        menu.muted = true;
        compare(slider.value, 0.75);
        compare(menu.muted, true);
        compare(volumeSpy.count, 0);
        compare(muteSpy.count, 0);

        menu.deviceError = "Device switch was not confirmed.";
        menu.muteError = "Mute was not confirmed.";
        menu.mixerError = "Could not open audio mixer.";
        menu.streamError = "Application volume was not confirmed.";
        menu.advancedExpanded = true;
        verify(waitForRendering(menu));
        tryCompare(childNamed(menu, "advancedReveal"), "animating", false);
        const selector = audioSelector(menu);
        const row = audioVolumeRow(menu);
        const applications = childNamed(menu, "audioApplications");
        const header = childNamed(menu, "popupHeader");
        for (const entry of [
            ["deviceError", selector.field],
            ["muteError", row],
            ["mixerError", header],
            ["streamError", applications]
        ]) {
            const error = subjectError(menu, entry[0]);
            verify(error !== null, entry[0] + " must have its own line");
            verify(error.visible, entry[0] + " must be visible");
            compare(error.text, menu[entry[0]]);
            verify(error.mapToItem(menu, 0, 0).y >= entry[1].mapToItem(menu, 0, entry[1].height).y, entry[0] + " follows its subject");
        }
        compare(childNamed(menu, "errorMessage"), null);
        destroyMenu(menu);
    }

    function test_disclosures_click_collapse_then_leave_and_keyboard_focus() {
        const menu = createMenu({
            available: true,
            devices: [{id: 1, name: "Speakers", selected: true}]
        });
        verify(waitForRendering(menu));
        for (const entry of [["advancedButton", "advancedExpanded"]]) {
            const button = childNamed(menu, entry[0]);
            for (let cycle = 0; cycle < 2; cycle++) {
                mouseClick(button, button.width / 2, button.height / 2);
                compare(menu[entry[1]], true);
                compare(button.expanded, true);
                mouseMove(fixture, 390, 590);
                tryCompare(button, "hovered", false);
                verify(!button.visualFocus);
                verify(button.Accessible.checked);
                tryCompare(button.background, "color", Qt.rgba(0, 0, 0, 0));
                mouseClick(button, button.width / 2, button.height / 2);
                compare(menu[entry[1]], false);
                compare(button.expanded, false);
                mouseMove(fixture, 390, 590);
                tryCompare(button, "hovered", false);
                verify(!button.visualFocus);
                tryCompare(button.background, "color", Qt.rgba(0, 0, 0, 0));
            }
            keyClick(Qt.Key_Tab);
            keyClick(Qt.Key_Backtab);
            verify(button.visualFocus);
            keyClick(Qt.Key_Space);
            compare(menu[entry[1]], true);
            keyClick(Qt.Key_Space);
            compare(menu[entry[1]], false);
            verify(button.visualFocus, "keyboard collapse retains visible focus");
            compare(button.background.color, PopupStyle.quietFocus);
            mouseClick(button, button.width / 2, button.height / 2);
            mouseMove(fixture, 390, 590);
            verify(menu[entry[1]]);
            verify(!button.visualFocus, "pointer activation clears keyboard styling");
            tryCompare(button.background, "color", Qt.rgba(0, 0, 0, 0));
            menu[entry[1]] = false;
        }
        menu.advancedExpanded = true;
        menu.reset();
        verify(!menu.advancedExpanded);
        compare(childNamed(menu, "advancedButton").expanded, false);
        destroyMenu(menu);
    }

    function test_live_device_removal_hides_expanded_list_safely() {
        const menu = createMenu({
            available: true,
            devices: [
                {
                    id: 3,
                    name: "USB",
                    selected: true
                }
            ]
        });
        childNamed(menu, "deviceButton").click();
        compare(menu.devicesExpanded, true);
        menu.devices = [];
        compare(menu.deviceDropdown.visible, false);
        compare(childNamed(menu, "deviceButton").enabled, false);
        destroyMenu(menu);
    }

    function test_keyboard_slider_interaction_requests_volume() {
        const menu = createMenu({
            available: true,
            volume: 0.5
        });
        const slider = childNamed(menu, "volumeSlider");
        verify(slider !== null);
        volumeSpy.clear();
        slider.forceActiveFocus();
        keyClick(Qt.Key_Right);
        verify(volumeSpy.count > 0, "keyboard slider changes must request a volume write");
        compare(volumeSpy.signalArguments[volumeSpy.count - 1][0], slider.value);
        destroyMenu(menu);
    }

    function test_muted_volume_preserves_state_and_explicit_requests_data() {
        const rows = [];
        for (const microphone of [false, true]) {
            for (const style of ["square", "filled", "rounded"])
                rows.push({tag: microphone + "-" + style, microphone: microphone, style: style});
        }
        return rows;
    }

    function test_muted_volume_preserves_state_and_explicit_requests(data) {
        const menu = createMenu({available: true, volume: 0.65, microphone: data.microphone, sliderStyle: data.style});
        verify(waitForRendering(menu));
        const slider = childNamed(menu, "volumeSlider");
        const fill = childNamed(slider, "sliderFill");
        volumeSpy.clear();
        muteSpy.clear();
        for (const muted of [true, false, true]) {
            menu.muted = muted;
            wait(0);
            compare(slider.value, 0.65);
            fuzzyCompare(fill.width, 0.65 * slider.background.width, 0.01);
            fuzzyCompare(slider.handle.x, slider.leftPadding + 0.65 * (slider.availableWidth - slider.handle.width), 0.01);
            compare(volumeSpy.count, 0);
            compare(muteSpy.count, 0);
        }
        slider.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Right);
        compare(volumeSpy.count, 1);
        fuzzyCompare(volumeSpy.signalArguments[0][0], 0.66, 0.001);
        mouseDrag(slider, slider.handle.width / 2, slider.height / 2, slider.width * 0.75, 0);
        verify(volumeSpy.count > 1);
        verify(volumeSpy.signalArguments[volumeSpy.count - 1][0] > 0.7);
        compare(muteSpy.count, 0);
        verify(menu.muted);
        fuzzyCompare(fill.width, slider.position * slider.background.width, 0.01);
        fuzzyCompare(slider.handle.x, slider.leftPadding + slider.visualPosition * (slider.availableWidth - slider.handle.width), 0.01);
        destroyMenu(menu);
    }

    function test_keyboard_mixer_request_preserves_focus() {
        const menu = createMenu({available: true, advancedExpanded: true});
        const mixer = childNamed(menu, "mixerButton");
        verify(waitForRendering(menu));
        mixerSpy.clear();
        mixer.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        compare(mixerSpy.count, 1);
        verify(menu.overflow.activeFocus);
        menu.mixerError = "Mixer launch failed";
        verify(waitForRendering(menu));
        const error = subjectError(menu, "mixerError");
        verify(error.visible);
        menu.reset();
        verify(menu.activeFocus);
        verify(!menu.advancedExpanded);
        destroyMenu(menu);
    }

    function test_slider_style_switch_does_not_change_audio() {
        const menu = createMenu({
            available: true,
            volume: 0.65
        });
        const slider = childNamed(menu, "volumeSlider");
        compare(slider.appearance, "rounded");
        volumeSpy.clear();
        menu.sliderStyle = "filled";
        compare(slider.appearance, "filled");
        compare(slider.value, 0.65);
        compare(volumeSpy.count, 0);
        destroyMenu(menu);
    }

    function test_visible_content_shares_horizontal_insets() {
        const menu = createMenu({
            available: true,
            deviceName: "Speakers",
            volume: 0.65
        });
        const selector = audioSelector(menu);
        const name = selector.valueLabel;
        const mute = childNamed(menu, "muteIconLabel");
        const value = childNamed(menu, "volumeLabel");
        const chevron = deviceChevron(menu, selector);
        menu.advancedExpanded = true;
        tryVerify(() => name.width > 0 && value.width > 0);
        fuzzyCompare(name.mapToItem(menu, 0, 0).x, Style.popupCommandInset, 0.5);
        const muteButton = childNamed(menu, "muteButton");
        const volumeRow = audioVolumeRow(menu);
        const icon = mute.children[0];
        compare(volumeRow.width, menu.width);
        compare(volumeRow.height, 32);
        compare(muteButton.width, 32);
        compare(muteButton.height, 32);
        for (const microphone of [false, true]) {
            menu.microphone = microphone;
            const expectedLabel = microphone ? "Input device" : "Output device";
            compare(selector.label, expectedLabel);
            compare(selector.field.Accessible.name, expectedLabel + ": " + name.text);
            fuzzyCompare(selector.field.mapToItem(menu, 0, 0).y - selector.labelItem.mapToItem(menu, 0, selector.labelItem.height).y, Style.spaceAttached, 0.5);
            fuzzyCompare(volumeRow.mapToItem(menu, 0, 0).y - selector.mapToItem(menu, 0, selector.height).y, Style.popupGroupSpacing, 0.5);
        }
        for (const microphone of [false, true]) {
            menu.microphone = microphone;
            for (const muted of [false, true]) {
                menu.muted = muted;
                verify(waitForRendering(menu));
                fuzzyCompare(icon.mapToItem(muteButton, icon.width / 2, icon.height / 2).y, muteButton.height / 2, 0.5);
            }
        }
        menu.microphone = false;
        menu.muted = false;
        const slider = childNamed(menu, "volumeSlider");
        for (const appearance of ["square", "filled", "rounded"]) {
            menu.sliderStyle = appearance;
            // Track inset updates immediately; RowLayout moves the slider during polish.
            const spacing = appearance === "rounded" ? 0 : appearance === "filled" ? Style.compactSpacing : Style.smallSpacing;
            tryVerify(() => Math.abs(slider.x - muteButton.x - muteButton.width - spacing) <= 0.5);
            const track = slider.background;
            const gap = track.mapToItem(menu, 0, 0).x - muteButton.mapToItem(menu, muteButton.width, 0).x;
            verify(gap >= 8 && gap <= 13, appearance + " button-to-track gap: " + gap);
        }
        const bounds = icon.headerOpticalBounds;
        fuzzyCompare(icon.mapToItem(menu, bounds.x, bounds.y).x, 0, 0.5);
        fuzzyCompare(icon.mapToItem(muteButton, icon.width / 2, icon.height / 2).y, muteButton.height / 2, 0.5);
        fuzzyCompare(value.mapToItem(menu, value.width, 0).x, menu.width, 0.5);
        fuzzyCompare(chevron.mapToItem(menu, chevron.width / 2, 0).x, selector.field.mapToItem(menu, selector.field.width - selector.field.rightPadding - selector.caretSlot.width / 2, 0).x, 0.5);
        fuzzyCompare(menu.overflow.mapToItem(menu, menu.overflow.width - menu.overflow.inkInsetEnd, 0).x, menu.width, 0.5);
        destroyMenu(menu);
    }

    // Every slider style at the popup's own width, and at a very narrow one.
    function readoutPopupRows() {
        const rows = [];
        for (const style of ["rounded", "square", "filled"]) {
            rows.push({
                tag: style,
                style: style,
                popupWidth: 0
            });
            rows.push({
                tag: style + "-narrow",
                style: style,
                popupWidth: 120
            });
        }
        return rows;
    }

    function test_volume_readout_column_holds_the_track_end_at_every_value_data() {
        return readoutPopupRows();
    }

    function test_volume_readout_column_holds_the_track_end_at_every_value(data) {
        const properties = {
            available: true,
            volume: 0.4,
            animationsEnabled: false,
            sliderStyle: data.style
        };
        if (data.popupWidth > 0)
            properties.width = data.popupWidth;
        const menu = createMenu(properties);
        verify(waitForRendering(menu));
        const slider = childNamed(menu, "volumeSlider");
        const label = childNamed(menu, "volumeLabel");
        const drawn = [];
        for (const entry of [["5%", 0.05], ["50%", 0.5], ["100%", 1.0]]) {
            menu.volume = entry[1];
            verify(waitForRendering(menu));
            compare(label.text, entry[0]);
            drawn.push(readoutGeometry(menu, slider, label));
        }
        verifyReadoutColumn(label, drawn);
        verify(slider.width > slider.thumbWidth, "the column leaves the slider room for its thumb");
        const last = drawn[drawn.length - 1];
        menu.available = false;
        verify(waitForRendering(menu));
        verify(!childNamed(menu, "audioVolumeControls").visible);
        fuzzyCompare(slider.width, last.sliderWidth, 0.01, "hiding an unavailable row does not recompute its reserved track width");
        fuzzyCompare(slider.mapToItem(menu, slider.width, 0).x, last.sliderEnd, 0.01, "hiding an unavailable row does not move its track end");
        destroyMenu(menu);
    }

    function test_stream_readout_columns_hold_every_row_track_end_at_every_value_data() {
        return readoutPopupRows();
    }

    function test_stream_readout_columns_hold_every_row_track_end_at_every_value(data) {
        const player = createTemporaryObject(liveNodeComponent, fixture);
        const full = createTemporaryObject(liveNodeComponent, fixture);
        full.audio.volume = 1.0;
        const properties = {
            available: true,
            animationsEnabled: false,
            advancedExpanded: true,
            sliderStyle: data.style,
            streamRows: [
                {
                    id: 1,
                    label: "Player",
                    node: player
                },
                {
                    id: 2,
                    label: "Browser",
                    node: full
                }
            ]
        };
        if (data.popupWidth > 0)
            properties.width = data.popupWidth;
        const menu = createMenu(properties);
        tryVerify(() => childNamed(menu, "stream-volume-label-1") !== null && childNamed(menu, "stream-volume-label-2") !== null);
        verify(waitForRendering(menu));
        const slider = childNamed(menu, "stream-volume-1");
        const label = childNamed(menu, "stream-volume-label-1");
        const otherSlider = childNamed(menu, "stream-volume-2");
        const otherLabel = childNamed(menu, "stream-volume-label-2");
        const drawn = [];
        for (const entry of [["5%", 0.05], ["50%", 0.5], ["100%", 1.0], [testCase.unavailableReadout, null]]) {
            player.ready = entry[1] !== null;
            if (entry[1] !== null)
                player.audio.volume = entry[1];
            verify(waitForRendering(menu));
            compare(label.text, entry[0]);
            compare(otherLabel.text, "100%");
            drawn.push(readoutGeometry(menu, slider, label));
            // The row below, which stays at 100%, ends its track and starts its readout at the same x.
            drawn.push(readoutGeometry(menu, otherSlider, otherLabel));
        }
        verifyReadoutColumn(label, drawn);
        verify(slider.width > slider.thumbWidth, "the column leaves the slider room for its thumb");
        destroyMenu(menu);
    }

    function test_advanced_stream_updates_requests_removal_and_bounded_list() {
        const rows = [];
        for (let id = 1; id <= 12; id++)
            rows.push({
                id: id,
                label: "App " + id,
                node: {ready: true, audio: {volume: 0.5, muted: false}}
            });
        const menu = createMenu({
            streamRows: rows
        });
        verify(childNamed(menu, "audioOverflow").visible);
        childNamed(menu, "advancedButton").click();
        tryVerify(() => childNamed(menu, "stream-volume-1") !== null);
        const list = childNamed(menu, "applicationList");
        compare(list.height, 144);
        const slider = childNamed(menu, "stream-volume-1");
        streamSpy.clear();
        slider.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(streamSpy.count, 1);
        compare(streamSpy.signalArguments[0][0], 1);
        fuzzyCompare(streamSpy.signalArguments[0][1], 0.51, 0.001);
        streamSpy.clear();
        menu.streamRows = [
            {
                id: 1,
                label: "Updated",
                node: {ready: true, audio: {volume: 0.75, muted: true}}
            }
        ];
        tryVerify(() => childNamed(menu, "stream-volume-1") !== null && childNamed(menu, "stream-volume-1").value === 0.75);
        compare(streamSpy.count, 0);
        menu.streamRows = [];
        tryCompare(list, "count", 0);
        compare(list.visible, false);
        mixerSpy.clear();
        childNamed(menu, "mixerButton").click();
        compare(mixerSpy.count, 1);
        menu.reset();
        verify(!menu.advancedExpanded);
        verify(menu.activeFocus);
        destroyMenu(menu);
    }

    function test_stream_feedback_preserves_slider_focus_and_drag_data() {
        return [{tag: "square", style: "square"}, {tag: "filled", style: "filled"}, {tag: "rounded", style: "rounded"}];
    }

    function test_stream_feedback_preserves_slider_focus_and_drag(data) {
        const backend = createTemporaryObject(feedbackComponent, fixture);
        backend.menu.sliderStyle = data.style;
        tryVerify(() => childNamed(backend.menu, "stream-volume-7") !== null);
        const slider = childNamed(backend.menu, "stream-volume-7");
        verify(waitForRendering(backend));
        slider.forceActiveFocus();
        keyClick(Qt.Key_Right);
        tryCompare(backend, "writes", 1);
        fuzzyCompare(backend.node.audio.volume, 0.41, 0.001);
        // Allow model/delegate updates to settle, including deferred deletion.
        wait(30);
        compare(childNamed(backend.menu, "stream-volume-7"), slider);
        verify(slider.activeFocus);
        keyClick(Qt.Key_Right);
        compare(backend.writes, 2);
        fuzzyCompare(backend.node.audio.volume, 0.42, 0.001);

        backend.node.audio.volume = 0.6;
        backend.node.audio.muted = true;
        wait(30);
        compare(childNamed(backend.menu, "stream-volume-7"), slider);
        fuzzyCompare(slider.value, 0.6, 0.001);
        verify(slider.muted);
        verify(slider.activeFocus);
        compare(backend.writes, 2, "external feedback must not emit requests");

        const y = slider.height / 2;
        const x = slider.leftPadding + slider.thumbWidth / 2 + slider.position * (slider.availableWidth - slider.thumbWidth);
        mousePress(slider, x, y, Qt.LeftButton);
        mouseMove(slider, slider.width * 0.75, y, 20);
        wait(30);
        compare(childNamed(backend.menu, "stream-volume-7"), slider);
        verify(slider.pressed);
        verify(backend.writes > 2);
        const volume = backend.node.audio.volume;
        const writes = backend.writes;
        mouseMove(slider, slider.width * 0.9, y, 20);
        wait(30);
        compare(childNamed(backend.menu, "stream-volume-7"), slider);
        verify(slider.pressed);
        verify(backend.node.audio.volume > volume);
        verify(backend.writes > writes);
        mouseRelease(slider, slider.width * 0.9, y, Qt.LeftButton);
        verify(!slider.pressed);
        compare(backend.menu.streamError, "");
    }

    function test_unavailable_forms_hide_only_their_dependent_controls() {
        for (const microphone of [false, true]) {
            const unavailable = createMenu({
                available: false,
                microphone: microphone,
                volume: 0.4,
                devices: []
            });
            const header = childNamed(unavailable, "popupHeader");
            compare(header.subtitle, "Unavailable");
            verify(!childNamed(unavailable, "audioDeviceControls").visible);
            verify(!childNamed(unavailable, "audioVolumeControls").visible);
            verify(!childNamed(unavailable, "advancedButton").parent.parent.visible);
            destroyMenu(unavailable);

            const noDefault = createMenu({
                available: false,
                microphone: microphone,
                hasDefaultDevice: false,
                devices: ordinaryDevices(),
                streamRows: [{id: 1, label: "Player", node: {ready: true, audio: {volume: 0.5, muted: false}}}]
            });
            const selector = audioSelector(noDefault);
            verify(selector !== null);
            compare(childNamed(noDefault, "popupHeader").subtitle, "");
            compare(selector.valueLabel.text, "None");
            verify(!childNamed(noDefault, "audioVolumeControls").visible);
            verify(childNamed(noDefault, "advancedButton").visible);
            destroyMenu(noDefault);
        }

        const overrange = createMenu({
            available: true,
            volume: 1.25
        });
        volumeSpy.clear();
        compare(childNamed(overrange, "volumeLabel").text, "125%");
        compare(childNamed(overrange, "volumeSlider").value, 1);
        compare(volumeSpy.count, 0, "initial display must not clamp the backend value");
        destroyMenu(overrange);
    }

    function test_advanced_collapse_reopen_preserves_live_slider_and_focus() {
        const backend = createTemporaryObject(feedbackComponent, fixture);
        const menu = backend.menu;
        const reveal = childNamed(menu, "advancedReveal");
        const button = childNamed(menu, "advancedButton");
        tryVerify(() => childNamed(menu, "stream-volume-7") !== null);
        verify(waitForRendering(menu));
        tryCompare(reveal, "animating", false);
        const slider = childNamed(menu, "stream-volume-7");
        slider.forceActiveFocus(Qt.TabFocusReason);
        menu.advancedExpanded = false;
        verify(button.activeFocus);
        verify(!slider.enabled);
        backend.node.audio.volume = 0.7;
        compare(childNamed(menu, "stream-volume-7"), slider);
        compare(slider.value, 0.7);
        compare(backend.writes, 0);
        menu.advancedExpanded = true;
        tryCompare(reveal, "animating", false);
        compare(childNamed(menu, "stream-volume-7"), slider);
        verify(button.activeFocus, "reopen must not restore hidden slider focus");
        verify(slider.enabled);
        slider.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Right);
        compare(backend.writes, 1);
        menu.reset();
        verify(menu.activeFocus);
        tryCompare(reveal, "height", 0);
        verify(!slider.visible);
    }

    function test_device_reveal_late_model_changes_keep_viewport_bounded() {
        const menu = createTemporaryObject(menuComponent, fixture, {
            devices: [{id: 1, name: "One", selected: true}]
        });
        const popup = menu.deviceDropdown;
        const button = childNamed(menu, "deviceButton");
        const list = childNamed(menu, "deviceList");
        verify(waitForRendering(menu));
        verify(!popup.visible);
        const baseHeight = menu.implicitHeight;
        const buttonY = button.y;
        menu.devicesExpanded = true;
        tryCompare(popup, "height", 52);
        compare(button.y, buttonY);
        compare(button.opacity, 1);
        compare(menu.implicitHeight, baseHeight);
        menu.devices = Array.from({length: 20}, (_, id) => ({id: id, name: "Device " + id, selected: false}));
        tryCompare(list, "count", 20);
        const peek = Style.popupChoiceVisibleRows * Style.popupChoiceRowHeight;
        tryCompare(popup, "height", peek + 2 * Style.compactSpacing);
        compare(list.height, peek);
        compare(menu.implicitHeight, baseHeight);
        verify(list.contentHeight > list.height);
        menu.devices = [{id: 1, name: "One", selected: true}];
        tryCompare(list, "count", 1);
        tryCompare(popup, "height", 52);
        menu.devicesExpanded = false;
        verify(!popup.visible);
        compare(menu.implicitHeight, baseHeight);
    }

    function test_device_list_overflow_peeks_half_a_row_and_draws_no_ramp() {
        const menu = createTemporaryObject(menuComponent, fixture, {
            animationsEnabled: false,
            devices: Array.from({length: 6}, (_, id) => ({id: id, name: "Device " + id, selected: id === 0}))
        });
        const list = childNamed(menu, "deviceList");
        verify(waitForRendering(menu));
        menu.devicesExpanded = true;
        tryCompare(list, "count", 6);
        tryVerify(() => list.itemAtIndex(3) !== null);
        const fourth = list.itemAtIndex(3);
        compare(list.height, Style.popupChoiceVisibleRows * Style.popupChoiceRowHeight);
        compare(list.height - fourth.y, fourth.height / 2);
        verify(list.contentHeight > list.height);
        for (const position of [0, 0.5, 1]) {
            list.contentY = (list.contentHeight - list.height) * position;
            verify(waitForRendering(list));
            compare(list.layer.enabled, false);
            compare(findChild(list.parent, "popupEdgeFadeEffect"), null);
        }
    }

    function test_application_list_overflow_fades_bottom_edge() {
        const menu = createMenu({
            animationsEnabled: false,
            streamRows: Array.from({length: 3}, (_, id) => ({
                        id: id,
                        label: "Application " + id,
                        node: {ready: true, audio: {volume: 0.5, muted: false}}
                    }))
        });
        const list = childNamed(menu, "applicationList");
        verify(list.contentHeight > list.height);
        if (list.GraphicsInfo.api === GraphicsInfo.Software) {
            skip("Popup edge fade rendering requires the shader backend");
            destroyMenu(menu);
            return;
        }
        const fade = findChild(menu, "popupEdgeFadeEffect");
        verify(fade !== null);
        verify(list.layer.enabled);
        verify(!fade.fadeTop);
        verify(fade.fadeBottom);
        destroyMenu(menu);
    }
}
