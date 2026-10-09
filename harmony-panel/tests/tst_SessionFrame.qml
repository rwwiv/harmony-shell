pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components" as Shared
import "../components/PanelStyle.js" as Style
import "../components/PopupPalette.js" as PopupPalette
import "../Settings.js" as Settings
import "../components/ActionCatalogue.js" as Catalogue

Item {
    id: fixture
    width: 400
    height: 300
    SessionFrame {
        id: frame
        contentComponent: Item {
            implicitHeight: 100
        }
    }
    Shared.PanelPopupFrame {
        id: popover
    }
    QtObject {
        id: fake
        property bool busy: false
        property bool checking: false
        property string errorText: ""
        property int calls: 0
        readonly property var context: ({
                commands: {
                    "system-lock": true,
                    "systemctl": true,
                    "system-logout": true,
                    "system-reboot": true,
                    "system-shutdown": true
                },
                features: {
                    suspend: true
                }
            })
        readonly property var rows: Catalogue.all().filter(row => row.category === "Session").map(row => Catalogue.describe(row.id, context))
        function refresh() {
        }
        function activate(id, confirmed) {
            calls++;
            return false;
        }
    }
    Component {
        id: menuFrame
        SessionFrame {
            animationsEnabled: false
            contentComponent: SessionMenu {
                controller: fake
            }
        }
    }
    TestCase {
        name: "SessionFrame"
        when: windowShown
        function cleanup() {
            Shared.PopupStyle.palette = PopupPalette.defaults();
        }
        function test_production_menu_labels_and_targets_stay_inside_frame_data() {
            return [
                {
                    tag: "normal",
                    long: false
                },
                {
                    tag: "long-label",
                    long: true
                }
            ];
        }
        function test_production_menu_labels_and_targets_stay_inside_frame(data) {
            const host = createTemporaryObject(menuFrame, fixture);
            const menu = host.menu;
            if (data.long)
                findChild(menu, "session.shutdown").text = "Shut down this computer after saving your work";
            verify(waitForRendering(host));
            compare(host.width, 360);
            compare(menu.width, 320);
            const upper = ["lock", "suspend"].map(id => findChild(menu, "session." + id));
            const lower = ["logout", "restart", "shutdown"].map(id => findChild(menu, "session." + id));
            compare(upper[0].height, upper[1].height);
            compare(lower[0].height, lower[1].height);
            compare(lower[0].height, lower[2].height);
            verify(upper[0].height >= Style.sessionCommandHeight);
            verify(lower[0].height >= Style.sessionPrimaryCommandHeight);
            for (const button of upper.concat(lower)) {
                const point = button.mapToItem(host, 0, 0);
                verify(point.x >= 20 && point.y >= 20);
                verify(point.x + button.width <= host.width - 20 + 0.01);
                verify(point.y + button.height <= host.height - 20 + 0.01);
                const label = button.label;
                const bounds = label.mapToItem(button, 0, 0);
                verify(bounds.x >= 0 && bounds.y >= 0);
                verify(bounds.x + label.width <= button.width);
                verify(bounds.y + label.height <= button.height);
                verify(label.contentWidth <= label.width + 1);
                verify(label.contentHeight <= label.height + 1);
            }
            if (data.long)
                verify(lower[2].label.lineCount > 1);
            menu.choose(fake.rows.find(row => row.id === "session.shutdown"), Qt.TabFocusReason);
            menu.confirmation = "Shut down this computer after saving your work in every open application?";
            verify(waitForRendering(host));
            const header = findChild(menu, "sessionHeader");
            verify(header.lineCount > 1);
            verify(header.contentHeight <= header.height + 1);
            const cancel = findChild(menu, "sessionCancel");
            const confirm = findChild(menu, "sessionConfirm");
            verify(cancel.activeFocus);
            compare(cancel.height, confirm.height);
            compare(confirm.mapToItem(host, confirm.width, 0).x, 340);
            compare(cancel.mapToItem(host, 0, cancel.height).y, host.height - 20);
            compare(fake.calls, 0);
        }
        function test_live_rgb_with_independent_session_alpha_data() {
            return [
                {
                    tag: "configured",
                    color: "#203040",
                    opacity: 0.96
                },
                {
                    tag: "changed",
                    color: "#806040",
                    opacity: 0.40
                }
            ];
        }
        function test_live_rgb_with_independent_session_alpha(data) {
            const result = Settings.parse(JSON.stringify({
                appearance: {
                    popup: {
                        surface: {
                            color: data.color,
                            opacity: data.opacity
                        },
                        edge: {
                            color: "#abcdef",
                            opacity: 0.24
                        },
                        shadow: {
                            color: "#123456",
                            opacity: 0.18
                        }
                    }
                }
            }));
            verify(!result.error);
            Shared.PopupStyle.palette = result.snapshot.appearance.popup;
            const base = Qt.color(data.color);
            fuzzyCompare(frame.color.r, base.r, 0.005);
            fuzzyCompare(frame.color.g, base.g, 0.005);
            fuzzyCompare(frame.color.b, base.b, 0.005);
            compare(frame.color.a, 1);
            compare(popover.color, Shared.PopupStyle.popupSurface);
            fuzzyCompare(popover.color.a, data.opacity, 0.005);
            fuzzyCompare(Shared.PopupStyle.osdSurface.a, 0.75, 0.005);
            compare(frame.border.color, Shared.PopupStyle.popupEdge);
            compare(findChild(frame, "popupShadow").color, Shared.PopupStyle.popupShadow);
            compare(frame.width, Style.popupWidth);
            compare(frame.opacity, 1);
            compare(frame.loadedContent.opacity, 1);
        }
        function test_scrollbar_only_appears_for_overflow() {
            const bar = findChild(frame, "popupScrollBar");
            verify(bar !== null);
            frame.height = frame.implicitHeight;
            mouseMove(frame, frame.width - 4, 40);
            bar.active = true;
            compare(bar.visible, false, "hover cannot reveal scrollbar when content fits");
            frame.height = 80;
            tryCompare(bar, "visible", true);
            frame.height = frame.implicitHeight;
            tryCompare(bar, "visible", false);
        }
        function test_default_background_without_fading_content() {
            compare(frame.width, 360);
            compare(frame.contentPadding, Style.sessionOuterInset);
            compare(frame.loadedContent.width, 320);
            compare(frame.loadedContent.mapToItem(frame, 0, 0).x, Style.sessionOuterInset);
            compare(frame.loadedContent.mapToItem(frame, 0, 0).y, Style.sessionOuterInset);
            compare(frame.loadedContent.mapToItem(frame, frame.loadedContent.width, 0).x, frame.width - Style.sessionOuterInset);
            compare(frame.implicitHeight, frame.loadedContent.implicitHeight + 2 * Style.sessionOuterInset);
            compare(frame.color.a, 1);
            const base = Qt.lighter(Qt.color("#1c1917"), 1.18);
            fuzzyCompare(frame.color.r, base.r, 0.005);
            fuzzyCompare(frame.color.g, base.g, 0.005);
            fuzzyCompare(frame.color.b, base.b, 0.005);
            compare(frame.opacity, 1);
            compare(frame.radius, 8);
            compare(frame.border.width, 1);
            fuzzyCompare(frame.border.color.a, 0.10, 0.005);
        }
    }
}
