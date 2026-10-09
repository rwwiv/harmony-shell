pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"
import "../Tray.js" as Tray
import "../components/PanelStyle.js" as Style

TestCase {
    id: testCase
    name: "Tray"
    visible: true
    when: windowShown
    width: 600
    height: 640
    Component {
        id: fakeItem
        QtObject {
            property string id: "test-app"
            property string title: "Example"
            property string tooltipTitle: ""
            property string icon: ""
            property int status: 0
            property bool hasMenu: true
            property bool onlyMenu: false
            property var menu: null
            property int activations: 0
            function activate() { activations++; }
        }
    }
    Component {
        id: fakeEntry
        QtObject {
            property string text: "&Action"
            property bool enabled: true
            property bool isSeparator: false
            property int buttonType: 0
            property int checkState: Qt.Unchecked
            property bool hasChildren: children.length > 0
            property string icon: ""
            property var children: []
            property int triggers: 0
            function triggered() { triggers++; }
        }
    }
    Component {
        id: fakeSource
        Item {
            property var menu: null
            property var path: []
            readonly property int depth: path.length
            readonly property string heading: depth ? path[depth - 1].text : ""
            readonly property var entries: depth ? path[depth - 1].children : menu ? menu.children : []
            function enter(entry) { path = path.concat([entry]); }
            function back() { path = path.slice(0, -1); }
        }
    }
    PopupCoordinator { id: coordinator }
    Component {
        id: hostComponent
        Item {
            id: host
            width: 400
            height: 640
            property var selectedControl: null
            readonly property alias bar: button
            readonly property alias popup: popup
            readonly property alias menu: frame.menu
            readonly property alias frame: frame
            TrayButton {
                id: button
                animationsEnabled: false
                menuSourceComponent: fakeSource
                onMenuRequested: coordinator.toggle(host, button, "tray-context")
                onClosePopupRequested: if (coordinator.current === button) coordinator.dismiss(host)
            }
            QtObject {
                id: popup
                property bool visible: false
                readonly property bool opened: visible
                function open() { visible = true; frame.menu.reset(); }
                function close() { visible = false; frame.menu.closeDropdown(); }
                function cancelMapping() { close(); }
            }
            PanelPopupFrame {
                id: frame
                y: 40
                width: 360
                height: Math.min(implicitHeight, 580)
                visible: popup.visible
                contentComponent: button.menuComponent
            }
            Component.onDestruction: coordinator.dismiss(host)
        }
    }
    Component { id: iconComponent; TrayItemIcon {} }
    Component {
        id: barComponent
        Rectangle {
            color: "#808080"
            width: 600
            height: 36
            readonly property alias tray: tray
            readonly property alias neighbor: neighbor
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0
                TrayButton {
                    id: tray
                    animationsEnabled: false
                }
                ControlsButton { id: neighbor }
            }
        }
    }
    function item(properties) { return createTemporaryObject(fakeItem, testCase, properties || {}); }
    function entry(properties) { return createTemporaryObject(fakeEntry, testCase, properties || {}); }
    function fixture(entries) {
        const app = item({menu: entry({children: entries || []})});
        const host = createTemporaryObject(hostComponent, testCase);
        host.bar.items = [app];
        host.bar.expanded = true;
        wait(0);
        waitForRendering(host);
        return {app: app, host: host, button: host.bar, menu: host.menu, row: findChild(host.bar, "trayApp-0")};
    }
    function open(f) {
        f.button.openMenu(f.app, f.row);
        verify(f.host.popup.visible);
        return findChild(f.menu, "trayMenuList");
    }
    function cleanup() { coordinator.dismiss(); }
    function test_plain_checked_and_submenu_rows_share_visible_content_lanes() {
        const plain = entry({text: "Plain"});
        const checked = entry({text: "Checked", buttonType: 1, checkState: Qt.Checked});
        const submenu = entry({text: "Submenu", children: [entry()]});
        const f = fixture([plain, checked, submenu]);
        open(f);
        wait(40);
        for (let index = 0; index < 3; ++index) {
            const row = findChild(f.menu, "trayEntry-" + index);
            verify(row);
            compare(row.label.mapToItem(f.menu, 0, 0).x, 24);
            compare(row.rightPadding, 32);
        }
        const mark = findChild(findChild(f.menu, "trayEntry-1"), "traySelectionMark");
        compare(mark.mapToItem(f.menu, 0, 0).x, 0);
        compare(plain.triggers, 0);
        compare(checked.triggers, 0);
        compare(submenu.triggers, 0);
    }

    Component {
        id: fallbackFrame
        PanelPopupFrame {
            width: 360
            height: implicitHeight
            contentComponent: Item { implicitHeight: 80 }
        }
    }
    function test_outer_frame_radius_and_square_rollback() {
        const f = fixture([entry()]);
        open(f);
        waitForRendering(f.host);
        const frame = f.host.frame;
        const bounds = frame.mapToItem(f.host, 0, 0, frame.width, frame.height);
        compare(bounds, Qt.rect(0, 40, 360, f.menu.implicitHeight + 32));
        const shadow = findChild(frame, "popupShadow");
        const row = findChild(f.menu, "trayEntry-0");
        const color = frame.color;
        compare(frame.radius, 8);
        compare(shadow.radius, 8);
        compare(shadow.mapToItem(frame, 0, 0, shadow.width, shadow.height), Qt.rect(0, 0, frame.width, frame.height));
        const rowRadius = row.cornerRadius;
        for (const scale of [0, 0.5, 1]) {
            f.menu.cornerScale = scale;
            compare(frame.radius, 8 * scale);
            compare(shadow.radius, 8 * scale);
            compare(frame.mapToItem(f.host, 0, 0, frame.width, frame.height), bounds);
            compare(frame.color, color);
            compare(frame.opacity, 1);
            compare(row.cornerRadius, rowRadius);
        }
        const fallback = createTemporaryObject(fallbackFrame, testCase);
        verify(fallback !== null);
        compare(fallback.radius, Style.popupOuterRadius * PopupStyle.cornerScale);
    }

    function test_items_preserve_passive_unknown_missing_id_and_1password_registrations() {
        const passive = item({status: 0});
        const noId = item({id: "", title: "", status: -1});
        const legitimate = item({id: "my-1password-helper", title: "1Password notes"});
        const registrations = [passive, noId, legitimate, item({id: "1password"}), item({id: "1PASSWORD_status_icon_1", title: ""}), item({id: "other", title: "1Password"}), item({id: "1password", title: "1Password"})];
        const values = Tray.visibleItems([null, undefined].concat(registrations));
        compare(values.length, registrations.length);
        for (let i = 0; i < registrations.length; ++i)
            compare(values[i], registrations[i]);
        compare(Tray.visibleItems(null).length, 0);
        compare(Tray.visibleItems(undefined).length, 0);
        compare(Tray.status(passive), "Passive");
        compare(Tray.status(noId), "Status unavailable");
        compare(Tray.title(noId), "Unnamed application");
        compare(Tray.label("&Save && Close"), "Save & Close");
    }
    function test_inline_order_envelopes_keyboard_and_no_popup_on_expand() {
        const f = fixture();
        f.button.expanded = false;
        compare(f.button.width, 37);
        compare(f.button.height, 28);
        compare(f.button.expander.layoutBounds, Qt.rect(11, 6, 16, 16));
        f.button.expander.forceActiveFocus();
        keyClick(Qt.Key_Space);
        verify(f.button.expanded);
        verify(f.button.expander.Accessible.checked);
        verify(!coordinator.visible);
        compare(f.button.width, 71);
        compare(f.row.width, 34);
        compare(f.row.layoutBounds.width, 12);
        compare(f.row.mapToItem(f.button, 0, 0).x, 37);
        compare(f.button.expander.x, 0);
        compare(f.row.mapToItem(f.button, f.row.opticalBounds.x, 0).x
            - (f.button.expander.opticalBounds.x + f.button.expander.opticalBounds.width), 22);
        verify(f.button.expander.activeFocus);
        compare(f.app.activations, 0);
        compare(f.menu.menuSource, null);
        keyClick(Qt.Key_Return);
        compare(f.button.width, 37);
        verify(!f.row.enabled);
        f.button.items = [item({id: "1Password_status_icon_1"})];
        verify(f.button.visible);
        f.button.items = [];
        verify(!f.button.visible);
    }
    function test_distinct_1password_registrations_load_separate_icons() {
        const first = item({id: "1Password_status_icon_1", title: "1Password"});
        const second = item({id: "1Password_status_icon_1", title: "1Password"});
        const host = createTemporaryObject(hostComponent, testCase);
        host.bar.items = [first, second];
        host.bar.expanded = true;
        compare(host.bar.visibleItems.length, 2);
        tryCompare(host.bar, "drawerWidth", 68);
        compare(findChild(host.bar, "trayApp-0").modelData, first);
        compare(findChild(host.bar, "trayApp-1").modelData, second);
        compare(first.activations, 0);
        compare(second.activations, 0);
    }
    function test_reveal_reverses_without_scaling_or_overshoot() {
        const f = fixture();
        f.button.expanded = false;
        f.button.animationsEnabled = true;
        f.button.expanded = true;
        wait(70);
        verify(f.button.drawerWidth > 0 && f.button.drawerWidth < 38);
        const intermediate = f.button.drawerWidth;
        compare(f.row.width, 34);
        compare(f.row.scale, 1);
        f.button.expanded = false;
        verify(f.button.drawerWidth <= intermediate);
        wait(60);
        verify(f.button.drawerWidth < intermediate);
        f.button.expanded = true;
        tryCompare(f.button, "drawerWidth", 34);
        f.button.expanded = false;
        tryCompare(f.button, "drawerWidth", 0);
    }
    function test_expander_moves_left_revealing_fixed_icons_at_each_phase_and_reversal() {
        const bar = createTemporaryObject(barComponent, testCase);
        const source = "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="12" height="12"><rect width="12" height="12" fill="red"/></svg>');
        bar.tray.items = [item({icon: source}), item({icon: source}), item({icon: source})];
        bar.tray.expanded = true;
        const drawer = findChild(bar.tray, "inlineTrayDrawer");
        const first = findChild(bar.tray, "trayApp-0");
        const housing = findChild(bar.tray, "trayHousing");
        tryCompare(bar.tray, "drawerWidth", 102);
        tryCompare(first.loadedContent, "fallback", false);
        // The image-load wait can consume the last scheduled frame. Request the
        // frame we wait for instead of silently timing out before capture.
        bar.Window.window.update();
        verify(waitForRendering(bar));
        const neighborX = bar.neighbor.mapToItem(bar, 0, 0).x;
        const closedExpanderX = neighborX - bar.tray.expander.width;
        const appsX = neighborX - 102;
        const phases = [0, 1 / 102, 5 / 102, 0.25, 0.5, 0.75, 1, 0.75, 0.5, 0.25, 0.5, 0.75, 1, 0];
        for (let i = 0; i < phases.length; ++i) {
            const phase = phases[i];
            // Exact pixel assertions below sample whole-pixel reveal positions.
            drawer.width = Math.round(102 * phase);
            wait(0);
            bar.Window.window.update();
            verify(waitForRendering(bar));
            const left = drawer.mapToItem(bar, 0, 0).x;
            const expanderX = bar.tray.expander.mapToItem(bar, 0, 0).x;
            compare(bar.width, 600);
            compare(expanderX, closedExpanderX - drawer.width);
            compare(bar.neighbor.mapToItem(bar, 0, 0).x, neighborX);
            compare(left + drawer.width, neighborX);
            compare(expanderX + bar.tray.expander.width, left);
            const trailing = phase === 0 ? bar.tray.expander : findChild(bar.tray, "trayApp-2");
            compare(neighborX + bar.neighbor.opticalBounds.x
                - trailing.mapToItem(bar, trailing.opticalBounds.x + trailing.opticalBounds.width, 0).x, 22);
            compare(first.mapToItem(bar, 0, 0).x, appsX);
            if (phase === 1)
                compare(first.mapToItem(bar, first.opticalBounds.x, 0).x
                    - bar.tray.expander.mapToItem(bar, bar.tray.expander.opticalBounds.x + bar.tray.expander.opticalBounds.width, 0).x, 22);
            compare(first.width, 34);
            compare(first.scale, 1);
            compare(housing.parent, drawer);
            verify(drawer.clip);
            compare(housing.visible, phase > 0);
            compare(housing.mapToItem(drawer, 0, 0), Qt.point(2, 2));
            compare(housing.mapToItem(bar, 0, 0), Qt.point(left + 2, 6));
            compare(housing.width, Math.max(0, drawer.width - 6));
            compare(housing.height, 24);
            if (drawer.width >= 6)
                compare(housing.mapToItem(bar, housing.width, 0).x, neighborX - 4);
            const image = grabImage(bar);
            compare(image.width, bar.width, "capture covers the complete tray fixture");
            compare(image.height, bar.height);
            // Sample clear rows above the artwork: square housing, insets and
            // expander/neighbor exclusion must hold throughout reveal and reversal.
            for (let x = closedExpanderX - 102; x < bar.width; ++x) {
                const housed = x >= left + 2 && x < neighborX - 4;
                for (const y of [5, 6, 7, 29, 30]) {
                    const expected = housed && y >= 6 && y < 30 ? 111 : 128;
                    verify(Math.abs(image.red(x, y) - expected) <= 1, "housing phase " + phase + ", " + x + ", " + y);
                    verify(Math.abs(image.green(x, y) - expected) <= 1);
                    verify(Math.abs(image.blue(x, y) - expected) <= 1);
                }
            }
            const underExpander = Math.round(expanderX + bar.tray.expander.width / 2);
            compare(image.red(underExpander, 29), 128);
            compare(image.green(underExpander, 29), 128);
            compare(image.blue(underExpander, 29), 128);
            const y = Math.round(first.mapToItem(bar, 0, 14).y);
            for (let x = closedExpanderX - 102; x < neighborX; ++x) {
                const local = x - appsX;
                const expected = x >= left && x < neighborX
                    && local % 34 >= 11 && local % 34 < 23;
                const red = image.red(x, y) > 200 && image.green(x, y) < 40 && image.blue(x, y) < 40;
                compare(red, expected, "phase " + phase + ", x " + x);
            }
        }
    }
    function test_accessible_expander_and_collapsed_keyboard_chain() {
        const f = fixture();
        f.row.forceActiveFocus();
        f.button.expanded = false;
        verify(f.button.expander.activeFocus);
        verify(!f.row.enabled);
        f.button.expander.Accessible.pressAction();
        verify(f.button.expanded);
        verify(f.button.expander.Accessible.checked);
        f.row.forceActiveFocus();
        keyClick(Qt.Key_Menu);
        verify(coordinator.visible);
        coordinator.dismiss();
        const other = fixture();
        other.button.expanded = false;
        verify(f.button.expanded);
        verify(!other.button.expanded);
    }
    function test_moving_expander_hit_area_and_clipped_apps() {
        const bar = createTemporaryObject(barComponent, testCase);
        const apps = [item(), item(), item()];
        bar.tray.items = apps;
        wait(0);
        waitForRendering(bar);
        const closedX = bar.tray.expander.mapToItem(bar, 0, 0).x;
        mouseClick(bar, closedX + 18, 18);
        tryCompare(bar.tray, "drawerWidth", 102);
        wait(0);
        waitForRendering(bar);
        compare(bar.tray.expander.mapToItem(bar, 0, 0).x, closedX - 102);
        mouseClick(bar, closedX - 102 + 18, 18);
        tryCompare(bar.tray, "drawerWidth", 0);
        wait(0);
        waitForRendering(bar);
        mouseClick(bar, closedX - 102 + 18, 18);
        verify(!bar.tray.expanded);
        compare(apps[0].activations, 0);
        bar.tray.expanded = true;
        const drawer = findChild(bar.tray, "inlineTrayDrawer");
        drawer.width = 24;
        wait(0);
        waitForRendering(bar);
        const first = findChild(bar.tray, "trayApp-0");
        const hidden = first.mapToItem(bar, 16, 14);
        mouseClick(bar, hidden.x, hidden.y);
        compare(apps[0].activations, 0);
        const last = findChild(bar.tray, "trayApp-2");
        const shown = last.mapToItem(bar, 16, 14);
        mouseClick(bar, shown.x, shown.y);
        compare(apps[2].activations, 1);
    }
    function test_icon_empty_and_non_square_preserve_bounds() {
        const icon = createTemporaryObject(iconComponent, testCase);
        verify(icon.fallback);
        compare(icon.width, 12);
        compare(icon.height, 12);
        icon.source = "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="6"><rect width="24" height="6" fill="white"/></svg>');
        tryCompare(icon, "fallback", false);
        compare(icon.children[0].paintedWidth, 12);
        compare(icon.children[0].paintedHeight, 3);
        icon.source = "";
        tryCompare(icon, "fallback", true);
        compare(icon.width, 12);
    }
    function test_left_activation_right_context_and_only_menu() {
        const action = entry();
        const f = fixture([action]);
        mouseClick(f.row, 16, 14, Qt.RightButton);
        verify(f.host.popup.visible);
        compare(coordinator.activeKind, "tray-context");
        compare(f.button.menuTrigger, f.row);
        compare(f.app.activations, 0);
        compare(action.triggers, 0);
        coordinator.dismiss();
        compare(f.menu.menuSource, null);
        mouseClick(f.row, 16, 14, Qt.LeftButton);
        compare(f.app.activations, 1);
        verify(!coordinator.visible);
        verify(f.button.expanded);
        f.app.onlyMenu = true;
        mouseClick(f.row);
        verify(coordinator.visible);
        compare(f.app.activations, 1);
        coordinator.dismiss();
        f.app.hasMenu = false;
        mouseClick(f.row);
        verify(f.button.errorText.indexOf("no application menu") >= 0);
        verify(!coordinator.visible);
    }
    function test_keyboard_skips_disabled_separator_and_preserves_checks() {
        const disabled = entry({enabled: false});
        const separator = entry({isSeparator: true});
        const checked = entry({buttonType: 1, checkState: Qt.Checked});
        const radio = entry({buttonType: 2, checkState: Qt.PartiallyChecked});
        const f = fixture([disabled, separator, checked, radio]);
        f.button.openMenu(f.app, f.row, true);
        const list = findChild(f.menu, "trayMenuList");
        compare(list.currentIndex, 2);
        tryVerify(() => findChild(f.menu, "trayEntry-2") !== null);
        verify(findChild(f.menu, "trayEntry-2").Accessible.checked);
        list.forceActiveFocus();
        keyClick(Qt.Key_Down);
        compare(list.currentIndex, 3);
        keyClick(Qt.Key_Down);
        compare(list.currentIndex, 2);
        keyClick(Qt.Key_Return);
        compare(checked.triggers, 1);
        compare(checked.checkState, Qt.Checked);
        compare(disabled.triggers, 0);
        verify(!coordinator.visible);
        verify(f.button.expanded);
    }
    function test_nested_back_escape_and_shift_f10() {
        const leaf = entry();
        const inner = entry({text: "Inner", children: [leaf]});
        const outer = entry({text: "Outer", children: [inner]});
        const f = fixture([outer]);
        compare(f.menu.animationsEnabled, false);
        f.button.animationsEnabled = true;
        compare(f.menu.animationsEnabled, true);
        f.button.animationsEnabled = false;
        f.row.forceActiveFocus();
        keyClick(Qt.Key_F10, Qt.ShiftModifier);
        verify(coordinator.visible);
        const list = findChild(f.menu, "trayMenuList");
        list.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(f.menu.menuSource.depth, 1);
        keyClick(Qt.Key_Return);
        compare(f.menu.menuSource.depth, 2);
        compare(f.menu.entries[0], leaf);
        keyClick(Qt.Key_Left);
        compare(f.menu.menuSource.depth, 1);
        keyClick(Qt.Key_Escape);
        verify(!coordinator.visible);
        verify(f.button.expanded);
        compare(leaf.triggers, 0);
        compare(f.menu.menuSource, null);
    }
    function test_reorder_removal_and_collapse_close_stale_menu() {
        const f = fixture([entry()]);
        const other = item({id: "other"});
        open(f);
        f.button.items = [other, f.app];
        verify(!coordinator.visible);
        compare(f.button.selectedItem, null);
        f.button.openMenu(f.app, findChild(f.button, "trayApp-1"));
        verify(coordinator.visible);
        f.button.items = [other];
        verify(!coordinator.visible);
        f.button.activate(f.app, f.row);
        compare(f.app.activations, 0);
        compare(other.activations, 0);
        f.button.items = [f.app];
        f.button.openMenu(f.app, findChild(f.button, "trayApp-0"));
        verify(coordinator.visible);
        f.button.expanded = false;
        verify(!coordinator.visible);
    }
    function test_context_transfer_and_outside_dismissal_leave_drawers_open() {
        const first = fixture([entry()]);
        const second = fixture([entry()]);
        open(first);
        open(second);
        verify(!first.host.popup.visible);
        compare(first.menu.menuSource, null);
        compare(coordinator.owner, second.host);
        coordinator.dismiss(first.host);
        verify(second.host.popup.visible);
        // Native outside-click grab calls the same global dismissal path.
        coordinator.dismiss();
        verify(!second.host.popup.visible);
        verify(first.button.expanded && second.button.expanded);
        compare(second.menu.menuSource, null);
    }
    function test_long_menu_scrolls_without_changing_bar_width() {
        const actions = [];
        for (let i = 0; i < 30; ++i) actions.push(entry({text: "Action " + i}));
        const f = fixture(actions);
        const width = f.button.width;
        const list = open(f);
        tryVerify(() => list.contentHeight > list.height);
        compare(list.height, 360);
        compare(f.button.width, width);
    }
}
