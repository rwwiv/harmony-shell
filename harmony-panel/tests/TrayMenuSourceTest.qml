pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"

TestCase {
    id: testCase
    name: "TrayMenuSource"
    visible: true
    when: windowShown
    width: 640
    height: 700
    Component {
        id: entryComponent
        QtObject {
            property string text: "Fixture"
            property bool enabled: true
            property bool isSeparator: false
            property int buttonType: 0
            property int checkState: Qt.Unchecked
            property string icon: ""
            property var children: []
            property bool hasChildren: children.length > 0
            property int triggers: 0
            function triggered() { triggers++; }
        }
    }
    Component {
        id: appComponent
        QtObject {
            property string id: "fixture"
            property string title: "Fixture"
            property bool hasMenu: true
            property var menu: null
            property int status: 0
            property string icon: ""
        }
    }
    Component {
        id: hostComponent
        PanelPopupFrame {
            width: 360
            height: implicitHeight
            contentComponent: LegacyControlsMenu {
                animationsEnabled: false
                trayMenuSourceComponent: Component { TrayMenuSource {} }
            }
        }
    }
    function entry(children) {
        return createTemporaryObject(entryComponent, testCase, {children: children || []});
    }
    function test_native_source_tree_lifetimes_replacement_and_removal() {
        const leaf = entry();
        const inner = entry([leaf]);
        const outer = entry([inner]);
        const handle = entry([outer]);
        const app = createTemporaryObject(appComponent, testCase, {menu: handle});
        const host = createTemporaryObject(hostComponent, testCase);
        host.menu.trayItems = [app];
        wait(0);
        const grid = findChild(host, "controlsTrayGrid");
        grid.openMenu(app, true);
        const menu = grid.menu;
        tryCompare(menu, "entries", [outer]);
        menu.choose(outer);
        tryCompare(menu.menuSource, "depth", 1);
        menu.choose(inner);
        tryCompare(menu.menuSource, "depth", 2);
        compare(menu.entries[0], leaf);
        menu.menuSource.back();
        tryCompare(menu.menuSource, "depth", 1);
        // Replacing a remote branch retires its opener before the parent handle.
        outer.children = [];
        tryCompare(menu.menuSource, "depth", 1);
        compare(menu.entries.length, 0);
        menu.menuSource.back();
        tryCompare(menu.menuSource, "depth", 0);
        compare(menu.entries[0], outer);
        host.menu.trayItems = [];
        verify(!grid.menuOpen);
        compare(menu.menuSource, null);
        compare(host.dropdownSurface, null);
        host.menu.trayItems = [app];
        grid.openMenu(app, false);
        tryCompare(menu, "entries", [outer]);
        menu.choose(outer);
        compare(outer.triggers, 1);
        verify(!grid.menuOpen);
        compare(menu.menuSource, null);
    }
    function test_native_late_rows_navigation_and_branch_loss_cancel_motion() {
        const leaf = entry();
        const outer = entry();
        outer.hasChildren = true;
        const handle = entry([outer]);
        const app = createTemporaryObject(appComponent, testCase, {menu: handle});
        const host = createTemporaryObject(hostComponent, testCase);
        host.menu.trayItems = [app];
        wait(0);
        const grid = findChild(host, "controlsTrayGrid");
        grid.openMenu(app, true);
        host.menu.animationsEnabled = true;
        const menu = grid.menu;
        menu.choose(outer, true);
        compare(menu.menuSource.depth, 1);
        compare(menu.entries.length, 0);
        wait(150);
        compare(menu.listOpacity, 0);
        outer.children = [leaf];
        wait(35);
        verify(menu.listOpacity > 0 && menu.listOpacity < 1);
        verify(menu.listOffset > 0 && menu.listOffset < 4);
        menu.back(true);
        compare(menu.menuSource.depth, 0);
        compare(menu.listOffset, -4);
        menu.choose(outer, true);
        compare(menu.listOffset, 4);
        // Remote removal unwinds the actual adapter stack during motion.
        handle.children = [];
        compare(menu.menuSource.depth, 0);
        compare(menu.listOpacity, 1);
        compare(menu.listOffset, 0);
        handle.children = [outer];
        outer.children = [];
        menu.choose(outer, true);
        compare(menu.listOpacity, 0);
        grid.closeDropdown();
        compare(menu.menuSource, null);
        compare(menu.listOpacity, 1);
        compare(menu.listOffset, 0);
        wait(150);
        compare(menu.listOpacity, 1);
    }
}
