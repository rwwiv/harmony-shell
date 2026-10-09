import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".." as Shared
import "../PopupPalette.js" as Palette

Controls.Control {
    id: fixture
    width: 420
    height: 220
    Component {
        id: tabsComponent
        Shared.PopupTabBar {
            width: 328
            Shared.PopupTab {
                text: "Ethernet"
                secondaryText: "Primary"
                animationsEnabled: false
            }
            Shared.PopupTab {
                text: "Wi-Fi 1"
                secondaryText: "Connected"
                animationsEnabled: false
            }
            Shared.PopupTab {
                text: "Wi-Fi 2"
                secondaryText: "Off"
                animationsEnabled: false
            }
        }
    }
    TestCase {
        name: "PopupTabs"
        when: windowShown
        property var tabs
        SignalSpy {
            id: activated
            signalName: "clicked"
        }
        function init() {
            failOnWarning(/TypeError|Binding loop/);
            tabs = createTemporaryObject(tabsComponent, fixture);
            verify(tabs !== null);
            verify(waitForRendering(tabs));
            fixture.forceActiveFocus();
            mouseMove(fixture, 410, 210);
        }
        function cleanup() {
            Shared.PopupStyle.palette = Palette.defaults();
        }
        function test_selection_uses_underline_not_keyboard_fill() {
            compare(tabs.currentIndex, 0);
            for (let i = 0; i < tabs.count; ++i) {
                const tab = tabs.itemAt(i);
                fuzzyCompare(tab.width, tabs.width / 3, 0.1);
                compare(tab.background.color.a, 0);
                compare(findChild(tab, "tabSelection").visible, i === 0);
                compare(findChild(tab, "tabSelection").height, 2);
                fuzzyCompare(tab.label.mapToItem(tab, tab.label.width / 2, 0).x, tab.width / 2, 0.1);
                verify(tab.height >= 40);
                verify(tab.label.width >= tab.label.implicitWidth);
                compare(tab.Accessible.role, Accessible.PageTab);
                compare(tab.Accessible.selected, i === 0);
                compare(tab.Accessible.description, tab.secondaryText);
            }
            tabs.setCurrentIndex(2);
            verify(findChild(tabs.itemAt(2), "tabSelection").visible);
            verify(!findChild(tabs.itemAt(0), "tabSelection").visible);
            compare(tabs.itemAt(2).background.color.a, 0);
        }
        function test_pointer_clears_keyboard_focus_without_double_activation() {
            const tab = tabs.itemAt(1);
            activated.target = tab;
            activated.clear();
            tab.forceActiveFocus(Qt.TabFocusReason);
            verify(tab.visualFocus);
            verify(tab.background.color.a >= 0.8);
            mouseClick(tab, tab.width / 2, tab.height / 2);
            compare(activated.count, 1);
            compare(tabs.currentIndex, 1);
            verify(!tab.visualFocus);
            mouseMove(fixture, 410, 210);
            compare(tab.background.color.a, 0);
            verify(findChild(tab, "tabSelection").visible);
        }
        function test_labels_center_as_one_block_with_or_without_status() {
            const tab = tabs.itemAt(0);
            for (const status of ["Primary", ""]) {
                tab.secondaryText = status;
                verify(waitForRendering(tab));
                const subtitle = findChild(tab, "tabStatus");
                const top = tab.label.mapToItem(tab, 0, 0).y;
                const bottom = status ? subtitle.mapToItem(tab, 0, subtitle.height).y : tab.label.mapToItem(tab, 0, tab.label.height).y;
                fuzzyCompare((top + bottom) / 2, tab.topPadding + tab.availableHeight / 2, 0.5);
            }
        }
        function test_keyboard_selects_and_status_refresh_preserves_focus() {
            const first = tabs.itemAt(0);
            first.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Right);
            compare(tabs.currentIndex, 1);
            const second = tabs.itemAt(1);
            verify(second.activeFocus);
            const height = tabs.height;
            second.secondaryText = "Unknown";
            compare(tabs.currentIndex, 1);
            compare(tabs.itemAt(1), second);
            verify(second.activeFocus);
            compare(tabs.height, height);
            activated.target = second;
            activated.clear();
            keyClick(Qt.Key_Return);
            compare(activated.count, 1);
            compare(tabs.currentIndex, 1);
            keyClick(Qt.Key_Space);
            compare(activated.count, 2);
            compare(tabs.currentIndex, 1);
        }
        function test_palette_plain_text_and_square_rollback() {
            const tab = tabs.itemAt(0);
            const palette = JSON.parse(JSON.stringify(Palette.defaults()));
            palette.button.focus = "#554433";
            palette.button.opacity = 0.2;
            Shared.PopupStyle.palette = palette;
            tab.forceActiveFocus(Qt.TabFocusReason);
            compare(tab.background.color, Shared.PopupStyle.translucent("#554433", 0.8));
            tab.text = "<b>Network</b>";
            compare(tab.label.textFormat, Text.PlainText);
            compare(tab.label.text, "<b>Network</b>");
            tab.cornerScale = 0;
            compare(tab.background.radius, 0);
            compare(findChild(tab, "tabSelection").radius, 0);
        }
    }
}
