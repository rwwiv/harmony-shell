pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".."
import "../components"
import "../components/PanelStyle.js" as Style

TestCase {
    id: testCase
    name: "TrayGrid"
    visible: true
    when: windowShown
    width: 640
    height: 700
    Component {
        id: fakeItem
        QtObject {
            property string id: "fixture"
            property string title: "Fixture"
            property string tooltipTitle: ""
            property string icon: ""
            property int status: 0
            property bool onlyMenu: false
            property bool hasMenu: true
            property var menu: null
            property int activations: 0
            property bool fail: false
            function activate() {
                if (fail) throw new Error("fixture activation failure");
                activations++;
            }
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
            property string icon: ""
            property var children: []
            property bool submenu: false
            readonly property bool hasChildren: submenu || children.length > 0
            property int triggers: 0
            property bool fail: false
            function triggered() {
                if (fail) throw new Error("fixture menu failure");
                triggers++;
            }
        }
    }
    Component {
        id: fakeSource
        Item {
            property var menu: null
            property var path: []
            property bool rejectNavigation: false
            readonly property int depth: path.length
            readonly property string heading: depth ? path[depth - 1].text : ""
            readonly property var entries: depth ? path[depth - 1].children : menu ? menu.children : []
            function enter(entry) { if (!rejectNavigation) path = path.concat([entry]); }
            function back() { path = path.slice(0, -1); }
        }
    }
    Component {
        id: fixtureComponent
        PanelPopupFrame {
            width: 360
            height: Math.min(implicitHeight, 620)
            contentComponent: LegacyControlsMenu {
                animationsEnabled: false
                trayMenuSourceComponent: fakeSource
                dndEnabled: false
                inhibited: false
            }
        }
    }
    function app(properties) { return createTemporaryObject(fakeItem, testCase, properties || {}); }
    function entry(properties) { return createTemporaryObject(fakeEntry, testCase, properties || {}); }
    function fixture(entries) {
        const item = app({menu: entry({children: entries || [entry()]})});
        const frame = createTemporaryObject(fixtureComponent, testCase);
        frame.menu.trayItems = [item];
        wait(0);
        const grid = findChild(frame, "controlsTrayGrid");
        waitForRendering(frame);
        return {frame: frame, controls: frame.menu, grid: grid, app: item,
            button: findChild(grid, "trayGridApp-0"), menu: grid.menu};
    }
    function open(f, keyboard) {
        f.grid.openMenu(f.app, keyboard || false);
        tryCompare(f.grid, "menuOpen", true);
        wait(0);
        waitForRendering(f.frame);
        return findChild(f.menu, "trayMenuList");
    }
    function test_geometry_order_passive_duplicates_and_empty() {
        const f = fixture();
        const initialHeight = f.controls.implicitHeight;
        const apps = [f.app, app({status: 1}), app({status: 2}), app({status: -1}), app(), app(), app(), app()];
        f.controls.trayItems = [null].concat(apps);
        wait(0);
        waitForRendering(f.frame);
        compare(f.grid.visibleItems.length, 8);
        compare(f.grid.columns, 7);
        for (let i = 0; i < apps.length; i++) {
            const button = findChild(f.grid, "trayGridApp-" + i);
            compare(button.modelData, apps[i]);
            compare(button.height, 40);
            compare(button.x, (i % 7) * (button.width + 8));
            compare(button.y, Math.floor(i / 7) * 48);
            compare(apps[i].activations, 0);
        }
        compare(f.grid.height, 88);
        const idle = findChild(f.controls, "idleToggle");
        verify(f.grid.y >= idle.mapToItem(f.controls, 0, idle.height).y + 12);
        f.controls.trayItems = [];
        wait(0);
        verify(!f.grid.visible);
        compare(f.grid.implicitHeight, 0);
        tryCompare(f.controls, "implicitHeight", initialHeight - 65);
    }
    function test_embedded_menu_full_frame_radius_follows_controls() {
        const f = fixture();
        open(f);
        const dropdown = findChild(f.grid, "trayGridDropdown");
        const surface = f.grid.dropdownSurface;
        const shadow = findChild(surface, "popupShadow");
        const bounds = surface.mapToItem(testCase, 0, 0, surface.width, surface.height);
        const contentBounds = f.menu.mapToItem(testCase, 0, 0, f.menu.width, f.menu.height);
        compare(surface, dropdown.background);
        compare(surface.width, dropdown.width);
        compare(surface.height, dropdown.height);
        compare(contentBounds.x - bounds.x, dropdown.leftPadding);
        compare(contentBounds.y - bounds.y, dropdown.topPadding);
        compare(bounds.width - contentBounds.width, dropdown.leftPadding + dropdown.rightPadding);
        compare(bounds.height - contentBounds.height, dropdown.topPadding + dropdown.bottomPadding);
        compare(surface.radius, 8);
        const color = surface.color;
        const row = findChild(f.menu, "trayEntry-0");
        const rowRadius = row.cornerRadius;
        for (const scale of [0, 0.5, 1]) {
            f.controls.cornerScale = scale;
            compare(f.frame.radius, 8 * scale);
            compare(surface.radius, 8 * scale);
            compare(shadow.radius, 8 * scale);
            compare(surface.mapToItem(testCase, 0, 0, surface.width, surface.height), bounds);
            compare(surface.color, color);
            compare(surface.opacity, 1);
            compare(f.button.background.radius, 4 * scale);
            compare(row.cornerRadius, rowRadius);
        }
    }
    function test_icon_tile_radius_live_scale_preserves_geometry_and_targets() {
        const f = fixture();
        const apps = [f.app, app(), app(), app(), app(), app(), app()];
        f.controls.trayItems = apps;
        waitForRendering(f.frame);
        const frameHeight = f.frame.height;
        const gridBounds = f.grid.mapToItem(testCase, 0, 0, f.grid.width, f.grid.height);
        compare(f.controls.cornerScale, 1);
        for (const scale of [1, 0, 0.5, 1]) {
            f.controls.cornerScale = scale;
            waitForRendering(f.frame);
            compare(f.frame.height, frameHeight);
            compare(f.grid.mapToItem(testCase, 0, 0, f.grid.width, f.grid.height), gridBounds);
            compare(f.grid.columns, 7);
            compare(f.grid.height, 40);
            for (let i = 0; i < apps.length; i++) {
                const button = findChild(f.grid, "trayGridApp-" + i);
                compare(button.background.radius, 4 * scale);
                compare(button.background.radius, findChild(f.controls, "idleToggle").background.radius);
                compare(button.width, 40);
                compare(button.height, 40);
                compare(button.x, i * 48);
                compare(button.y, 0);
                compare(button.background.width, 40);
                compare(button.background.height, 40);
                const icon = button.contentItem.children[0];
                compare(icon.width, 20);
                compare(icon.height, 20);
                compare(icon.mapToItem(button, 0, 0), Qt.point(10, 10));
                const activations = apps[i].activations;
                // Rounded paint must retain the full rectangular click target.
                mouseClick(button, 1, 1);
                mouseClick(button, 39, 39);
                compare(apps[i].activations, activations + 2);
                verify(!f.grid.menuOpen);
            }
        }
    }
    function test_activation_menu_only_right_click_and_accessibility() {
        const f = fixture();
        mouseClick(f.button);
        compare(f.app.activations, 1);
        verify(!f.grid.menuOpen);
        f.button.Accessible.pressAction();
        compare(f.app.activations, 2);
        mouseClick(f.button, 20, 20, Qt.RightButton);
        verify(f.grid.menuOpen);
        compare(findChild(f.menu, "trayMenuList").currentIndex, -1);
        compare(f.app.activations, 2);
        f.grid.closeDropdown();
        f.app.onlyMenu = true;
        mouseClick(f.button);
        verify(f.grid.menuOpen);
        compare(findChild(f.menu, "trayMenuList").currentIndex, -1);
        compare(f.app.activations, 2);
        compare(f.button.Accessible.name, "Fixture");
        verify(f.button.Accessible.description.indexOf("Passive") >= 0);
        verify(!f.button.Controls.ToolTip.visible);
    }
    function test_keyboard_activation_and_tab_order() {
        const f = fixture();
        f.controls.trayItems = [f.app, app()];
        waitForRendering(f.frame);
        const first = findChild(f.grid, "trayGridApp-0");
        const second = findChild(f.grid, "trayGridApp-1");
        first.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        compare(f.app.activations, 1);
        keyClick(Qt.Key_Return);
        compare(f.app.activations, 2);
        keyClick(Qt.Key_Enter);
        compare(f.app.activations, 3);
        keyClick(Qt.Key_Tab);
        verify(second.activeFocus);
        keyClick(Qt.Key_Backtab);
        verify(first.activeFocus);
        f.grid.activate(null, true);
        f.grid.openMenu(null, true);
        verify(!f.grid.menuOpen);
    }
    function test_failures_keep_action_local_and_do_not_claim_success() {
        const f = fixture();
        f.app.fail = true;
        ignoreWarning("Tray activation failed fixture Error: fixture activation failure");
        mouseClick(f.button);
        compare(f.app.activations, 0);
        verify(f.grid.errorText.indexOf("activation failed") >= 0);
        verify(!f.grid.menuOpen);
        f.app.hasMenu = false;
        ignoreWarning("Tray menu unavailable fixture");
        f.grid.openMenu(f.app, false);
        verify(f.grid.errorText.indexOf("no application menu") >= 0);
        verify(!f.grid.menuOpen);
        f.controls.reset();
        compare(f.grid.errorText, "");
    }
    function test_menu_keyboard_tree_dismissal_restores_focus_and_mask() {
        const leaf = entry();
        const f = fixture([entry({children: [leaf]})]);
        f.button.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Menu);
        verify(f.grid.menuOpen);
        const list = findChild(f.menu, "trayMenuList");
        tryVerify(() => list.activeFocus);
        keyClick(Qt.Key_Right);
        compare(f.menu.menuSource.depth, 1);
        keyClick(Qt.Key_Left);
        compare(f.menu.menuSource.depth, 0);
        keyClick(Qt.Key_Escape);
        verify(!f.grid.menuOpen);
        compare(f.grid.menu.menuSource, null);
        compare(f.frame.dropdownSurface, null);
        verify(f.button.activeFocus);
        verify(f.button.visualFocus);
        keyClick(Qt.Key_F10, Qt.ShiftModifier);
        verify(f.grid.menuOpen);
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Return);
        compare(leaf.triggers, 1);
        verify(!f.grid.menuOpen);
        verify(f.controls.visible);
    }
    function test_menu_errors_skip_disabled_and_separator() {
        const disabled = entry({enabled: false});
        const separator = entry({isSeparator: true});
        const action = entry({fail: true});
        const f = fixture([disabled, separator, action]);
        const list = open(f, true);
        compare(list.currentIndex, 2);
        ignoreWarning("Tray menu action failed Fixture &Action Error: fixture menu failure");
        keyClick(Qt.Key_Return);
        verify(f.menu.errorText.indexOf("failed") >= 0);
        verify(f.grid.menuOpen);
        compare(action.triggers, 0);
        compare(disabled.triggers, 0);
        action.fail = false;
        keyClick(Qt.Key_Return);
        compare(action.triggers, 1);
        verify(!f.grid.menuOpen);
    }
    function test_mouse_open_has_no_selection_but_hover_and_keyboard_work() {
        const f = fixture([entry({enabled: false}), entry(), entry()]);
        mouseMove(testCase, 610, 20);
        const list = open(f);
        compare(list.currentIndex, -1);
        verify(list.activeFocus);
        verify(!f.menu.keyboardNavigation);
        const row = findChild(f.menu, "trayEntry-1");
        verify(!row.visualFocus);
        mouseMove(row, 20, row.height / 2);
        tryCompare(row, "hovered", true);
        mouseMove(testCase, 610, 20);
        tryCompare(row, "hovered", false);
        keyClick(Qt.Key_Down);
        compare(list.currentIndex, 1);
        verify(list.highlightItem.visible);
        keyClick(Qt.Key_Down);
        compare(list.currentIndex, 2);
        keyClick(Qt.Key_Up);
        compare(list.currentIndex, 1);
        keyClick(Qt.Key_Escape);
        verify(!f.grid.menuOpen);
        verify(f.button.activeFocus);
        verify(f.button.visualFocus);
        open(f);
        keyClick(Qt.Key_Up);
        compare(list.currentIndex, 2);
        verify(list.highlightItem.visible);
    }
    function test_submenu_and_back_preserve_pointer_and_keyboard_modality() {
        const f = fixture([entry({text: "&More", children: [entry()]})]);
        const list = open(f, true);
        compare(list.currentIndex, 0);
        verify(list.highlightItem.visible);
        mouseClick(findChild(f.menu, "trayEntry-0"));
        compare(f.menu.menuSource.depth, 1);
        compare(list.currentIndex, -1);
        verify(!f.menu.keyboardNavigation);
        const back = findChild(f.menu, "trayMenuBack");
        compare(back.text, "Back · More");
        waitForRendering(f.frame);
        mouseClick(back);
        compare(f.menu.menuSource.depth, 0);
        compare(list.currentIndex, -1);
        verify(list.activeFocus);
        verify(!back.visualFocus);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Right);
        compare(f.menu.menuSource.depth, 1);
        compare(list.currentIndex, 0);
        verify(list.highlightItem.visible);
        back.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        compare(f.menu.menuSource.depth, 0);
        verify(list.activeFocus);
        compare(list.currentIndex, 0);
        verify(list.highlightItem.visible);
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Left);
        compare(f.menu.menuSource.depth, 0);
        verify(list.highlightItem.visible);
    }
    function test_escape_after_mouse_open_restores_visible_keyboard_focus() {
        const f = fixture();
        open(f);
        keyClick(Qt.Key_Escape);
        verify(!f.grid.menuOpen);
        verify(f.button.visualFocus);
        open(f);
        verify(f.grid.handleEscape());
        verify(!f.grid.menuOpen);
        verify(f.button.visualFocus);
    }
    function test_pointer_submenu_back_stays_neutral_after_model_updates() {
        const nested = entry({text: "Nested", children: [entry()]});
        const branch = entry({text: "More", children: [nested]});
        const f = fixture([entry(), branch]);
        mouseMove(testCase, 610, 20);
        mouseClick(f.button, 20, 20, Qt.RightButton);
        tryCompare(f.grid, "menuOpen", true);
        waitForRendering(f.frame);
        const list = findChild(f.menu, "trayMenuList");
        f.controls.animationsEnabled = true;
        mouseClick(list.itemAtIndex(1));
        compare(f.menu.menuSource.depth, 1);
        mouseMove(testCase, 610, 20);
        wait(180);
        const back = findChild(f.menu, "trayMenuBack");
        function verifyNeutral() {
            // Include deferred popup focus, ListView delegate replacement and motion.
            mouseMove(testCase, 610, 20);
            wait(180);
            verify(list.activeFocus);
            verify(!f.menu.keyboardNavigation);
            verify(!back.hovered);
            verify(!back.visualFocus);
            compare(back.background.color, "#00000000");
            compare(back.background.border.width, 0);
            compare(list.currentIndex, -1);
        }
        verifyNeutral();
        mouseClick(list.itemAtIndex(0));
        compare(f.menu.menuSource.depth, 2);
        verifyNeutral();
        nested.children = [];
        wait(0);
        nested.children = [entry({buttonType: 2, checkState: Qt.Checked}), entry()];
        verifyNeutral();
        compare(findChild(list.itemAtIndex(0), "traySelectionMark").opacity, 1);
        mouseMove(back, 20, back.height / 2);
        tryCompare(back, "hovered", true);
        tryCompare(back.pointerMotion, "hoverAmount", 1);
        compare(back.background.color, PopupStyle.hoverFill);
        compare(back.textColor, PopupStyle.quietHoverText);
        compare(back.background.border.width, 0);
        mouseClick(back);
        compare(f.menu.menuSource.depth, 1);
        verifyNeutral();
        branch.children = [entry(), nested];
        verifyNeutral();
        mouseClick(back);
        compare(f.menu.menuSource.depth, 0);
        verifyNeutral();

        keyClick(Qt.Key_Tab);
        compare(list.currentIndex, 0);
        verify(list.highlightItem.visible);
        keyClick(Qt.Key_Right);
        compare(f.menu.menuSource.depth, 0);
        keyClick(Qt.Key_Return);
        // Root first entry is an action, dispatched immediately by keyboard.
        verify(!f.grid.menuOpen);
    }
    function test_back_tab_focus_and_keyboard_activation_stay_visible() {
        const f = fixture([entry({children: [entry()]})]);
        const list = open(f);
        mouseMove(testCase, 610, 20);
        keyClick(Qt.Key_Tab);
        verify(list.highlightItem.visible);
        keyClick(Qt.Key_Right);
        compare(f.menu.menuSource.depth, 1);
        wait(180);
        verify(list.activeFocus);
        verify(list.highlightItem.visible);
        // Start before Back in the focus chain; Tab must supply its focus reason.
        f.menu.forceActiveFocus(Qt.MouseFocusReason);
        keyClick(Qt.Key_Tab);
        const back = findChild(f.menu, "trayMenuBack");
        verify(back.activeFocus);
        verify(back.visualFocus);
        compare(back.background.color, PopupStyle.quietFocus);
        compare(back.background.border.width, 1);
        keyClick(Qt.Key_Space);
        compare(f.menu.menuSource.depth, 0);
        wait(180);
        verify(list.activeFocus);
        verify(list.highlightItem.visible);
    }
    function test_submenu_motion_direction_replacement_focus_and_immediate_action() {
        const leaf = entry();
        const branch = entry({children: [entry({enabled: false}), leaf]});
        const f = fixture([branch]);
        const list = open(f, true);
        f.controls.animationsEnabled = true;
        compare(f.menu.animationsEnabled, true);
        const frameHeight = f.frame.height;
        const surface = f.frame.dropdownSurface;
        keyClick(Qt.Key_Right);
        compare(f.menu.menuSource.depth, 1);
        compare(f.menu.entries[1], leaf);
        compare(list.currentIndex, 1);
        verify(list.activeFocus);
        // keyClick may process the first animation frame before returning.
        verify(f.menu.listOffset > 0 && f.menu.listOffset <= 4);
        verify(f.menu.listOpacity >= 0 && f.menu.listOpacity < 1);
        wait(35);
        verify(f.menu.listOffset > 0 && f.menu.listOffset < 4);
        verify(f.menu.listOpacity > 0 && f.menu.listOpacity < 1);
        compare(list.x, 0);
        compare(list.scale, 1);
        compare(f.frame.height, frameHeight);
        compare(f.frame.dropdownSurface, surface);
        f.menu.back(true);
        compare(f.menu.menuSource.depth, 0);
        compare(f.menu.listOffset, -4);
        compare(f.menu.listOpacity, 0);
        wait(25);
        verify(f.menu.listOffset < 0 && f.menu.listOffset > -4);
        f.menu.choose(branch, true);
        compare(f.menu.menuSource.depth, 1);
        compare(f.menu.listOffset, 4);
        compare(list.currentIndex, 1);
        // Action dispatch cannot wait for the incoming fade to finish.
        keyClick(Qt.Key_Return);
        compare(leaf.triggers, 1);
        verify(!f.grid.menuOpen);
        compare(f.menu.menuSource, null);
        compare(f.menu.listOpacity, 1);
        compare(f.menu.listOffset, 0);
    }
    function test_submenu_motion_mouse_hit_mapping_and_no_keyboard_highlight() {
        const leaf = entry();
        const branch = entry({children: [leaf]});
        const f = fixture([branch]);
        const list = open(f);
        f.controls.animationsEnabled = true;
        mouseClick(findChild(f.menu, "trayEntry-0"));
        compare(f.menu.menuSource.depth, 1);
        compare(list.currentIndex, -1);
        verify(!f.menu.keyboardNavigation);
        wait(25);
        const row = list.itemAtIndex(0);
        verify(row !== null);
        compare(row.entry, leaf);
        verify(row.mapToItem(list, 0, 0).x > 0);
        // Click a transformed row during motion, using its mapped coordinates.
        mouseClick(row, 16, row.height / 2);
        compare(leaf.triggers, 1);
        verify(!f.grid.menuOpen);
        verify(!f.button.visualFocus);
    }
    function test_submenu_motion_waits_for_rows_and_ignores_failed_navigation() {
        const branch = entry({submenu: true});
        const f = fixture([branch]);
        const list = open(f, true);
        f.controls.animationsEnabled = true;
        f.menu.back(true);
        compare(f.menu.listOffset, 0);
        f.menu.menuSource.rejectNavigation = true;
        f.menu.choose(branch, true);
        compare(f.menu.menuSource.depth, 0);
        compare(f.menu.listOpacity, 1);
        compare(f.menu.listOffset, 0);
        f.menu.menuSource.rejectNavigation = false;
        f.menu.choose(branch, true);
        compare(f.menu.menuSource.depth, 1);
        wait(150);
        compare(f.menu.listOpacity, 0);
        compare(f.menu.listOffset, 4);
        branch.children = [entry({enabled: false}), entry()];
        compare(list.currentIndex, 1);
        wait(35);
        verify(f.menu.listOpacity > 0 && f.menu.listOpacity < 1);
        tryCompare(f.menu, "listOpacity", 1);
        compare(f.menu.listOffset, 0);
        verify(list.activeFocus);
        verify(list.highlightItem.visible);
    }
    function test_submenu_motion_cancels_on_update_close_hide_reset_loss_and_optout() {
        const branch = entry({children: [entry()]});
        const f = fixture([branch]);
        open(f);
        // Controls' existing opt-out reaches the list and each row.
        f.menu.choose(branch);
        compare(f.menu.listOpacity, 1);
        compare(f.menu.listOffset, 0);
        for (const reason of ["update", "depth", "close", "hide", "reset", "loss", "optout", "destroy"]) {
            f.controls.trayItems = [f.app];
            f.menu.visible = true;
            f.controls.animationsEnabled = false;
            open(f);
            f.controls.animationsEnabled = true;
            f.menu.choose(branch);
            wait(25);
            verify(f.menu.listOpacity < 1, reason);
            if (reason === "update") branch.children = [entry()];
            if (reason === "depth") f.menu.menuSource.back();
            if (reason === "close") f.grid.closeDropdown();
            if (reason === "hide") f.menu.visible = false;
            if (reason === "reset") f.menu.reset();
            if (reason === "loss") f.controls.trayItems = [];
            if (reason === "optout") f.controls.animationsEnabled = false;
            if (reason === "destroy") { f.app.destroy(); wait(0); }
            compare(f.menu.listOpacity, 1, reason);
            compare(f.menu.listOffset, 0, reason);
            wait(120);
            compare(f.menu.listOpacity, 1, reason);
            compare(f.menu.listOffset, 0, reason);
        }
    }
    function test_late_entries_respect_open_modality() {
        const f = fixture([]);
        const list = open(f);
        f.app.menu.children = [entry()];
        compare(list.currentIndex, -1);
        f.grid.closeDropdown();
        f.app.menu.children = [];
        open(f, true);
        f.app.menu.children = [entry({enabled: false}), entry()];
        compare(list.currentIndex, 1);
        verify(list.highlightItem.visible);
    }
    function test_status_title_has_no_fabricated_application_subtitle() {
        const f = fixture([entry({children: [entry()]})]);
        f.app.title = "Disconnected";
        open(f, true);
        const header = findChild(f.menu, "trayMenuHeader");
        compare(header.title, "Disconnected");
        compare(header.subtitle, "");
        verify(!header.subtitleLabel.visible);
        keyClick(Qt.Key_Right);
        compare(header.title, "Disconnected");
        verify(!header.subtitleLabel.visible);
        verify(findChild(f.menu, "trayMenuBack").visible);
    }
    function test_inventory_reorder_removal_destroy_and_stale_activation() {
        const f = fixture();
        open(f);
        const other = app();
        f.controls.trayItems = [other, f.app];
        verify(!f.grid.menuOpen);
        compare(f.frame.dropdownSurface, null);
        compare(f.menu.menuSource, null);
        compare(f.grid.selectedItem, null);
        open(f);
        f.controls.trayItems = [other];
        verify(!f.grid.menuOpen);
        f.grid.activate(f.app, false);
        compare(f.app.activations, 0);
        f.controls.trayItems = [f.app];
        open(f);
        f.app.destroy();
        wait(0);
        verify(!f.grid.menuOpen);
        compare(f.grid.selectedItem, null);
        compare(f.menu.menuSource, null);
    }
    function test_closing_root_reset_scrolling_and_details_release_menu() {
        const f = fixture();
        const height = f.frame.height;
        open(f);
        verify(f.frame.dropdownSurface !== null);
        compare(f.frame.height, height);
        f.controls.closeDropdown();
        verify(!f.grid.menuOpen);
        compare(f.frame.dropdownSurface, null);
        compare(f.menu.menuSource, null);
        open(f);
        f.controls.openDetails("vpn");
        verify(!f.grid.menuOpen);
        open(f);
        verify(f.controls.handleEscape());
        verify(!f.controls.handleEscape());
        open(f);
        f.controls.reset();
        compare(f.menu.menuSource, null);
        verify(f.controls.activeFocus);
        open(f);
        findChild(f.frame, "popupViewport").contentY = 1;
        verify(!f.grid.menuOpen);
    }
    function test_outside_press_and_pointer_return_do_not_add_keyboard_chrome() {
        const f = fixture();
        open(f);
        const list = findChild(f.menu, "trayMenuList");
        mouseClick(findChild(f.menu, "trayEntry-0"));
        verify(!f.grid.menuOpen);
        verify(f.button.activeFocus);
        verify(!f.button.visualFocus);
        open(f);
        mouseClick(testCase, 610, 20);
        verify(!f.grid.menuOpen);
        verify(f.controls.visible);
        compare(f.menu.menuSource, null);
    }
    function test_long_menu_bounded_and_icon_title_fallbacks() {
        const actions = [];
        for (let i = 0; i < 30; i++) actions.push(entry({text: "Entry " + i}));
        const f = fixture(actions);
        f.app.title = "";
        f.app.tooltipTitle = "Tooltip fallback";
        compare(f.button.Accessible.name, "Tooltip fallback");
        f.app.tooltipTitle = "";
        compare(f.button.Accessible.name, "fixture");
        f.app.id = "";
        compare(f.button.Accessible.name, "Unnamed application");
        const icon = f.button.contentItem.children[0];
        verify(icon.fallback);
        compare(icon.width, 20);
        const list = open(f);
        verify(list.contentHeight > list.height);
        const wrapper = findChild(f.menu, "trayMenuFrame");
        compare(list.parent, wrapper);
        compare(wrapper.implicitWidth, list.implicitWidth);
        compare(wrapper.implicitHeight, list.implicitHeight);
        compare(list.x, 0);
        compare(list.y, 0);
        compare(list.width, f.menu.width);
        const header = findChild(f.menu, "trayMenuHeader");
        compare(wrapper.y, header.height + Style.spacing);
        compare(list.height, Math.min(360, list.contentHeight, f.menu.maximumHeight - header.height - Style.spacing));
        compare(f.menu.implicitHeight, header.height + Style.spacing + list.height);
        const bar = list.Controls.ScrollBar.vertical;
        compare(bar.parent, wrapper);
        compare(bar.x + bar.width, list.width);
        compare(bar.y, 0);
        compare(bar.height, list.height);
        const surface = f.frame.dropdownSurface;
        const origin = surface.mapToItem(testCase, 0, 0);
        verify(origin.y >= 0 && origin.y + surface.height <= testCase.height);
        verify(list.height <= 360);
        f.controls.trayItems = [];
        verify(!f.grid.menuOpen);
        compare(f.frame.dropdownSurface, null);
        verify(f.controls.activeFocus);
    }
    function test_menu_overflow_fades_bottom_edge() {
        const actions = [];
        for (let index = 0; index < 15; ++index)
            actions.push(entry({text: "Fade entry " + index}));
        const f = fixture(actions);
        const list = open(f);
        verify(list.contentHeight > list.height);
        if (list.GraphicsInfo.api === GraphicsInfo.Software) {
            skip("Popup edge fade rendering requires the shader backend");
            return;
        }
        const fade = findChild(f.menu, "popupEdgeFadeEffect");
        verify(fade !== null);
        verify(list.layer.enabled);
        verify(!fade.fadeTop);
        verify(fade.fadeBottom);
    }
}
