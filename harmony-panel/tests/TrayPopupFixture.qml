// Copied beside production popups and FakePanelWindow, never a desktop surface.
// qmllint disable import unqualified unused-imports
pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import Quickshell.Wayland
import "."
import "components"

TestCase {
    id: tests
    name: "TrayPopup"
    when: true
    visible: true
    width: 1000
    height: 800
    Component {
        id: vpnMenuComponent
        VpnMenu {
            controller: VpnPanelFixture {}
        }
    }
    Component {
        id: fixtureComponent
        Item {
            id: fixture
            width: 1000
            height: 800
            readonly property alias popup: sharedPopup
            readonly property alias child: connectivityPopup
            readonly property alias app: app
            readonly property alias bluetooth: bluetoothDetails
            property bool trayMode: true
            property int dndActions: 0
            QtObject {
                id: app
                property string id: "fixture"
                property string title: "Fixture"
                property string icon: ""
                property bool hasMenu: true
                property var menu: ({})
                property int status: 0
                property bool onlyMenu: false
                property int activations: 0
                function activate() { activations++; }
            }
            FakePanelWindow {
                id: bar
                implicitWidth: 1000
                implicitHeight: 36
            }
            PanelPopover {
                id: sharedPopup
                panelWindow: bar
                placement: "top"
                childPopup: connectivityPopup
                contentComponent: fixture.trayMode ? trayContent : controlsContent
            }
            Component {
                id: trayContent
                TrayStrip {
                    items: [app]
                    onActivated: sharedPopup.close()
                    onEmptied: sharedPopup.cancelMapping()
                    menuSourceComponent: Component {
                        Item {
                            property var menu: null
                            property var entries: []
                            property int depth: 0
                            property string heading: ""
                        }
                    }
                }
            }
            Component {
                id: controlsContent
                LegacyControlsMenu {
                    dndEnabled: false
                    onDndToggleRequested: fixture.dndActions++
                    trayItems: [app]
                    trayMenuSourceComponent: Component {
                        Item {
                            property var menu: null
                            property var entries: []
                            property int depth: 0
                            property string heading: ""
                        }
                    }
                }
            }
            ConnectivityPopover {
                id: connectivityPopup
                // FakePanelWindow is an Item: native margins do not position it.
                x: 450
                parentPopup: sharedPopup
            }
            Component { id: bluetoothDetails; Item { implicitHeight: 80 } }
            Component {
                id: tailscaleDetails
                Item {
                    implicitHeight: 120
                    property int actions: 0
                    PopupActionRow {
                        objectName: "childAction"
                        width: parent.width
                        text: "Fixture action"
                        onClicked: parent.actions++
                    }
                }
            }
            // PRODUCTION_MENU_CONNECTIONS
        }
    }
    function fixture(controls = false) {
        const f = createTemporaryObject(fixtureComponent, tests, {trayMode: !controls});
        f.popup.open();
        tryCompare(f.popup, "presentationOpacity", 1);
        return f;
    }
    function grid(f) { return f.trayMode ? f.popup.menu : findChild(f.popup.menu, "controlsTrayGrid"); }
    function openTray(f) {
        grid(f).openMenu(f.app, true);
        tryCompare(grid(f), "menuOpen", true);
        verify(f.popup.mask.regions[0].item !== null);
    }
    function cleanup() {
        console.info("TRAY_POPUP_TEST", qtest_results.functionName, qtest_results.failed ? "FAIL" : "PASS");
    }
    function cleanupTestCase() {
        console.info("TRAY_POPUP_RESULTS", qtest_results.passCount, qtest_results.failCount, qtest_results.skipCount);
    }
    function test_dismissal_clears_handles_mask_and_focus_before_fade() {
        const f = fixture();
        openTray(f);
        const nativeSize = Qt.size(f.popup.width, f.popup.height);
        f.popup.close();
        verify(f.popup.visible);
        verify(!f.popup.opened);
        verify(!grid(f).menuOpen);
        compare(grid(f).menu.menuSource, null);
        compare(f.popup.mask.regions[0].item, null);
        const gate = f.popup.mask.regions[f.popup.mask.regions.length - 1];
        compare(gate.width, 0);
        compare(gate.height, 0);
        compare(f.popup.keyboardFocus, WlrKeyboardFocus.None);
        compare(Qt.size(f.popup.width, f.popup.height), nativeSize);
    }
    function test_tray_and_connectivity_navigation_keep_root_and_hosts() {
        const f = fixture(true);
        const nativeSize = Qt.size(f.popup.width, f.popup.height);
        f.popup.menu.openDetails("vpn");
        verify(f.child.opened);
        f.trayMode = true;
        const menu = f.popup.menu;
        openTray(f);
        verify(!f.child.opened);
        compare(f.popup.menu, menu);
        grid(f).closeDropdown();
        f.child.open(f.bluetooth, grid(f).cellAt(0));
        verify(f.child.opened);
        verify(!grid(f).menuOpen);
        compare(f.popup.mask.regions[0].item, null);
        f.child.close(true);
        verify(f.child.origin.focus);
        compare(f.popup.menu, menu);
        compare(Qt.size(f.popup.width, f.popup.height), nativeSize);
    }
    function test_last_departure_releases_union_and_unmaps_without_fade() {
        const f = fixture();
        openTray(f);
        f.popup.menu.items = [];
        compare(f.popup.mask.regions[0].item, null);
        compare(grid(f).menu.menuSource, null);
        verify(!f.popup.visible && !f.child.visible);
        verify(!f.popup.opened);
        compare(f.popup.presentationOpacity, 0);
    }
    function test_escape_closes_app_menu_before_control_center() {
        const f = fixture();
        openTray(f);
        findChild(grid(f).menu, "trayMenuList").forceActiveFocus();
        keyClick(Qt.Key_Escape);
        verify(!grid(f).menuOpen);
        verify(f.popup.opened);
        compare(f.popup.mask.regions[0].item, null);
        keyClick(Qt.Key_Escape);
        verify(!f.popup.opened);
        compare(f.popup.keyboardFocus, WlrKeyboardFocus.None);
    }
    function test_parent_action_closes_child_without_consuming_click() {
        const f = fixture(true);
        f.popup.menu.openDetails("vpn");
        tryCompare(f.child, "presentationOpacity", 1);
        const target = findChild(f.popup.menu, "dndToggle");
        mouseClick(target, target.width / 2, target.height / 2);
        compare(f.dndActions, 1);
        verify(!f.child.opened, "Parent button click must dismiss child");
        verify(f.popup.opened);
        compare(f.child.keyboardFocus, WlrKeyboardFocus.None);
        const gate = f.child.mask.regions[f.child.mask.regions.length - 1];
        compare(gate.width, 0);
        compare(gate.height, 0);
    }
    function test_child_interior_keeps_group_open() {
        const f = fixture(true);
        f.popup.menu.openDetails("vpn");
        tryCompare(f.child, "presentationOpacity", 1);
        const target = findChild(f.child.menu, "childAction");
        mouseClick(target, target.width / 2, target.height / 2);
        compare(f.child.menu.actions, 1);
        verify(f.child.opened && f.popup.opened);
    }
    function test_parent_background_closes_child_data() {
        return [
            { tag: "left", button: Qt.LeftButton },
            { tag: "right", button: Qt.RightButton },
            { tag: "middle", button: Qt.MiddleButton }
        ];
    }
    function test_parent_background_closes_child(data) {
        const f = fixture(true);
        f.popup.menu.openDetails("bluetooth");
        tryCompare(f.child, "presentationOpacity", 1);
        const frame = f.popup.mask.item;
        mouseClick(frame, 4, 4, data.button);
        verify(!f.child.opened);
        verify(f.popup.opened);
        compare(f.dndActions, 0);
    }
    function test_chevron_click_opens_and_switches_child() {
        const f = fixture(true);
        for (const tile of ["vpnTile", "bluetoothTile"]) {
            const target = findChild(f.popup.menu, tile).detailsButton;
            mouseClick(target, target.width / 2, target.height / 2);
            tryCompare(f.child, "presentationOpacity", 1);
            verify(f.child.opened && f.popup.opened);
            compare(f.child.origin, target);
        }
    }
    function test_escape_child_first_restores_origin_focus() {
        const f = fixture(true);
        f.popup.menu.openDetails("vpn");
        tryCompare(f.child, "presentationOpacity", 1);
        f.child.frame.forceActiveFocus();
        keyClick(Qt.Key_Escape);
        verify(!f.child.opened);
        verify(f.popup.opened);
        verify(f.child.origin.activeFocus);
        keyClick(Qt.Key_Escape);
        verify(!f.popup.opened);
    }
    function test_vpn_dropdown_joins_child_mask_and_closes_before_child() {
        const f = fixture(true);
        const trigger = findChild(f.popup.menu, "vpnTile").detailsButton;
        f.child.open(vpnMenuComponent, trigger);
        tryCompare(f.child, "presentationOpacity", 1);
        const menu = f.child.menu;
        const nativeSize = Qt.size(f.child.width, f.child.height);
        const selector = findChild(menu, "exitNodeChooser");
        mouseClick(selector.field, selector.field.width / 2, selector.field.height / 2);
        tryCompare(menu, "choosingExit", true);
        verify(menu.dropdownSurface !== null);
        compare(f.child.mask.regions[0].item, menu.dropdownSurface);
        compare(f.child.frame.dropdownSurface, menu.dropdownSurface);
        compare(Qt.size(f.child.width, f.child.height), nativeSize);
        keyClick(Qt.Key_Escape);
        tryCompare(menu, "choosingExit", false);
        compare(f.child.mask.regions[0].item, null);
        verify(f.child.opened && f.popup.opened);
        verify(selector.field.activeFocus);
        keyClick(Qt.Key_Escape);
        verify(!f.child.opened);
        verify(f.popup.opened);
        verify(trigger.activeFocus);
    }
    function test_root_close_releases_vpn_dropdown_before_retained_fade() {
        const f = fixture(true);
        f.child.open(vpnMenuComponent, findChild(f.popup.menu, "vpnTile").detailsButton);
        tryCompare(f.child, "presentationOpacity", 1);
        f.child.menu.advanced = true;
        f.child.menu.choosingAccount = true;
        tryVerify(() => f.child.menu.dropdownSurface !== null);
        compare(f.child.mask.regions[0].item, f.child.menu.dropdownSurface);
        f.popup.close();
        verify(!f.child.opened);
        verify(!f.child.menu.choosingAccount);
        compare(f.child.mask.regions[0].item, null);
        const bounds = f.child.mask.regions[f.child.mask.regions.length - 1];
        compare(bounds.width, 0);
        compare(bounds.height, 0);
        compare(f.child.keyboardFocus, WlrKeyboardFocus.None);
    }
    function test_activation_closes_strip_but_menu_only_keeps_it_open() {
        const f = fixture();
        f.app.onlyMenu = true;
        grid(f).activate(f.app, true);
        verify(f.popup.opened && grid(f).menuOpen);
        compare(f.app.activations, 0);
        f.app.onlyMenu = false;
        grid(f).activate(f.app, true);
        compare(f.app.activations, 1);
        verify(!f.popup.opened && !grid(f).menuOpen);
    }
}
