pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style
import "../PopupPalette.js" as Palette

TestCase {
    id: tests
    name: "ChoiceDropdown"
    when: windowShown
    visible: true
    width: 400
    height: 320
    // A select holding more than three rows is three and a half rows tall.
    readonly property real peekHeight: Style.popupChoiceVisibleRows * Style.popupChoiceRowHeight

    Component {
        id: consumer
        Controls.Button {
            id: button
            x: 20
            y: 20
            width: 220
            height: 40
            text: "Independent consumer"
            property var choices: ["One", "Two", "Three", "Four"]
            property int selectedIndex: 0
            property real cornerScale: 1
            property alias popup: choicePopup
            signal chosen(int index)
            onClicked: choicePopup.open()
            Shared.ChoiceDropdown {
                id: choicePopup
                trigger: button
                host: tests
                animationsEnabled: false
                cornerScale: button.cornerScale
                onOpened: {
                    choiceOptions.currentIndex = button.selectedIndex;
                    choiceOptions.forceActiveFocus(Qt.PopupFocusReason);
                }
                list: Shared.PopupChoiceList {
                    id: choiceOptions
                    choiceCount: button.choices.length
                    model: button.choices
                    keyNavigationEnabled: true
                    Keys.onDownPressed: {
                        keyboardMode = true;
                        incrementCurrentIndex();
                    }
                    Keys.onReturnPressed: {
                        button.chosen(currentIndex);
                        choicePopup.close();
                    }
                    delegate: Shared.PopupChoiceRow {
                        required property int index
                        required property var modelData
                        width: choiceOptions.width
                        cornerScale: button.cornerScale
                        animationsEnabled: false
                        text: typeof modelData === "string" ? modelData : modelData.label
                        selectionMarked: index === button.selectedIndex
                        keyboardHighlighted: choiceOptions.keyboardMode && index === choiceOptions.currentIndex
                        onClicked: {
                            button.chosen(index);
                            choicePopup.close();
                        }
                    }
                }
            }
        }
    }
    SignalSpy {
        id: chosen
        signalName: "chosen"
    }
    function init() {
        failOnWarning(/.*/);
        chosen.clear();
    }

    function test_three_rows_fit_exactly_and_draw_no_ramp() {
        const button = make({
            choices: ["One", "Two", "Three"]
        });
        const list = button.popup.list;
        compare(list.height, 3 * Style.popupChoiceRowHeight);
        compare(list.contentHeight, list.height);
        compare(button.popup.height, list.height + 2 * Style.compactSpacing);
        compare(list.layer.enabled, false);
        compare(list.layer.effect, null);
    }
    function test_four_rows_show_half_of_the_fourth() {
        const button = make({
            choices: ["One", "Two", "Three", "Four"]
        });
        const list = button.popup.list;
        compare(list.height, peekHeight);
        compare(list.contentHeight, 4 * Style.popupChoiceRowHeight);
        tryVerify(() => list.itemAtIndex(3) !== null);
        const fourth = list.itemAtIndex(3);
        compare(fourth.y, 3 * Style.popupChoiceRowHeight);
        verify(fourth.y < list.height, "the fourth row starts inside the viewport");
        verify(fourth.y + fourth.height > list.height, "the fourth row crosses the viewport's bottom edge");
        compare(list.height - fourth.y, fourth.height / 2);
    }
    function test_scrolling_never_enables_a_ramp_layer_data() {
        const positions = {
            top: 0,
            middle: 0.5,
            end: 1
        };
        const cases = [];
        for (const count of [4, 8]) {
            for (const name in positions) {
                cases.push({
                    tag: count + " rows, " + name,
                    count: count,
                    position: positions[name]
                });
            }
        }
        return cases;
    }
    function test_scrolling_never_enables_a_ramp_layer(data) {
        const button = make({
            choices: Array.from({
                length: data.count
            }, (_, i) => "Option " + i)
        });
        const list = button.popup.list;
        const extent = list.contentHeight - list.height;
        verify(extent > 0);
        list.contentY = extent * data.position;
        compare(list.contentY, extent * data.position);
        verify(waitForRendering(list));
        compare(list.layer.enabled, false);
        compare(list.layer.effect, null);
        compare(findChild(list.parent, "popupEdgeFadeEffect"), null);
    }
    function test_end_of_the_list_shows_the_last_row_whole() {
        const button = make({
            choices: ["One", "Two", "Three", "Four", "Five"]
        });
        const list = button.popup.list;
        list.positionViewAtEnd();
        tryCompare(list, "contentY", 5 * Style.popupChoiceRowHeight - list.height);
        const last = list.itemAtIndex(4);
        verify(last !== null);
        compare(last.mapToItem(list, 0, 0).y, list.height - last.height);
        compare(last.mapToItem(list, 0, last.height).y, list.height);
        compare(list.layer.enabled, false);
    }
    function test_down_arrow_contains_the_fourth_row_with_no_inset() {
        const button = make({
            choices: ["One", "Two", "Three", "Four", "Five"]
        });
        const list = button.popup.list;
        compare(list.contentY, 0);
        for (let i = 0; i < 3; ++i)
            keyClick(Qt.Key_Down);
        compare(list.currentIndex, 3);
        const fourth = list.itemAtIndex(3);
        // ListView.Contain leaves the row's bottom flush with the viewport's.
        tryCompare(list, "contentY", 4 * Style.popupChoiceRowHeight - list.height);
        compare(fourth.mapToItem(list, 0, fourth.height).y, list.height);
        verify(fourth.mapToItem(list, 0, 0).y >= 0);
        compare(list.layer.enabled, false);
    }
    function test_scrolling_shows_the_indicator_and_still_draws_no_ramp() {
        const button = make({
            choices: ["One", "Two", "Three", "Four", "Five"]
        });
        const list = button.popup.list;
        const bar = list.Controls.ScrollBar.vertical;
        verify(bar !== null);
        verify(bar.size < 1);
        tryVerify(() => !bar.shown, 2 * Style.scrollIndicatorHold);
        mouseWheel(list, list.width / 2, list.height / 2, 0, -120);
        tryVerify(() => list.contentY > 0 && bar.shown);
        compare(bar.contentItem.opacity, 1);
        compare(list.layer.enabled, false);
        tryVerify(() => !bar.shown, 2 * Style.scrollIndicatorHold);
    }
    function cleanup() {
        Shared.PopupStyle.palette = Palette.defaults();
    }
    function make(properties) {
        const button = createTemporaryObject(consumer, tests, properties || {});
        verify(button);
        chosen.target = button;
        mouseClick(button);
        tryCompare(button.popup, "opened", true);
        tryVerify(() => button.popup.list.itemAtIndex(1) !== null);
        return button;
    }
    function test_models_and_authoritative_selection_data() {
        return [
            {
                tag: "strings",
                choices: ["One", "Two"]
            },
            {
                tag: "objects",
                choices: [
                    {
                        label: "One"
                    },
                    {
                        label: "Two"
                    }
                ]
            }
        ];
    }
    function test_models_and_authoritative_selection(data) {
        const button = make({
            choices: data.choices
        });
        const list = button.popup.list;
        const first = list.itemAtIndex(0);
        const second = list.itemAtIndex(1);
        compare(first.text, "One");
        compare(second.Accessible.name, "Two");
        keyClick(Qt.Key_Down);
        compare(list.currentIndex, 1);
        verify(first.Accessible.checked);
        verify(!second.Accessible.checked);
        verify(second.keyboardHighlighted);
        verify(second.background.color.a > 0.2);
        compare(chosen.count, 0);
        keyClick(Qt.Key_Return);
        compare(chosen.count, 1);
        compare(chosen.signalArguments[0][0], 1);
        compare(button.selectedIndex, 0);
        verify(button.activeFocus);
        compare(button.popup.surface, null);
        button.selectedIndex = 1;
        verify(second.Accessible.checked);
        button.popup.open();
        tryCompare(button.popup, "opened", true);
        mouseClick(first);
        compare(chosen.count, 2);
        compare(chosen.signalArguments[1][0], 0);
        compare(button.selectedIndex, 1);
        verify(button.activeFocus);
    }
    function test_live_palette_corners_and_long_inventory() {
        const button = make({
            width: 130,
            choices: Array.from({
                length: 20
            }, (_, i) => "Long full accessible option label " + i)
        });
        const list = button.popup.list;
        compare(list.height, peekHeight);
        compare(button.popup.height, peekHeight + 2 * Style.compactSpacing);
        const row = list.itemAtIndex(0);
        verify(row.label.truncated);
        compare(row.Accessible.name, button.choices[0]);
        const palette = Palette.defaults();
        palette.surface.color = "#284050";
        Shared.PopupStyle.palette = palette;
        compare(button.popup.inputSurface.color, Shared.PopupStyle.popupSurface);
        button.cornerScale = 0;
        compare(button.popup.inputSurface.radius, 0);
        compare(row.background.radius, 0);
        button.cornerScale = 1;
        compare(button.popup.inputSurface.radius, 8);
        compare(row.background.radius, 4);
        for (let i = 0; i < 19; ++i)
            keyClick(Qt.Key_Down);
        compare(list.currentIndex, 19);
        tryVerify(() => list.contentY > 0);
        button.choices = ["Short", "Two"];
        tryCompare(list, "count", 2);
        tryCompare(button.popup, "height", 88);
        compare(chosen.count, 0);
        keyClick(Qt.Key_Escape);
        verify(!button.popup.visible);
        verify(button.activeFocus);
        compare(button.popup.surface, null);
    }
    function test_source_width_and_direction_data() {
        const rows = [];
        for (const width of [120, 210, 328, 500]) {
            rows.push({
                tag: width + "-down",
                width: width,
                y: 20,
                flipped: false
            });
            rows.push({
                tag: width + "-up",
                width: width,
                y: 260,
                flipped: true
            });
        }
        return rows;
    }
    function test_source_width_and_direction(data) {
        const button = make({
            width: data.width,
            y: data.y
        });
        const popup = button.popup;
        compare(popup.width, Math.min(button.width, tests.width - 16));
        compare(popup.list.width, popup.width);
        compare(popup.list.itemAtIndex(0).width, popup.width);
        compare(popup.flipped, data.flipped);
        const point = popup.surface.mapToItem(tests, 0, 0);
        verify(point.x >= 8 && point.x + popup.width <= tests.width - 8);
        if (data.flipped)
            compare(point.y + popup.height, button.y - 4);
        else
            compare(point.y, button.y + button.height + 4);
        button.width = 120;
        tryCompare(popup.list.itemAtIndex(0), "width", 120);
        button.choices = ["One", "Two"];
        tryCompare(popup, "height", 88);
        const resized = popup.surface.mapToItem(tests, 0, 0);
        if (data.flipped)
            compare(resized.y + popup.height, button.y - 4);
        else
            compare(resized.y, button.y + button.height + 4);
        popup.close();
    }
    function test_directional_reveal_and_close_optout_data() {
        return [
            {
                tag: "down",
                y: 20
            },
            {
                tag: "up",
                y: 260
            }
        ];
    }
    function test_directional_reveal_and_close_optout(data) {
        const button = createTemporaryObject(consumer, tests, {
            y: data.y
        });
        const popup = button.popup;
        popup.animationsEnabled = true;
        popup.open();
        compare(popup.revealAmount, 0);
        tryVerify(() => popup.revealAmount > 0 && popup.revealAmount < 1);
        const point = popup.surface.mapToItem(tests, 0, 0);
        verify(popup.surface.height > 0 && popup.surface.height < popup.height);
        if (popup.flipped)
            fuzzyCompare(point.y + popup.surface.height, button.y - 4, 0.01);
        else
            fuzzyCompare(point.y, button.y + button.height + 4, 0.01);
        // Full-height text never scales or changes layout during the clipped reveal.
        compare(popup.list.height, peekHeight);
        compare(popup.list.itemAtIndex(0).height, Style.popupChoiceRowHeight);
        popup.close();
        verify(!popup.visible);
        compare(popup.surface, null);
        verify(button.activeFocus);
        popup.open();
        tryVerify(() => popup.revealAmount > 0 && popup.revealAmount < 1);
        popup.animationsEnabled = false;
        compare(popup.reveal, 1);
        compare(popup.revealAmount, 1);
        compare(popup.surface.height, popup.height);
        popup.close();
        wait(120);
        verify(!popup.visible);
        compare(popup.surface, null);
        verify(button.activeFocus);
    }
}
