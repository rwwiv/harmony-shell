import QtQuick
import QtTest
import ".."
import "../PopupPlacement.js" as PopupPlacement

TestCase {
    id: testCase
    name: "PopupCoordinator"
    QtObject {
        id: popup
        property bool visible: false
        property bool opened: false
        property int opens: 0
        property int closes: 0
        function open() {
            visible = true;
            opened = true;
            if (coordinator.activeKind === "battery")
                testCase.verify(power.active, "Power activation must precede menu reset/refresh");
            opens++;
        }
        function close() {
            visible = false;
            opened = false;
            closes++;
        }
        function cancelMapping() {
            visible = false;
            opened = false;
        }
    }
    QtObject {
        id: output
    }
    QtObject {
        id: microphone
    }
    QtObject {
        id: host
        property var selectedControl: null
        readonly property alias popup: popup
        readonly property var bar: output
    }
    QtObject {
        id: otherHost
        property var selectedControl: null
        readonly property var popup: otherPopup
        readonly property var bar: microphone
    }
    QtObject {
        id: otherPopup
        property bool visible: false
        property bool opened: false
        function open() {
            testCase.verify(!popup.visible, "Old surface must close before new surface opens");
            visible = true;
            opened = true;
        }
        function close() {
            visible = false;
            opened = false;
        }
        function cancelMapping() {
            visible = false;
            opened = false;
        }
    }
    QtObject {
        id: power
        readonly property bool active: coordinator.visible && coordinator.activeKind === "battery"
    }
    PopupCoordinator {
        id: coordinator
    }
    QtObject {
        id: history
        property bool shown: true
        property int scrollPosition: 120
        function close() {
            shown = false;
            scrollPosition = 0;
        }
    }
    function test_panel_popup_keeps_notification_history_open_and_scrolled() {
        coordinator.notificationList = history;
        history.shown = true;
        history.scrollPosition = 120;
        coordinator.toggle(host, sectionButton, "controls");
        verify(coordinator.visible);
        verify(history.shown);
        compare(history.scrollPosition, 120);
        coordinator.dismiss();
        verify(history.shown);
        compare(history.scrollPosition, 120);
        coordinator.notificationList = null;
    }
    Item {
        id: section
        property string popupAlignment: "left"
        Item {
            Item {
                id: sectionButton
            }
            Item {
                id: overrideButton
                property string popupAlignment: "center"
            }
        }
    }
    readonly property string inheritedAlignment: PopupPlacement.alignmentFor(sectionButton)

    function test_section_alignment_cascades_and_button_overrides() {
        section.popupAlignment = "left";
        compare(inheritedAlignment, "left");
        compare(PopupPlacement.alignmentFor(overrideButton), "center");
        section.popupAlignment = "right";
        compare(inheritedAlignment, "right");
        compare(PopupPlacement.alignmentFor(overrideButton), "center");
        compare(PopupPlacement.alignmentFor(null), "right");
        compare(PopupPlacement.alignmentFor(testCase), "right");
    }

    function test_alignment_matches_trigger_and_clamps_on_each_screen() {
        const popupWidth = 360;
        const triggerWidth = 84;
        for (const screenWidth of [320, 376, 800, 1536, 1920, 2880]) {
            for (const alignment of ["left", "center", "right"]) {
                for (const triggerLeft of [-100, 0, (screenWidth - triggerWidth) / 2, screenWidth - triggerWidth, screenWidth + 100]) {
                    const idealLeft = alignment === "left" ? triggerLeft : alignment === "center" ? triggerLeft + (triggerWidth - popupWidth) / 2 : triggerLeft + triggerWidth - popupWidth;
                    const top = PopupPlacement.belowTopBar(screenWidth, screenWidth, 0, triggerLeft + triggerWidth, popupWidth, 36, 0, 12, triggerWidth, alignment);
                    const bottom = PopupPlacement.aboveBottomBar(screenWidth, 1080, screenWidth, 36, 0, 0, 0, true, true, triggerLeft + triggerWidth, popupWidth, 640, 12, triggerWidth, alignment);
                    compare(top.right, bottom.right);
                    compare(top.top, 48);
                    compare(bottom.bottom, 48);
                    if (screenWidth < popupWidth + 16) {
                        compare(top.right, 8);
                    } else {
                        const actualLeft = screenWidth - top.right - popupWidth;
                        compare(actualLeft, Math.max(8, Math.min(screenWidth - popupWidth - 8, idealLeft)));
                        if (alignment === "center" && triggerLeft === (screenWidth - triggerWidth) / 2)
                            compare(actualLeft + popupWidth / 2, screenWidth / 2);
                    }
                }
            }
        }
    }

    function init() {
        coordinator.dismiss();
        coordinator.hosts = [];
        popup.visible = false;
        popup.opened = false;
        popup.opens = 0;
        popup.closes = 0;
        coordinator.current = null;
    }

    function test_switching_modules_keeps_one_surface_open() {
        coordinator.toggle(host, output, "output");
        verify(popup.visible);
        compare(coordinator.current, output);
        coordinator.toggle(host, microphone, "microphone");
        verify(popup.visible);
        compare(coordinator.current, microphone);
        compare(popup.closes, 0);
        coordinator.toggle(host, microphone, "microphone");
        verify(!popup.visible);
        compare(popup.closes, 1);
        compare(coordinator.current, null);
        compare(host.selectedControl, microphone);
    }

    function test_outside_dismissal_closes_current_surface() {
        coordinator.toggle(host, output, "output");
        coordinator.dismiss();
        verify(!popup.visible);
        compare(coordinator.owner, null);
        compare(coordinator.current, null);
        compare(coordinator.activeKind, "");
    }

    function test_transfer_ignores_stale_clear_and_cleanup() {
        coordinator.registerHost(host);
        coordinator.registerHost(otherHost);
        coordinator.registerHost(host);
        compare(coordinator.bars.length, 2);
        compare(coordinator.bars[0], output);
        compare(coordinator.bars[1], microphone);
        coordinator.toggle(host, output, "battery");
        verify(power.active);
        coordinator.toggle(otherHost, microphone, "microphone");
        verify(!power.active);
        verify(!popup.visible);
        verify(otherPopup.visible);
        coordinator.dismiss(host);
        compare(coordinator.owner, otherHost);
        verify(otherPopup.visible);
        coordinator.unregisterHost(host);
        compare(coordinator.owner, otherHost);
        compare(coordinator.bars.length, 1);
        coordinator.unregisterHost(otherHost);
        compare(coordinator.owner, null);
        compare(coordinator.current, null);
        verify(!otherPopup.visible);
        compare(coordinator.bars.length, 0);
    }

    function test_battery_switch_and_visibility_gate() {
        coordinator.toggle(host, output, "battery");
        verify(power.active);
        coordinator.toggle(host, microphone, "microphone");
        verify(!power.active);
        compare(popup.closes, 0);
        coordinator.toggle(host, output, "battery");
        popup.visible = false;
        popup.opened = false;
        verify(!power.active);
        coordinator.dismiss(host);
        compare(coordinator.activeKind, "");
    }

    function test_controls_transfer_between_monitors_data() {
        return [
            {
                tag: "controls",
                kind: "controls"
            },
            {
                tag: "calendar",
                kind: "calendar"
            }
        ];
    }
    function test_controls_transfer_between_monitors(data) {
        coordinator.registerHost(host);
        coordinator.registerHost(otherHost);
        coordinator.toggle(host, output, data.kind);
        verify(popup.visible);
        coordinator.toggle(otherHost, microphone, data.kind);
        verify(!popup.visible && otherPopup.visible);
        compare(coordinator.activeKind, data.kind);
        compare(coordinator.owner, otherHost);
        coordinator.dismiss(host);
        verify(otherPopup.visible);
        coordinator.toggle(otherHost, microphone, data.kind);
        verify(!otherPopup.visible);
    }

    function test_menu_follows_module_for_small_and_full_width_bars() {
        const small = PopupPlacement.aboveBottomBar(1920, 1080, 84, 36, 0, 12, 12, false, true, 76, 420, 208, 12);
        compare(small.right, 20);
        compare(small.bottom, 60);
        const full = PopupPlacement.aboveBottomBar(1920, 1080, 1920, 36, 0, 0, 0, true, true, 1800, 420, 208, 12);
        compare(full.right, 120);
        compare(full.bottom, 48);
        const leftEdge = PopupPlacement.aboveBottomBar(1920, 1080, 1920, 36, 0, 0, 0, true, true, 20, 420, 208, 12);
        compare(1920 - leftEdge.right - 420, 8);
        const shortScreen = PopupPlacement.aboveBottomBar(1024, 768, 1200, 36, 0, 12, 12, false, true, 20, 420, 700, 12);
        compare(shortScreen.right, 1024 - 420 - 8);
        compare(shortScreen.bottom, 60);
    }

    function test_top_menu_adds_only_gap_after_reserved_rows() {
        const small = PopupPlacement.belowTopBar(1536, 268, 0, 200, 360, 36, 36, 12);
        compare(small.right, 68);
        compare(small.top, 12);
        const rightEdge = PopupPlacement.belowTopBar(2880, 268, 0, 268, 360, 36, 36, 12);
        compare(rightEdge.right, 8);
        const leftEdge = PopupPlacement.belowTopBar(1024, 1200, 0, 20, 360, 36, 36, 12);
        compare(leftEdge.right, 1024 - 360 - 8);
        compare(leftEdge.top, 12);
    }

    function test_top_menu_clears_unreserved_bar_without_double_counting() {
        for (const screenWidth of [1536, 2880]) {
            const floating = PopupPlacement.belowTopBar(screenWidth, 268, 0, 200, 360, 36, 0, 12);
            compare(floating.top, 48);
            compare(floating.right, 68);
            const partial = PopupPlacement.belowTopBar(screenWidth, 268, 0, 200, 360, 36, 18, 12);
            compare(partial.top, 30);
            const reserved = PopupPlacement.belowTopBar(screenWidth, 268, 0, 200, 360, 36, 36, 12);
            compare(reserved.top, 12);
            compare(36 + floating.top, 36 + 36 + reserved.top);
        }
        compare(PopupPlacement.unreservedOffset(36, 72), 0);
    }
}
