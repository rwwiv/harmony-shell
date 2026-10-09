pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"
import "../components/PopupPalette.js" as PopupPalette
import "../Battery.js" as Battery

Item {
    id: fixture
    width: 400
    height: 600
    Component {
        id: menuComponent
        BatteryMenu {
            x: 16
            animationsEnabled: false
        }
    }
    Component {
        id: spyComponent
        SignalSpy {}
    }
    Component {
        id: frameComponent
        PanelPopupFrame {
            width: 360
            height: 80
            contentComponent: menuComponent
        }
    }
    TestCase {
        name: "BatteryMenu"
        when: windowShown
        function cleanup() {
            PopupStyle.palette = PopupPalette.defaults();
        }
        function test_compact_identity_and_profile_geometry_without_residual_details() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                lines: ["50% · Charging", "12.0 W · Charging", "1h until full", "60.0 Wh capacity"],
                profiles: ["balanced"],
                activeProfile: "balanced"
            });
            verify(waitForRendering(menu));
            const header = findChild(menu, "popupHeader");
            const selector = findChild(menu, "powerModeToggle");
            compare(header.titleLabel.font.pixelSize, 18);
            verify(!header.titleLabel.font.bold);
            compare(header.titleLabel.font.family, selector.font.family);
            compare(header.loadedTrailing, null);
            compare(selector.horizontalAlignment, Text.AlignLeft);
            compare(selector.height, 40);
            compare(selector.label.mapToItem(menu, 0, 0).x, 12);
            compare(findChild(menu, "batteryDetailsToggle"), null);
            compare(findChild(menu, "batteryProperties"), null);
            compare(header.title, "50% · Charging");
            compare(header.subtitle, "1h until full");
            compare(header.iconSize, 26);
            compare(findChild(menu, "powerModeLabel").text, "Power mode");
            compare(selector.text, "Balanced");
            compare(selector.width, menu.width);
            compare(menu.popupRadius, 8);
            compare(selector.background.radius, 6);
            compare(menu.profileDropdown.inputSurface.radius, 8);
            menu.cornerScale = 0;
            compare(menu.popupRadius, 0);
            compare(selector.background.radius, 0);
            compare(menu.profileDropdown.inputSurface.radius, 0);
        }
        function test_properties_are_absent_under_opaque_palette() {
            const palette = JSON.parse(JSON.stringify(PopupPalette.defaults()));
            palette.list.opacity = 1;
            palette.button.opacity = 1;
            PopupStyle.palette = palette;
            const menu = createTemporaryObject(menuComponent, fixture, {
                lines: ["50% · Charging", "12.0 W · Charging"]
            });
            mouseMove(fixture, 390, 590);
            verify(waitForRendering(menu));
            compare(findChild(menu, "batteryDetailsToggle"), null);
            compare(findChild(menu, "batteryProperties"), null);
        }
        function test_readings_update_without_requests() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                profiles: ["power-saver", "balanced", "performance"]
            });
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: menu,
                signalName: "profileRequested"
            });
            const states = [
                {
                    ready: true,
                    present: true,
                    percentage: 0.5,
                    state: "Charging"
                },
                {
                    ready: true,
                    present: true,
                    percentage: 0.4,
                    state: "Discharging"
                },
                {
                    ready: true,
                    present: true,
                    percentage: 1,
                    state: "FullyCharged",
                    onBattery: false
                },
                {
                    ready: true,
                    present: true,
                    percentage: 0.8,
                    state: "PendingCharge",
                    onBattery: false,
                    holdSnapshot: {
                        known: true,
                        holding: true
                    }
                },
                {
                    ready: false
                }
            ];
            const subtitles = ["Charging", "Discharging", "Fully charged", "Plugged (Hold)", "Battery unavailable"];
            for (let i = 0; i < states.length; i++) {
                const view = Battery.view(states[i]);
                menu.batteryState = view;
                menu.lines = view.lines;
                const header = findChild(menu, "popupHeader");
                verify(header.title.includes(subtitles[i]));
                compare(header.subtitle, "");
                compare(header.loadedIcon.charging, view.charging);
                compare(header.loadedIcon.holding, view.holding);
                compare(header.loadedIcon.available, view.available);
                compare(String(header.loadedIcon.fillColor), view.fillColor.toLowerCase());
            }
            compare(findChild(menu, "powerModeToggle").text, "—");
            menu.activeProfile = "power-saver";
            compare(findChild(menu, "powerModeToggle").text, "Power saver");
            compare(spy.count, 0);
        }
        function test_eta_is_identity_information_and_other_details_remain_available() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                lines: ["43% · Discharging", "2h 18m remaining"]
            });
            const header = findChild(menu, "popupHeader");
            compare(header.title, "43% · Discharging");
            compare(header.subtitle, "2h 18m remaining");
            compare(findChild(menu, "batteryDetailsToggle"), null);
            compare(menu.presentation.details.length, 0);
            menu.lines = ["68% · Charging", "47m until full", "18.4 W · Charging", "57.2 Wh capacity", "Vendor: preserved"];
            compare(header.title, "68% · Charging");
            compare(header.subtitle, "47m until full");
            compare(findChild(menu, "batteryDetailsToggle"), null);
            compare(menu.presentation.details.map(row => row.label), ["Power", "Capacity"]);
            compare(menu.presentation.paragraphs, ["Vendor: preserved"]);
            menu.lines = ["Battery unavailable"];
            compare(header.title, "Battery unavailable");
            compare(header.subtitle, "");
            compare(menu.presentation.estimate, "");
            compare(findChild(menu, "batteryDetailsToggle"), null);
        }
        function test_reset_preserves_compact_identity_without_details() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                lines: ["50% · Charging", "12.0 W · Charging", "Vendor: unknown: data"],
                animationsEnabled: true
            });
            compare(findChild(menu, "batteryDetails"), null);
            menu.reset();
            verify(menu.activeFocus);
        }
        function test_unavailable_profiles_have_no_error_banner() {
            const menu = createTemporaryObject(menuComponent, fixture);
            verify(!menu.profilesExpanded);
            verify(!findChild(menu, "powerModeToggle").visible);
            compare(findChild(menu, "profileStatus"), null);
        }
        function test_native_choices_are_available_without_loading_state() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                profiles: ["balanced", "performance"],
                activeProfile: "balanced"
            });
            verify(!menu.profilesExpanded);
            mouseClick(findChild(menu, "powerModeToggle"));
            tryCompare(menu.profileDropdown, "opened", true);
            verify(findChild(menu, "profileList").visible);
            verify(findChild(menu.profileDropdown.list.contentItem, "profile-balanced").selected);
            verify(findChild(menu.profileDropdown.list.contentItem, "profile-performance").enabled);
            compare(findChild(menu, "profileStatus"), null);
        }
        function test_open_rows_share_quiet_selection_and_keyboard_treatment() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                profiles: ["power-saver", "balanced", "performance"],
                activeProfile: "balanced",
                popupHost: fixture
            });
            const toggle = findChild(menu, "powerModeToggle");
            mouseClick(toggle);
            tryCompare(menu.profileDropdown, "opened", true);
            const list = findChild(menu, "profileList");
            const rows = menu.profiles.map(id => findChild(list.contentItem, "profile-" + id));
            compare(rows.map(row => row.text), ["Power saver", "Balanced", "Performance"]);
            compare(list.implicitHeight, 108);
            compare(menu.profileDropdown.topPadding, 8);
            compare(menu.profileDropdown.bottomPadding, 8);
            for (let i = 0; i < rows.length; i++) {
                const row = rows[i];
                compare(row.y, i * 36);
                compare(row.height, 36);
                verify(row.grouped);
                verify(!row.tonal);
                fuzzyCompare(row.background.color.a, i === 1 ? 1 : 0, 0.001);
                verify(row.selectionIndicator && row.selectionIndicatorTrailing);
                compare(row.selectionMarked, i === 1);
                compare(row.Accessible.checked, i === 1);
                compare(row.Accessible.name, row.text + (i === 1 ? ", active" : ""));
                const check = findChild(row, "selectionMark");
                verify(check.visible);
                compare(check.opacity, i === 1 ? 1 : 0);
                verify(check.mapToItem(row, 0, 0).x >= row.label.mapToItem(row, row.label.width, 0).x);
                compare(row.label.mapToItem(row, 0, 0).x, 12);
                compare(row.background.radius, 4);
            }
            mouseMove(rows[2], 60, 18);
            tryCompare(rows[2], "hovered", true);
            tryVerify(() => rows[2].background.color.a > 0.1);
            verify(rows[1].selectionMarked);
            verify(!rows[2].selectionMarked);
            keyClick(Qt.Key_Down);
            compare(list.currentIndex, 2);
            verify(rows[2].keyboardHighlighted, "mode=" + list.keyboardMode + " index=" + rows[2].index + " focus=" + list.activeFocus);
            fuzzyCompare(rows[2].background.color.a, 1, 0.001);
            fuzzyCompare(rows[1].background.color.a, 1, 0.001);
            mouseMove(rows[0], 60, 18);
            tryCompare(rows[2], "keyboardHighlighted", false);
            verify(rows[1].selectionMarked);
            menu.cornerScale = 0;
            for (const row of rows)
                compare(row.background.radius, 0);
            compare(menu.profileDropdown.inputSurface.radius, 0);
            const surface = menu.dropdownSurface;
            const topLeft = surface.mapToItem(fixture, 0, 0);
            verify(topLeft.x >= 0 && topLeft.y >= 0);
            verify(topLeft.x + surface.width <= fixture.width);
            verify(topLeft.y + surface.height <= fixture.height);
        }
        function test_profile_inventory_updates_and_unknown_selection_stay_read_only() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                profiles: ["power-saver", "balanced"],
                activeProfile: ""
            });
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: menu,
                signalName: "profileRequested"
            });
            menu.profilesExpanded = true;
            tryCompare(menu.profileDropdown, "opened", true);
            const list = findChild(menu, "profileList");
            compare(list.count, 2);
            compare(list.implicitHeight, 72);
            for (const id of menu.profiles)
                verify(!findChild(list.contentItem, "profile-" + id).selectionMarked);
            menu.activeProfile = "balanced";
            menu.profiles = ["power-saver", "balanced", "performance"];
            tryCompare(list, "count", 3);
            verify(findChild(list.contentItem, "profile-balanced").selectionMarked);
            compare(list.implicitHeight, 108);
            menu.profiles = ["power-saver", "balanced"];
            tryCompare(list, "count", 2);
            compare(findChild(list.contentItem, "profile-performance"), null);
            compare(spy.count, 0);
        }
        function test_selection_follows_native_property_without_layout_changes() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                profiles: ["power-saver", "balanced", "performance"],
                activeProfile: "balanced",
                lines: ["50% · Charging"]
            });
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: menu,
                signalName: "profileRequested"
            });
            mouseClick(findChild(menu, "powerModeToggle"));
            tryCompare(menu.profileDropdown, "opened", true);
            const performance = findChild(menu.profileDropdown.list.contentItem, "profile-performance");
            const balanced = findChild(menu.profileDropdown.list.contentItem, "profile-balanced");
            mouseClick(performance);
            compare(spy.count, 1);
            compare(spy.signalArguments[0][0], "performance");
            verify(balanced.selected);
            verify(!performance.selected);
            verify(!menu.profilesExpanded);
            verify(findChild(menu, "powerModeToggle").activeFocus);
            verify(!findChild(menu, "powerModeToggle").visualFocus);
            const settledHeight = menu.implicitHeight;
            const settledColor = performance.label.color;
            menu.activeProfile = "performance";
            verify(performance.selected);
            verify(!balanced.selected);
            compare(menu.implicitHeight, settledHeight);
            compare(performance.label.color, settledColor);
            compare(findChild(menu, "powerModeToggle").text, "Performance");
            verify(waitForRendering(menu));
            compare(grabImage(menu).height, Math.ceil(menu.height));
            menu.profiles = ["balanced"];
            wait(0);
            compare(findChild(menu.profileDropdown.list.contentItem, "profile-performance"), null);
        }
        function test_escape_closes_dropdown_and_reset_starts_collapsed() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                profiles: ["power-saver", "balanced"],
                activeProfile: "balanced"
            });
            const toggle = findChild(menu, "powerModeToggle");
            mouseClick(toggle);
            tryCompare(menu.profileDropdown, "opened", true);
            keyClick(Qt.Key_Escape);
            verify(!menu.profilesExpanded);
            verify(toggle.activeFocus);
            tryCompare(toggle, "visualFocus", true);
            menu.profilesExpanded = true;
            menu.reset();
            verify(!menu.profilesExpanded);
            verify(menu.activeFocus);
            menu.profilesExpanded = true;
            menu.profiles = [];
            verify(!menu.profilesExpanded);
            verify(!toggle.visible);
            compare(menu.dropdownSurface, null);
        }
        function test_frame_surface_and_scroll_close_integration() {
            const frame = createTemporaryObject(frameComponent, fixture);
            const menu = frame.menu;
            menu.x = 0;
            menu.profiles = ["power-saver", "balanced", "performance"];
            menu.lines = ["50% · Charging", "Full in 1 hour"];
            wait(200);
            compare(menu.popupHost, fixture);
            const height = frame.implicitHeight;
            menu.profilesExpanded = true;
            tryCompare(menu.profileDropdown, "opened", true);
            verify(frame.dropdownSurface !== null);
            compare(frame.dropdownSurface, menu.dropdownSurface);
            compare(frame.implicitHeight, height);
            const viewport = findChild(frame, "popupViewport");
            verify(viewport.contentHeight > viewport.height);
            viewport.contentY = 10;
            verify(!menu.profilesExpanded);
            compare(frame.dropdownSurface, null);
        }
        function test_outside_click_and_empty_model_never_request_profile() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                profiles: ["balanced"],
                activeProfile: "balanced"
            });
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: menu,
                signalName: "profileRequested"
            });
            menu.profilesExpanded = true;
            tryCompare(menu.profileDropdown, "opened", true);
            mouseClick(fixture, 390, 590);
            verify(!menu.profilesExpanded);
            menu.profilesExpanded = true;
            menu.profiles = [];
            verify(!menu.profilesExpanded);
            compare(menu.dropdownSurface, null);
            menu.profileDropdown.list.chooseCurrent();
            compare(spy.count, 0);
        }
        function test_selected_tint_and_right_check_follow_readback() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                profiles: ["balanced", "performance"],
                activeProfile: "balanced",
                animationsEnabled: true
            });
            menu.profilesExpanded = true;
            tryCompare(menu.profileDropdown, "opened", true);
            const row = findChild(menu.profileDropdown.list.contentItem, "profile-performance");
            const check = findChild(row, "selectionMark");
            tryCompare(row, "motionReady", true);
            verify(check.visible);
            compare(check.opacity, 0);
            menu.activeProfile = "performance";
            verify(row.selected);
            compare(findChild(menu, "powerModeToggle").text, "Performance");
            fuzzyCompare(row.background.color.a, 1, 0.001);
            verify(row.Accessible.checked);
            compare(row.background.color, PopupStyle.selectedFill);
            tryCompare(check, "opacity", 1);
        }
        function test_overlay_preserves_geometry_and_exposes_surface() {
            const menu = createTemporaryObject(menuComponent, fixture, {
                profiles: ["power-saver", "balanced", "performance"],
                activeProfile: "balanced",
                lines: ["50% · Charging", "Full in 1 hour"],
                popupHost: fixture
            });
            wait(0);
            const height = menu.implicitHeight;
            const selector = findChild(menu, "powerModeToggle");
            const selectorY = selector.mapToItem(menu, 0, 0).y;
            mouseClick(findChild(menu, "powerModeToggle"));
            tryCompare(menu.profileDropdown, "opened", true);
            compare(menu.profileDropdown.host, fixture);
            compare(menu.implicitHeight, height);
            compare(selector.mapToItem(menu, 0, 0).y, selectorY);
            verify(menu.dropdownSurface !== null);
            menu.closeDropdown();
            verify(!menu.profilesExpanded);
            compare(menu.dropdownSurface, null);
            compare(menu.implicitHeight, height);
        }
        function test_keyboard_selection_data() {
            return [
                {
                    tag: "return",
                    key: Qt.Key_Return
                },
                {
                    tag: "enter",
                    key: Qt.Key_Enter
                },
                {
                    tag: "space",
                    key: Qt.Key_Space
                }
            ];
        }
        function test_keyboard_selection(data) {
            const menu = createTemporaryObject(menuComponent, fixture, {
                profiles: ["power-saver", "balanced", "performance"],
                activeProfile: "balanced"
            });
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: menu,
                signalName: "profileRequested"
            });
            const toggle = findChild(menu, "powerModeToggle");
            toggle.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Down);
            tryCompare(menu.profileDropdown, "opened", true);
            const list = findChild(menu, "profileList");
            compare(list.currentIndex, 1);
            verify(list.activeFocus);
            keyClick(Qt.Key_Tab);
            compare(list.currentIndex, 2);
            keyClick(Qt.Key_Tab);
            compare(list.currentIndex, 0);
            keyClick(Qt.Key_Backtab);
            compare(list.currentIndex, 2);
            keyClick(Qt.Key_Up);
            compare(list.currentIndex, 1);
            keyClick(Qt.Key_Down);
            keyClick(data.key);
            compare(spy.count, 1);
            compare(spy.signalArguments[0][0], "performance");
            compare(menu.activeProfile, "balanced");
            verify(!menu.profilesExpanded);
            verify(toggle.activeFocus);
            tryCompare(toggle, "visualFocus", true);
            menu.activeProfile = "power-saver";
            keyClick(Qt.Key_Return);
            tryCompare(menu.profileDropdown, "opened", true);
            compare(list.currentIndex, 0);
        }
    }
}
