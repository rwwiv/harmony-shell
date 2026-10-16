pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components" as Components
import "../components/PopupPalette.js" as Palette

TestCase {
    id: testCase
    name: "CornerIndicators"
    visible: true
    when: windowShown
    width: 400
    height: 100
    QtObject {
        id: recorder
        property var active: false
        property bool indicatorVisible: false
        property string errorText: ""
        property int stops: 0
        function stop() {
            stops++;
        }
    }
    Component {
        id: batteryFixture
        Item {
            width: 400
            height: 38
            property alias battery: battery
            property int batteryClicks: 0
            BatteryButton {
                id: battery
                x: 300
                anchors.verticalCenter: parent.verticalCenter
                centerPitch: 38
                animationsEnabled: false
                snapshot: ({
                        ready: true,
                        present: true,
                        percentage: 1,
                        state: "Discharging",
                        onBattery: true
                    })
                pointerRightInset: indicators.recordingVisible ? Math.max(0, width - visibleContentRight - 2) : 0
                onPopupRequested: parent.batteryClicks++
            }
            CornerIndicators {
                id: indicators
                controller: recorder
                anchors.right: parent.right
                anchors.rightMargin: Math.max(2, Math.min(reservationInset + 2 - width / 2, parent.width - (battery.x + battery.visibleContentRight + 2) - width))
                anchors.verticalCenter: parent.verticalCenter
                hitLeft: battery.x + battery.visibleContentRight + 2 - x
                rightHitWidth: anchors.rightMargin
                barHeight: parent.height
                dndEnabled: true
                inhibited: true
            }
        }
    }
    SignalSpy {
        id: capture
        signalName: "captureRequested"
    }
    TextMetrics {
        id: labelMetrics
        renderType: Text.NativeRendering
    }
    Component {
        id: fixture
        Rectangle {
            width: 400
            height: 38
            color: "#1c1917"
            property alias indicators: indicators
            property int batteryClicks: 0
            MouseArea {
                width: recorder.indicatorVisible ? 378 : 387
                height: parent.height
                onClicked: parent.batteryClicks++
            }
            CornerIndicators {
                id: indicators
                controller: recorder
                anchors.right: parent.right
                anchors.rightMargin: Math.max(2, Math.min(reservationInset + 2 - width / 2, parent.width - 378 - width))
                anchors.verticalCenter: parent.verticalCenter
                anyPopupOpen: true
                rightHitWidth: anchors.rightMargin
                hitLeft: 378 - x
                barHeight: parent.height
            }
        }
    }
    function init() {
        Components.PopupStyle.roundedCorners = false;
        recorder.active = false;
        recorder.indicatorVisible = false;
        recorder.errorText = "";
        recorder.stops = 0;
        capture.clear();
    }
    function cleanup() {
        Components.PopupStyle.roundedCorners = true;
        Components.PopupStyle.palette = Palette.defaults();
    }
    function test_recording_dot_follows_attention_palette_without_geometry_change() {
        const bar = createTemporaryObject(fixture, testCase);
        recorder.active = recorder.indicatorVisible = true;
        bar.indicators.dndEnabled = bar.indicators.inhibited = true;
        const dot = findChild(bar, "panelRecordingIndicator");
        compare(dot.color, Components.PopupStyle.attention);
        const center = dot.mapToItem(bar, 2.5, 2.5);
        const bounds = Qt.rect(bar.indicators.x, bar.indicators.y, bar.indicators.width, bar.indicators.height);
        const palette = JSON.parse(JSON.stringify(Palette.defaults()));
        palette.attention.color = "#6099C0";
        Components.PopupStyle.palette = palette;
        const updated = findChild(bar, "panelRecordingIndicator");
        compare(updated.color, Components.PopupStyle.attention);
        compare(updated.color, Qt.color("#6099C0"));
        compare(updated.mapToItem(bar, 2.5, 2.5), center);
        compare(Qt.rect(bar.indicators.x, bar.indicators.y, bar.indicators.width, bar.indicators.height), bounds);
        compare(findChild(bar, "panelDndIndicator").color, Qt.color("#B28FE8"));
        compare(findChild(bar, "panelAwakeIndicator").color, Qt.color("#95BE6A"));
        verify(waitForRendering(bar));
        compare(grabImage(bar).pixel(Math.floor(center.x), Math.floor(center.y)), "#6099c0");
    }
    function test_combinations_data() {
        const rows = [];
        for (const recording of [false, true])
            for (const dnd of [false, true])
                for (const awake of [false, true])
                    rows.push({
                        tag: `${recording}-${dnd}-${awake}`,
                        recording,
                        dnd,
                        awake
                    });
        return rows;
    }
    function test_combinations(data) {
        const bar = createTemporaryObject(fixture, testCase);
        const stack = bar.indicators;
        recorder.active = recorder.indicatorVisible = data.recording;
        stack.dndEnabled = data.dnd;
        stack.inhibited = data.awake;
        const record = findChild(stack, "panelRecording");
        const dnd = findChild(stack, "panelDndIndicator");
        const awake = findChild(stack, "panelAwakeIndicator");
        compare(record.visible, data.recording);
        compare(dnd !== null, data.dnd);
        compare(awake !== null, data.awake);
        compare(stack.count, Number(data.recording) + Number(data.dnd) + Number(data.awake));
        verify(stack.y >= 0 && stack.y + stack.height <= bar.height);
        compare(stack.width, 14);
        compare(stack.height, stack.count ? 14 : 0);
        compare(stack.x, 379);
        compare(stack.x + stack.width / 2, bar.width - 14, "original right-anchored center");
        wait(20);
        bar.Window.window.update();
        verify(waitForRendering(bar));
        const image = grabImage(bar);
        compare(image.width, bar.width, "capture covers the complete indicator fixture");
        compare(image.height, bar.height);
        const active = [findChild(stack, "panelRecordingIndicator"), dnd, awake].filter(item => item !== null);
        for (let index = 0; index < active.length; index++) {
            const item = active[index];
            const dot = item;
            compare(dot.width, 5);
            compare(dot.height, 5);
            compare(dot.radius, 2.5);
            const center = dot.mapToItem(bar, 2.5, 2.5);
            const positions = active.length === 1 ? [[4.5, 4.5]] : active.length === 2 ? [[4.5, 1], [4.5, 8]] : [[4.5, 1], [1, 8], [8, 8]];
            compare(center.x, stack.x + positions[index][0] + 2.5);
            compare(center.y, stack.y + positions[index][1] + 2.5);
            compare(dot.color.a, 1);
            compare(image.pixel(Math.floor(center.x), Math.floor(center.y)), item === dnd ? "#b28fe8" : item === awake ? "#95be6a" : "#f07083");
            mouseClick(bar, center.x, center.y);
            compare(recorder.stops, data.recording ? index + 1 : 0);
        }
        if (data.recording) {
            record.forceActiveFocus();
            keyClick(Qt.Key_Space);
            keyClick(Qt.Key_Return);
            compare(recorder.stops, active.length + 2);
        }
        mouseClick(bar, 399, 1);
        compare(recorder.stops, data.recording ? active.length + 3 : 0);
    }
    function test_unknown_states_and_recording_error() {
        const bar = createTemporaryObject(fixture, testCase);
        const stack = bar.indicators;
        capture.target = stack;
        for (const unknown of [null, undefined, "true", 1]) {
            stack.dndEnabled = stack.inhibited = unknown;
            compare(stack.count, 0);
        }
        recorder.active = null;
        recorder.indicatorVisible = true;
        recorder.errorText = "Recording status unavailable";
        compare(stack.count, 1);
        const record = findChild(stack, "panelRecording");
        compare(record.Accessible.name, "Recording status unknown");
        compare(record.Accessible.description, "Opens Capture");
        mouseClick(stack, 2, 2);
        compare(capture.count, 1);
        record.forceActiveFocus();
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Return);
        compare(capture.count, 3);
        record.Accessible.pressAction();
        compare(capture.count, 4);
        compare(recorder.stops, 0);
        recorder.active = true;
        recorder.errorText = "";
        compare(record.Accessible.name, "Stop screen recording");
        compare(record.Accessible.description, "Screen recording active. Stop recording");
        recorder.errorText = "Stop failed";
        compare(record.Accessible.description, "Stop failed");
        recorder.indicatorVisible = false;
        compare(stack.height, 0);
    }
    function test_recording_unknown_ring_keeps_dot_footprint_and_clears_when_idle() {
        const bar = createTemporaryObject(fixture, testCase);
        recorder.active = null;
        recorder.indicatorVisible = true;
        const dot = findChild(bar, "panelRecordingIndicator");
        compare(dot.width, 5);
        compare(dot.height, 5);
        compare(dot.radius, 2.5);
        compare(dot.color.a, 0);
        compare(dot.border.width, 1.5);
        compare(dot.border.color, Components.PopupStyle.attention);
        const center = dot.mapToItem(bar, 2.5, 2.5);
        const edge = dot.mapToItem(bar, 0.5, 2.5);
        verify(waitForRendering(bar));
        const unknown = grabImage(bar);
        const centerRed = image => {
            let total = 0;
            for (const x of [Math.floor(center.x) - 1, Math.floor(center.x)])
                for (const y of [Math.floor(center.y) - 1, Math.floor(center.y)])
                    total += image.red(x, y);
            return total / 4;
        };
        const avg = centerRed(unknown);
        const edgeX = Math.floor(edge.x);
        const edgeY = Math.floor(edge.y);
        const attention = Components.PopupStyle.attention;
        verify(Math.abs(unknown.red(edgeX, edgeY) - Math.round(attention.r * 255)) <= 8);
        verify(Math.abs(unknown.green(edgeX, edgeY) - Math.round(attention.g * 255)) <= 8);
        verify(Math.abs(unknown.blue(edgeX, edgeY) - Math.round(attention.b * 255)) <= 8);
        recorder.active = true;
        const filled = findChild(bar, "panelRecordingIndicator");
        compare(filled.mapToItem(bar, 2.5, 2.5), center);
        compare(filled.border.width, 0);
        compare(filled.color, Components.PopupStyle.attention);
        bar.Window.window.update();
        verify(waitForRendering(bar));
        const confirmed = grabImage(bar);
        const filledRed = centerRed(confirmed);
        compare(filledRed, 240);
        verify(avg <= 0.75 * filledRed, "unknown centre stays hollow relative to confirmed fill");
        compare(confirmed.pixel(Math.floor(center.x), Math.floor(center.y)), "#f07083");
        recorder.active = false;
        recorder.indicatorVisible = false;
        compare(findChild(bar, "panelRecordingIndicator"), null);
        compare(bar.indicators.count, 0);
    }
    function test_four_positions_are_square_without_fourth_service() {
        const bar = createTemporaryObject(fixture, testCase);
        const expected = [[1, 1], [8, 1], [1, 8], [8, 8]];
        for (let i = 0; i < 4; i++) {
            const point = bar.indicators.dotPosition(4, i);
            compare(point.x, expected[i][0]);
            compare(point.y, expected[i][1]);
        }
        compare(bar.indicators.activeIndicators.length, 0);
    }
    function test_corner_style_does_not_change_circles() {
        const bar = createTemporaryObject(fixture, testCase);
        recorder.active = recorder.indicatorVisible = true;
        bar.indicators.dndEnabled = bar.indicators.inhibited = true;
        verify(waitForRendering(bar));
        const square = grabImage(bar);
        Components.PopupStyle.roundedCorners = true;
        bar.Window.window.update();
        verify(waitForRendering(bar));
        const rounded = grabImage(bar);
        verify(square.equals(rounded));
    }
    function test_shadows_leave_opaque_fill_and_geometry_unchanged() {
        const bar = createTemporaryObject(fixture, testCase);
        bar.color = "white";
        recorder.active = recorder.indicatorVisible = true;
        bar.indicators.dndEnabled = bar.indicators.inhibited = true;
        verify(waitForRendering(bar));
        const shaded = grabImage(bar);
        const names = ["panelRecordingIndicator", "panelDndIndicator", "panelAwakeIndicator"];
        const centers = names.map(name => findChild(bar, name).mapToItem(bar, 2.5, 2.5));
        for (const name of names)
            findChild(bar, name + "Shadow").visible = false;
        bar.Window.window.update();
        verify(waitForRendering(bar));
        const plain = grabImage(bar);
        for (let i = 0; i < names.length; i++) {
            const dot = findChild(bar, names[i]);
            const center = dot.mapToItem(bar, 2.5, 2.5);
            compare(center, centers[i]);
            compare(dot.color.a, 1);
            compare(dot.opacity, 1);
            compare(shaded.pixel(Math.floor(center.x), Math.floor(center.y)), plain.pixel(Math.floor(center.x), Math.floor(center.y)));
            const below = dot.mapToItem(bar, 2.5, 6);
            verify(shaded.red(Math.floor(below.x), Math.floor(below.y)) < plain.red(Math.floor(below.x), Math.floor(below.y)), "shadow extends beneath " + names[i]);
        }
    }
    function test_full_target_owns_padding_without_battery_overlap() {
        const bar = createTemporaryObject(fixture, testCase);
        recorder.active = recorder.indicatorVisible = true;
        bar.indicators.dndEnabled = bar.indicators.inhibited = true;
        const record = findChild(bar, "panelRecording");
        const origin = record.mapToItem(bar, 0, 0);
        compare(origin.x, 378);
        compare(origin.y, 0);
        compare(record.width, 22);
        compare(record.height, 38);
        // Every pixel after content + 2, including passive dots and gaps.
        for (let x = 378; x < 400; x++)
            for (let y = 0; y < bar.height; y++)
                mouseClick(bar, x, y);
        compare(recorder.stops, 22 * bar.height);
        compare(bar.batteryClicks, 0);
        recorder.stops = 0;
        // The pixel immediately before the split still belongs to Battery.
        let expected = 0;
        for (let x = 375; x < 378; x++)
            for (let y = 0; y < bar.height; y++) {
                mouseClick(bar, x, y);
                expected++;
            }
        compare(bar.batteryClicks, expected);
        compare(recorder.stops, 0);
        mousePress(bar, 399, 1);
        compare(recorder.stops, 0);
        recorder.active = null;
        mouseRelease(bar, 399, 1);
        compare(recorder.stops, 0);
        mousePress(bar, 399, 1);
        recorder.active = false;
        mouseRelease(bar, 399, 1);
        compare(recorder.stops, 0);
        recorder.active = true;
        mouseClick(bar, 399, 1, Qt.RightButton);
        compare(recorder.stops, 0);
        recorder.indicatorVisible = false;
        mouseClick(bar, 399, 1);
        compare(recorder.stops, 0);
        mouseClick(bar, 380, 19);
        compare(bar.batteryClicks, expected + 1);
    }
    function test_actual_percentage_boundary_data() {
        return [
            {
                tag: "custom-pitch",
                profile: "ripple",
                pitch: 38
            },
            {
                tag: "custom-optical",
                profile: "ripple",
                pitch: 0
            },
            {
                tag: "waybar-pitch",
                profile: "waybar",
                pitch: 38
            },
            {
                tag: "waybar-optical",
                profile: "waybar",
                pitch: 0
            }
        ];
    }
    function test_battery_error_target_covers_cluster_without_stealing_error_label() {
        const bar = createTemporaryObject(batteryFixture, testCase);
        bar.battery.errorText = "Battery action failed";
        recorder.active = recorder.indicatorVisible = true;
        const record = findChild(bar, "panelRecording");
        const boundary = record.mapToItem(bar, 0, 0).x;
        verify(boundary < 384, "all circle paint stays inside recording target");
        mouseClick(bar, boundary - 1, 19);
        compare(bar.batteryClicks, 1);
        compare(recorder.stops, 0);
        let expected = 0;
        for (let x = Math.ceil(boundary); x < bar.width; x++)
            for (let y = 0; y < bar.height; y++) {
                mouseClick(bar, x, y);
                expected++;
            }
        compare(recorder.stops, expected);
        compare(bar.batteryClicks, 1);
    }
    function test_actual_percentage_boundary(data) {
        const bar = createTemporaryObject(batteryFixture, testCase);
        bar.battery.iconProfile = data.profile;
        bar.battery.centerPitch = data.pitch;
        recorder.active = recorder.indicatorVisible = true;
        const label = findChild(bar, "batteryPercentage");
        const record = findChild(bar, "panelRecording");
        const originalWidth = bar.battery.width;
        const originalLabelX = label.mapToItem(bar, 0, 0).x;
        for (const percentage of [1, 0.5, 0.09, null]) {
            bar.battery.snapshot = {
                ready: true,
                present: true,
                percentage,
                state: "Discharging",
                onBattery: true
            };
            labelMetrics.font = label.font;
            labelMetrics.text = label.text;
            const boundary = label.mapToItem(bar, labelMetrics.tightBoundingRect.x + labelMetrics.tightBoundingRect.width, 0).x + 2;
            const origin = record.mapToItem(bar, 0, 0);
            compare(origin.x, boundary);
            compare(origin.y, 0);
            compare(origin.x + record.width, bar.width);
            compare(record.height, 38);
            compare(bar.battery.width, originalWidth);
            compare(label.mapToItem(bar, 0, 0).x, originalLabelX);
            recorder.stops = bar.batteryClicks = 0;
            mouseClick(bar, boundary - 1, 19);
            compare(bar.batteryClicks, 1);
            compare(recorder.stops, 0);
            let expected = 0;
            for (let x = Math.ceil(boundary); x < bar.width; x++)
                for (let y = 0; y < bar.height; y++) {
                    mouseClick(bar, x, y);
                    expected++;
                }
            compare(recorder.stops, expected);
            compare(bar.batteryClicks, 1);
        }
    }
}
