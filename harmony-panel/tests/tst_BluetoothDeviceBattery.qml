pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"
import "../components/PanelStyle.js" as Style

TestCase {
    id: suite
    name: "BluetoothDeviceBattery"
    when: windowShown
    visible: true
    width: 760
    height: 1000
    property var fixture
    property var panel
    property var backend
    Component {
        id: fixtureComponent
        BluetoothPanelFixture {}
    }
    Component {
        id: iconComponent
        BatteryIcon {
            width: 16
            height: 18
            available: true
            iconProfile: "waybar"
        }
    }
    Component {
        id: buttonComponent
        BluetoothButton {}
    }
    function init() {
        fixture = createTemporaryObject(fixtureComponent, suite);
        panel = fixture.panel;
        backend = fixture.backend;
        panel.reset();
        mouseMove(suite, width - 1, height - 1);
    }
    function cleanup() {
        panel.closed();
    }
    function child(name, parent = panel) {
        const item = findChild(parent, name);
        verify(item !== null, name);
        return item;
    }
    function update(values) {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(item => item.path === "/device/headphones" ? Object.assign({}, item, values) : item)
        });
    }
    function percentText(item) {
        let result = item.visible && typeof item.text === "string" && item.text.includes("%") ? 1 : 0;
        for (const child of item.children || [])
            result += percentText(child);
        return result;
    }
    function test_levels_use_one_quiet_outline_and_fill_without_badges_data() {
        return [0, 1, 20, 50, 74, 100].map(level => ({
                    tag: String(level),
                    level: level
                }));
    }
    function test_levels_use_one_quiet_outline_and_fill_without_badges(data) {
        update({
            battery: data.level
        });
        const glyph = child("bluetoothBattery-/device/headphones");
        const row = child("wirelessListRow-/device/headphones");
        const prefix = child("bluetoothConnectedPrefix-/device/headphones");
        verify(glyph.visible && glyph.available);
        compare(glyph.width, 19.5);
        compare(glyph.height, 13.5);
        compare(glyph.percentage, data.level);
        compare(glyph.color, PopupStyle.secondary);
        compare(glyph.fillColor, PopupStyle.secondary);
        compare(child("batteryOutline", glyph).border.color, prefix.color);
        compare(child("batteryFill", glyph).color, prefix.color);
        fuzzyCompare(child("batteryFill", glyph).width, 12 * data.level / 100, 0.001);
        verify(!glyph.charging && !glyph.holding && !glyph.showBadge);
        verify(!child("batteryCharging", glyph).visible);
        verify(!child("batteryPlug", glyph).visible);
        compare(prefix.text, "Connected · ");
        compare(row.Accessible.description, "Connected, battery " + data.level + "%");
        compare(row.command.Accessible.description, row.Accessible.description);
        compare(percentText(panel), 0);
        const outline = child("batteryOutline", glyph);
        const top = outline.mapToItem(panel, 0, 0);
        const bottom = outline.mapToItem(panel, outline.width, outline.height);
        fuzzyCompare(bottom.x - top.x, 13.5, 0.001);
        fuzzyCompare(bottom.y - top.y, 9, 0.001);
        fuzzyCompare(bottom.y, prefix.mapToItem(panel, 0, prefix.baselineOffset).y, 0.001);
        compare(outline.border.width * 0.75, 1.125);
    }
    function test_absence_and_level_updates_keep_lane_and_name_geometry() {
        const row = child("wirelessListRow-/device/headphones");
        const command = row.command;
        const point = command.mapToItem(panel, 0, 0);
        const name = child("wirelessNameLabel-/device/headphones");
        const namePoint = name.mapToItem(panel, 0, 0);
        compare(child("bluetoothConnectedPrefix-/device/headphones").text, "Connected");
        verify(!child("bluetoothBattery-/device/headphones").visible);
        for (const level of [0, 74, 100, null]) {
            update({
                battery: level
            });
            wait(0);
            compare(command.mapToItem(panel, 0, 0), point);
            compare(name.mapToItem(panel, 0, 0), namePoint);
            compare(child("wirelessCard-/device/headphones").height, 44);
        }
        compare(child("bluetoothConnectedPrefix-/device/headphones").text, "Connected");
        verify(!child("bluetoothBattery-/device/headphones").visible);
        compare(row.Accessible.description, "Connected");
    }
    function test_failures_keep_connected_battery_and_gain_the_separate_error_line() {
        update({
            battery: 74
        });
        const glyph = child("bluetoothBattery-/device/headphones");
        const command = child("bluetoothPrimary-/device/headphones");
        const before = command.mapToItem(panel, 0, 0);
        panel.actions.request("disconnect", "/device/headphones", null);
        backend.errorText = "Backend outcome";
        backend.ack();
        compare(child("bluetoothRowError-/device/headphones").text, "Could not disconnect.");
        verify(child("wirelessListRow-/device/headphones").Accessible.description.includes("Could not disconnect."));
        verify(glyph.visible);
        compare(child("bluetoothConnectedPrefix-/device/headphones").text, "Connected · ");
        compare(command.mapToItem(panel, 0, 0), before);
        compare(percentText(panel), 0);
    }
    function test_collision_tail_follows_the_glyph_and_full_address_is_accessible() {
        const first = Object.assign({}, backend.snapshot.entries[0], {
            name: "Studio headphones",
            address: "11:22:33:44:7F:AA",
            battery: 74
        });
        const second = Object.assign({}, first, {
            path: "/device/second",
            address: "22:22:33:44:7F:BB"
        });
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: [first, second]
        });
        wait(20);
        const glyph = child("bluetoothBattery-/device/headphones");
        const tail = child("bluetoothConnectedTail-/device/headphones");
        compare(tail.text, " · …7F:AA");
        verify(tail.mapToItem(panel, 0, 0).x >= glyph.mapToItem(panel, glyph.width, 0).x);
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: [first, Object.assign({}, second, {
                    address: "22:22:33:44:7F:AA"
                })]
        });
        compare(tail.text, " · 11:22:33:44:7F:AA");
        compare(child("wirelessListRow-/device/headphones").Accessible.description, "Connected, battery 74%, 11:22:33:44:7F:AA");
        verify(tail.elide === Text.ElideRight);
    }
    function test_observer_readings_use_the_same_glyph_without_mutating_bar_status() {
        backend.ready = false;
        const glyph = child("bluetoothReadingBattery-Observer headphones");
        const row = child("bluetoothReading-Observer headphones");
        verify(glyph.visible);
        compare(glyph.width, 19.5);
        compare(glyph.height, 13.5);
        compare(glyph.percentage, 74);
        compare(glyph.color, PopupStyle.secondary);
        compare(glyph.fillColor, PopupStyle.secondary);
        compare(row.statusText, "Connected");
        compare(row.Accessible.description, "Connected, battery 74%");
        compare(fixture.observer.devices[0].status, "Connected · 74%");
        compare(percentText(panel), 0);
        fixture.observer = Object.assign({}, fixture.observer, {
            devices: [Object.assign({}, fixture.observer.devices[0], {
                    battery: null
                })]
        });
        tryVerify(() => child("bluetoothReading-Observer headphones").Accessible.description === "Connected");
        verify(!child("bluetoothReadingBattery-Observer headphones").visible);
    }
    function test_held_connected_row_renders_before_the_confirmed_return() {
        panel.actions.showAvailable = true;
        backend.ack();
        panel.actions.request("pair", "/device/nearby", null);
        backend.phase = "connecting";
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(item => item.path === "/device/nearby" ? Object.assign({}, item, {
                    connected: true,
                    saved: true,
                    battery: 74
                }) : item)
        });
        const glyph = child("bluetoothBattery-/device/nearby");
        verify(panel.actions.showAvailable);
        verify(backend.busy);
        verify(glyph.visible);
        compare(glyph.percentage, 74);
        compare(child("wirelessCard-/device/nearby").Accessible.description, "Connected, battery 74% · Waiting: Connecting Travel keyboard");
        backend.ack();
        tryVerify(() => panel.actions.overview);
    }
    function test_font_path_scales_only_opted_in_device_glyphs_and_bar_text_stays() {
        const original = createTemporaryObject(iconComponent, suite);
        compare(original.fontScale, 1);
        compare(child("batteryGlyph", original).fontSize, 16);
        panel.iconProfile = "waybar";
        update({
            battery: 74
        });
        const glyph = child("bluetoothBattery-/device/headphones");
        compare(glyph.iconProfile, "waybar");
        compare(glyph.fontScale, 0.75);
        compare(child("batteryGlyph", glyph).fontSize, 12);
        const button = createTemporaryObject(buttonComponent, suite, {
            snapshot: {
                adapters: [
                    {
                        state: "on",
                        devices: [
                            {
                                name: "Studio headphones",
                                state: "connected",
                                batteryAvailable: true,
                                battery: 0.74
                            }
                        ]
                    }
                ]
            }
        });
        compare(button.view.summary, "Bluetooth: Studio headphones 74%");
        compare(button.Accessible.name, "Bluetooth: Studio headphones 74%");
    }
}
