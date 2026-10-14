pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../Tray.js" as Tray

TestCase {
    id: testCase
    name: "TrayModel"
    visible: true
    when: windowShown
    width: 400
    height: 200

    Component {
        id: fakeItem
        QtObject {
            property string id: "fixture"
            property string title: ""
            property string tooltipTitle: ""
            property string tooltipDescription: ""
            property string icon: ""
            property int status: 0
            property bool onlyMenu: false
            property bool hasMenu: false
            property var menu: null
            property int activations: 0
            function activate() {
                activations++;
            }
        }
    }
    Component {
        id: gridComponent
        TrayGrid {
            width: 360
            height: implicitHeight
            animationsEnabled: false
        }
    }
    function app(properties) {
        return createTemporaryObject(fakeItem, testCase, properties || {});
    }
    function grid(items) {
        const result = createTemporaryObject(gridComponent, testCase, {
            items: items
        });
        verify(result);
        wait(0);
        return result;
    }
    function compareSlots(actual, expected) {
        compare(actual.length, expected.length);
        for (let i = 0; i < expected.length; ++i)
            compare(actual[i], expected[i]);
    }
    function test_table_tooltip_lines_data() {
        return [
            {
                tag: "Kolide",
                id: "1",
                title: "",
                tooltipTitle: "Kolide - Device Status: All Good",
                onlyMenu: true,
                expected: "Kolide - Device Status: All Good"
            },
            {
                tag: "1Password",
                id: "1Password_status_icon_1",
                title: "",
                tooltipTitle: "1Password",
                onlyMenu: false,
                expected: "1Password"
            },
            {
                tag: "Slack",
                id: "chrome_status_icon_1",
                title: "",
                tooltipTitle: "You have 5 notifications",
                onlyMenu: false,
                expected: "You have 5 notifications"
            },
            {
                tag: "Claude",
                id: "Claude_status_icon_1",
                title: "",
                tooltipTitle: "Claude",
                onlyMenu: false,
                expected: "Claude"
            },
            {
                tag: "Fleet Desktop",
                id: "Fleet Desktop",
                title: "Fleet Desktop",
                tooltipTitle: "Fleet Desktop",
                onlyMenu: true,
                expected: "Fleet Desktop"
            },
            {
                tag: "OpenChamber",
                id: "OpenChamber_status_icon_1",
                title: "",
                tooltipTitle: "OpenChamber — 20 sessions · 1 awaiting approval, 1 unread",
                onlyMenu: false,
                expected: "OpenChamber — 20 sessions · 1 awaiting approval, 1 unread"
            },
            {
                tag: "Tailscale",
                id: "tailscale",
                title: "Disconnected",
                tooltipTitle: "",
                onlyMenu: true,
                expected: "Disconnected"
            }
        ];
    }
    function test_table_tooltip_lines(data) {
        const item = app({
            id: data.id,
            title: data.title,
            tooltipTitle: data.tooltipTitle,
            onlyMenu: data.onlyMenu
        });
        compare(Tray.tooltip(item), data.expected);
        compare(Tray.title(item), data.expected);
    }
    function test_tooltip_first_and_legacy_title_first() {
        const item = app({
            title: "Title",
            tooltipTitle: "Tooltip"
        });
        compare(Tray.tooltip(item), "Tooltip");
        compare(Tray.title(item), "Title");
    }
    function test_tooltip_fallbacks() {
        const item = app({
            title: "Title",
            tooltipTitle: "Tooltip"
        });
        compare(Tray.tooltip(item), "Tooltip");
        item.tooltipTitle = "";
        compare(Tray.tooltip(item), "Title");
        item.title = "";
        compare(Tray.tooltip(item), "fixture");
        item.id = "";
        compare(Tray.tooltip(item), "Unnamed application");
        compare(Tray.tooltip(null), "Application unavailable");
    }
    function test_title_only_disconnected_is_the_value() {
        compare(Tray.tooltip(app({
            title: "Disconnected",
            id: "tailscale",
            onlyMenu: true
        })), "Disconnected");
    }
    function test_description_is_literal_and_empty_without_text() {
        compare(Tray.description(app({
            tooltipDescription: "<b>x</b>"
        })), "<b>x</b>");
        compare(Tray.description(app()), "");
        compare(Tray.description(null), "");
    }
    function test_accessible_description_data() {
        return [
            {
                tag: "passive",
                status: 0,
                onlyMenu: false,
                failure: "",
                expected: "Passive. Press Menu or Shift+F10 for its menu"
            },
            {
                tag: "active-menu",
                status: 1,
                onlyMenu: true,
                failure: "",
                expected: "Active. Opens its menu"
            },
            {
                tag: "attention",
                status: 2,
                onlyMenu: false,
                failure: "Activation failed",
                expected: "Needs attention. Press Menu or Shift+F10 for its menu. Activation failed"
            },
            {
                tag: "attention-menu",
                status: 2,
                onlyMenu: true,
                failure: "No application menu available",
                expected: "Needs attention. Opens its menu. No application menu available"
            },
            {
                tag: "unknown",
                status: -1,
                onlyMenu: false,
                failure: "",
                expected: "Status unavailable. Press Menu or Shift+F10 for its menu"
            }
        ];
    }
    function test_accessible_description(data) {
        const text = Tray.accessibleDescription(app({
            status: data.status,
            onlyMenu: data.onlyMenu
        }), data.failure);
        compare(text, data.expected);
        compare(text.split("Needs attention").length - 1, data.status === 2 ? 1 : 0);
        if (data.failure)
            compare(text.split(data.failure).length - 1, 1);
    }
    function test_attention_counts_and_module_description() {
        compare(Tray.attentionCount(null), 0);
        compare(Tray.moduleDescription([]), "0 apps");
        const first = app({
            status: 0
        });
        const second = app({
            status: 1
        });
        compare(Tray.moduleDescription([first]), "1 app");
        compare(Tray.attentionCount([null, first, second]), 0);
        compare(Tray.moduleDescription([first, second]), "2 apps");
        first.status = 2;
        compare(Tray.attentionCount([first, second]), 1);
        compare(Tray.moduleDescription([first]), "1 app · 1 needs attention");
        compare(Tray.moduleDescription([first, second]), "2 apps · 1 needs attention");
        second.status = 2;
        compare(Tray.attentionCount([first, second]), 2);
        compare(Tray.moduleDescription([first, second]), "2 apps · 2 need attention");
        const seven = [first, second, app(), app(), app(), app(), app()];
        compare(Tray.moduleDescription(seven), "7 apps · 2 need attention");
        second.status = 1;
        compare(Tray.moduleDescription(seven), "7 apps · 1 needs attention");
        first.status = 0;
        compare(Tray.moduleDescription(seven), "7 apps");
    }
    function test_initial_inventory_order_and_all_statuses() {
        const items = [app({
                id: "z",
                status: 0
            }), app({
                id: "a",
                status: 1
            }), app({
                status: 2
            }), app({
                status: -1
            })];
        compareSlots(Tray.slots([], [null].concat(items), false), items);
    }
    function test_arrival_appends_despite_comparator_order_and_does_not_mutate() {
        const first = app({
            id: "m"
        });
        const second = app({
            id: "z"
        });
        const arrival = app({
            id: "a"
        });
        const previous = [first, second];
        const items = [arrival, second, first];
        compareSlots(Tray.slots(previous, items, false), [first, second, arrival]);
        compareSlots(previous, [first, second]);
        compareSlots(items, [arrival, second, first]);
    }
    function test_unfrozen_departure_closes_gap() {
        const first = app();
        const departed = app();
        const last = app();
        compareSlots(Tray.slots([first, departed, last], [last, first], false), [first, last]);
    }
    function test_frozen_gap_arrival_and_thaw() {
        const first = app();
        const departed = app();
        const last = app();
        const arrival = app();
        const previous = [first, departed, last];
        const items = [arrival, last, first];
        const held = Tray.slots(previous, items, true);
        compareSlots(held, [first, null, last]);
        compareSlots(Tray.slots(held, items, true), [first, null, last]);
        compareSlots(Tray.slots(held, items, false), [first, last, arrival]);
        compareSlots(previous, [first, departed, last]);
        compareSlots(items, [arrival, last, first]);
    }
    function test_duplicate_ids_are_distinct_objects() {
        const first = app({
            id: "chrome_status_icon_1"
        });
        const second = app({
            id: "chrome_status_icon_1"
        });
        compareSlots(Tray.slots([], [first, second], false), [first, second]);
        compareSlots(Tray.slots([first, second], [second, first], false), [first, second]);
        compareSlots(Tray.slots([first, second], [second], true), [null, second]);
    }
    function test_last_departure_is_not_frozen() {
        compareSlots(Tray.slots([app()], [], true), []);
        compareSlots(Tray.slots([null], null, false), []);
    }
    function test_destroyed_departure_releases_slot_before_thaw() {
        const first = app();
        const departed = app();
        let held = Tray.slots([first, departed], [first], true);
        departed.destroy();
        wait(0);
        compareSlots(held, [first, null]);
        held = Tray.slots(held, [first], false);
        compareSlots(held, [first]);
    }
    function test_model_inventory_replacement_preserves_delegates_and_focus() {
        const first = app({
            id: "m",
            title: "Title",
            tooltipTitle: "Tooltip"
        });
        const second = app({
            id: "z"
        });
        const arrival = app({
            id: "a"
        });
        const view = grid([first, second]);
        const firstCell = findChild(view, "trayGridApp-0");
        const secondCell = findChild(view, "trayGridApp-1");
        firstCell.forceActiveFocus(Qt.TabFocusReason);
        verify(firstCell.activeFocus);
        view.items = [second, first];
        wait(0);
        compareSlots(view.visibleItems, [first, second]);
        compare(findChild(view, "trayGridApp-0"), firstCell);
        compare(findChild(view, "trayGridApp-1"), secondCell);
        verify(firstCell.activeFocus);
        view.items = [arrival, first, second];
        wait(0);
        compareSlots(view.visibleItems, [first, second, arrival]);
        compare(findChild(view, "trayGridApp-0"), firstCell);
        compare(findChild(view, "trayGridApp-1"), secondCell);
        verify(firstCell.activeFocus);
        compare(firstCell.text, "Title");
        compare(firstCell.contentItem.children[0].width, 20);
        compare(view.frozen, false);
    }
    function test_model_departure_closes_gap_preserving_surviving_delegate() {
        const first = app();
        const departed = app();
        const last = app();
        const view = grid([first, departed, last]);
        const lastCell = findChild(view, "trayGridApp-2");
        lastCell.forceActiveFocus(Qt.TabFocusReason);
        view.items = [last, first];
        wait(0);
        compareSlots(view.visibleItems, [first, last]);
        compare(findChild(view, "trayGridApp-1"), lastCell);
        compare(lastCell.modelData, last);
        verify(lastCell.activeFocus);
        view.items = [];
        wait(0);
        compareSlots(view.visibleItems, []);
        verify(!view.visible);
        compare(view.implicitHeight, 0);
    }
    function test_model_duplicate_ids_and_destroyed_departure() {
        const first = app({
            id: "chrome_status_icon_1"
        });
        const departed = app({
            id: "chrome_status_icon_1"
        });
        const view = grid([first, departed]);
        const firstCell = findChild(view, "trayGridApp-0");
        compareSlots(view.visibleItems, [first, departed]);
        view.items = [first];
        departed.destroy();
        wait(0);
        compareSlots(view.visibleItems, [first]);
        compare(findChild(view, "trayGridApp-0"), firstCell);
        view.activate(first);
        compare(first.activations, 1);
    }
}
