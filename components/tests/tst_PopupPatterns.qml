import ".." as Shared
import "../PanelStyle.js" as Style
import "../PopupPalette.js" as PopupPalette
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest

Controls.Control {
    id: fixture

    width: 420
    height: 800
    background: Rectangle {
        id: backdrop
        color: Style.surface
    }

    Component {
        id: headerComponent

        Shared.PopupHeader {}
    }

    Component {
        id: headerIconComponent

        Item {
            implicitWidth: 20
            implicitHeight: 10
        }
    }

    Component {
        id: headerTrailingComponent
        Item {
            implicitWidth: 44
            implicitHeight: 64
        }
    }

    Component {
        id: actionComponent

        Shared.PopupActionRow {}
    }

    Component {
        id: propertyComponent

        Shared.PropertyRow {}
    }

    Component {
        id: listComponent

        Shared.PropertyList {}
    }

    Component {
        id: labelComponent

        Shared.SelectableLabel {}
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    TestCase {
        function test_header_optical_bounds_align_ink_and_retain_gap() {
            const header = createTemporaryObject(headerComponent, fixture, {
                width: 160,
                title: "Long wrapping header title",
                iconComponent: headerIconComponent,
                iconOpticalBounds: Qt.rect(2, 1, 14, 8)
            });
            verify(header);
            const title = header.titleLabel.mapToItem(header, 0, 0);
            const height = header.implicitHeight;
            const right = header.loadedIcon.mapToItem(header, 16, 0).x;
            fuzzyCompare(title.x - right, Style.popupHeaderOpticalGap, 0.001);
            fuzzyCompare(header.loadedIcon.mapToItem(header, 2, 0).x, 0, 0.001);
            header.iconOpticalBounds = Qt.rect(1, 1, 17, 8);
            fuzzyCompare(header.loadedIcon.mapToItem(header, 1, 0).x, 0, 0.001);
            compare(header.implicitHeight, height);
            fuzzyCompare(header.titleLabel.mapToItem(header, 0, 0).x - header.loadedIcon.mapToItem(header, 18, 0).x, Style.popupHeaderOpticalGap, 0.001);
            // Removing the opt-in restores the legacy centered-canvas contract.
            header.iconOpticalBounds = Qt.rect(0, 0, 0, 0);
            fuzzyCompare(header.loadedIcon.mapToItem(header, 10, 0).x, header.iconSlotSize / 2, 0.001);
        }

        function cleanup() {
            backdrop.color = Style.surface;
            Shared.PopupStyle.palette = PopupPalette.defaults();
        }

        function test_action_keyboard_fill_data() {
            return [
                {
                    tag: "filled",
                    grouped: false,
                    compact: false,
                    opacity: 0.8
                },
                {
                    tag: "grouped",
                    grouped: true,
                    compact: false,
                    opacity: 0.8
                },
                {
                    tag: "compact",
                    grouped: false,
                    compact: true,
                    opacity: 0.8
                },
                {
                    tag: "transparent-filled",
                    grouped: false,
                    compact: false,
                    opacity: 0
                },
                {
                    tag: "transparent-grouped",
                    grouped: true,
                    compact: false,
                    opacity: 0
                },
                {
                    tag: "tonal-compact",
                    grouped: false,
                    compact: true,
                    tonal: true,
                    opacity: 0.8
                },
                {
                    tag: "transparent-tonal-compact",
                    grouped: false,
                    compact: true,
                    tonal: true,
                    opacity: 0
                },
                {
                    tag: "transparent-compact",
                    grouped: false,
                    compact: true,
                    opacity: 0
                }
            ];
        }

        function test_action_keyboard_fill(data) {
            mouseMove(fixture, 410, 790);
            const row = createTemporaryObject(actionComponent, fixture, {
                width: 328,
                text: "Action",
                animationsEnabled: false,
                grouped: data.grouped,
                compact: data.compact,
                fillOpacity: data.opacity
            });
            fixture.forceActiveFocus();
            if (data.tonal !== undefined)
                row.tonal = data.tonal;
            const rest = row.background.color.toString();
            const edgeWidth = data.grouped || data.compact ? 0 : 1;
            compare(row.background.border.width, edgeWidth);
            row.forceActiveFocus(Qt.TabFocusReason);
            verify(row.visualFocus);
            compare(row.background.color, row.tonal ? Shared.PopupStyle.buttonColor(true, false, true, false, 0.8, row.nestedCommand) : Shared.PopupStyle.quietFocus);
            if (row.tonal)
                verify(row.background.color.a >= 0.79);
            else
                fuzzyCompare(row.background.color.a, 0.03, 0.001);
            verify(!Qt.colorEqual(row.background.color, rest));
            verify(brightness(row.background.color) > brightness(Shared.PopupStyle.buttonHover));
            compare(row.background.border.width, Math.max(1, edgeWidth));
            compare(row.background.border.color, Shared.PopupStyle.foreground);
            verify(!Qt.colorEqual(row.background.border.color, Style.focusRingColor));

            const palette = JSON.parse(JSON.stringify(PopupPalette.defaults()));
            palette.button.focus = "#59534c";
            Shared.PopupStyle.palette = palette;
            compare(row.background.color, row.tonal ? Shared.PopupStyle.translucent(row.nestedCommand ? Qt.tint("#59534c", Qt.rgba(1, 1, 1, 0.08)) : "#59534c", 0.8) : Shared.PopupStyle.quietFocus);

            fixture.forceActiveFocus();
            row.forceActiveFocus(Qt.MouseFocusReason);
            verify(row.activeFocus);
            verify(!row.visualFocus);
            compare(row.background.color, rest, "mouse focus does not retain keyboard fill");
            fixture.forceActiveFocus();
            row.forceActiveFocus(Qt.TabFocusReason);
            row.enabled = false;
            compare(row.background.color, row.tonal ? Shared.PopupStyle.buttonColor(false, false, false, false, data.opacity) : Qt.color("transparent"));
            compare(row.background.border.width, edgeWidth);
        }

        function test_compact_command_rest_pointer_disabled_and_geometry() {
            mouseMove(fixture, 410, 790);
            const row = createTemporaryObject(actionComponent, fixture, {
                y: 100,
                text: "Disconnect",
                compact: true,
                animationsEnabled: false,
                fillOpacity: 0.8
            });
            fixture.forceActiveFocus();
            const width = row.width;
            const height = row.height;
            compare(row.background.color.a, 0);
            row.tonal = true;
            compare(row.implicitWidth, width + 24);
            compare(row.width, width + 24);
            compare(row.height, height);
            compare(row.background.border.width, 0);
            verify(waitForRendering(row));
            const rest = grabImage(row).pixel(2, 2);
            verify(!Qt.colorEqual(rest, backdrop.color));
            verify(brightness(row.background.color) > brightness(Shared.PopupStyle.buttonFill));
            mouseMove(row, 4, 4);
            compare(row.background.color, Shared.PopupStyle.buttonColor(true, false, false, true, 0.8, true));
            const hover = Qt.color(row.background.color.toString());
            verify(brightness(hover) > brightness(rest));
            mousePress(row, 4, 4);
            compare(row.background.color, Shared.PopupStyle.buttonColor(true, true, false, false, 0.8, true));
            mouseRelease(row, 4, 4);
            mouseMove(fixture, 410, 790);
            compare(row.background.color, Shared.PopupStyle.buttonColor(true, false, false, false, 0.8, true));
            fixture.forceActiveFocus();
            row.forceActiveFocus(Qt.TabFocusReason);
            verify(row.visualFocus);
            verify(brightness(row.background.color) > brightness(hover));
            row.enabled = false;
            mouseMove(row, 4, 4);
            compare(row.background.color, Shared.PopupStyle.buttonColor(false, false, false, false, 0.8));
            compare(row.width, width + 24);
            compare(row.height, height);
            mouseMove(fixture, 410, 790);
            fixture.forceActiveFocus();
            const palette = JSON.parse(JSON.stringify(PopupPalette.defaults()));
            palette.button.normal = "#504438";
            palette.button.opacity = 0.2;
            Shared.PopupStyle.palette = palette;
            row.enabled = true;
            compare(row.background.color, Shared.PopupStyle.translucent(Qt.tint("#504438", Qt.rgba(1, 1, 1, 0.08)), 0.8));
            row.fillOpacity = 0;
            compare(row.background.color.a, 0);
        }

        function test_property_selection_keyboard_copy_and_read_only() {
            const row = createTemporaryObject(propertyComponent, fixture, {
                width: 328,
                label: "IPv6",
                value: "2001:db8::1/64",
                monospace: true
            });
            const value = findChild(row, "propertyValue");
            verify(waitForRendering(row));
            verify(value.readOnly && value.selectByMouse && value.selectByKeyboard);
            mouseClick(value, value.width - 4, value.height / 2);
            keyClick(Qt.Key_A, Qt.ControlModifier);
            compare(value.selectedText, "2001:db8::1/64");
            keyClick(Qt.Key_C, Qt.ControlModifier);
            const receiver = Qt.createQmlObject('import QtQuick; TextEdit {}', fixture) as TextEdit;
            receiver.paste();
            compare(receiver.text, value.text);
            receiver.destroy();
            keyClick(Qt.Key_X);
            compare(value.text, "2001:db8::1/64");
        }
        function test_selectable_label_text_has_no_inherited_inset() {
            const label = createTemporaryObject(labelComponent, fixture, {
                width: 328,
                text: "Studio\nGuest"
            });
            verify(waitForRendering(label));
            for (const position of [0, 7])
                compare(label.mapToItem(fixture, label.positionToRectangle(position).x, 0).x, label.x);
            label.padding = 7;
            compare(label.positionToRectangle(0).x, 7);
        }
        function brightness(color) {
            function linear(channel) {
                return channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4);
            }
            return 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b);
        }

        function test_rendered_rest_group_hover_contrast() {
            // Compare the neutral list fill against a darker surface.
            backdrop.color = "#080808";
            const list = createTemporaryObject(listComponent, fixture, {
                width: 328,
                rows: [
                    {
                        label: "Adapter",
                        value: "Off"
                    }
                ]
            });
            const action = createTemporaryObject(actionComponent, fixture, {
                y: 100,
                width: 328,
                text: "Controls"
            });
            mouseMove(fixture, 410, 790);
            fixture.forceActiveFocus();
            compare(list.background.color, Shared.PopupStyle.listFill);
            verify(waitForRendering(list));
            const group = grabImage(list).pixel(2, 2);
            const rest = grabImage(action).pixel(2, 2);
            verify(!Qt.colorEqual(group, rest));
            const surface = Qt.color(backdrop.color);
            verify(brightness(group) > brightness(surface));
            verify(brightness(rest) > brightness(group));
            compare(list.topPadding, 8);
            compare(list.bottomPadding, 8);
            compare(list.leftPadding, 12);
            compare(list.rightPadding, 12);
            compare(list.background.radius, 0);
            compare(list.background.border.width, 0);
            mouseMove(action, 20, 20);
            tryCompare(action, "hovered", true);
            verify(waitForRendering(action));
            const hover = grabImage(action).pixel(2, 2);
            tryCompare(action.background, "color", Shared.PopupStyle.buttonHover);
            verify(brightness(hover) > brightness(rest));
            verify((brightness(Shared.PopupStyle.foreground) + 0.05) / (brightness(rest) + 0.05) >= 7, "neutral resting fill preserves label contrast");
            mousePress(action, 20, 20);
            verify(waitForRendering(action));
            verify(brightness(grabImage(action).pixel(2, 2)) > brightness(hover));
            mouseRelease(action, 20, 20);
            mouseMove(fixture, 410, 790);
            tryCompare(action, "hovered", false);
            verify(!action.visualFocus);
            verify(waitForRendering(action));
            tryVerify(() => grabImage(action).pixel(2, 2) === rest);
            fixture.forceActiveFocus();
            action.forceActiveFocus(Qt.TabFocusReason);
            tryVerify(() => brightness(grabImage(action).pixel(2, 2)) > brightness(hover));
            fixture.forceActiveFocus();
            action.grouped = true;
            tryCompare(action.background, "color", "#00000000");
        }

        function test_header_natural_height_plain_text_and_font_inheritance() {
            const header = createTemporaryObject(headerComponent, fixture, {
                "width": 328,
                "title": "Network",
                "subtitle": "<b>Untrusted SSID</b>"
            });
            compare(header.titleLabel.font.family, fixture.font.family);
            compare(header.subtitleLabel.font.family, fixture.font.family);
            compare(header.titleLabel.font.pixelSize, 16);
            compare(header.subtitleLabel.font.pixelSize, 13);
            compare(header.subtitleLabel.textFormat, Text.PlainText);
            compare(header.titleLabel.mapToItem(header, 0, 0).x, 0);
            verify(header.statusInline);
            verify(header.titleLabel.width < 328);
            compare(header.implicitWidth, Math.max(header.titleLabel.implicitWidth, header.subtitleLabel.implicitWidth));
            compare(header.subtitleLabel.x, header.titleLabel.width + 8);
            compare(header.height, Math.max(header.titleLabel.height, header.subtitleLabel.height));
            header.width = 120;
            verify(!header.statusInline);
            compare(header.subtitleLabel.x, 0);
            compare(header.subtitleLabel.y, header.titleLabel.height + 8);
            compare(header.height, header.titleLabel.height + 8 + header.subtitleLabel.height);
            header.font.family = "serif";
            compare(header.titleLabel.font.family, "serif");
            compare(header.subtitleLabel.font.family, "serif");
            header.titleMonospace = true;
            compare(header.titleLabel.font.family, "Dank Mono");
            header.subtitle = "";
            tryCompare(header, "height", header.titleLabel.height);
        }

        function test_header_trailing_control_reserves_text_and_height() {
            const header = createTemporaryObject(headerComponent, fixture, {
                width: 328,
                title: "Wi-Fi",
                iconComponent: headerIconComponent,
                trailingComponent: headerTrailingComponent
            });
            verify(header.loadedTrailing !== null);
            compare(header.titleLabel.width, 224);
            compare(header.implicitHeight, 64);
            const end = header.titleLabel.mapToItem(header, header.titleLabel.width, 0).x;
            compare(header.loadedTrailing.mapToItem(header, 0, 0).x - end, 8);
            header.trailingComponent = null;
            compare(header.titleLabel.width, 276);
            compare(header.implicitHeight, 48);
        }

        function test_header_icon_padding_and_proportional_artwork() {
            const header = createTemporaryObject(headerComponent, fixture, {
                width: 328,
                title: "Network"
            });
            compare(header.leftPadding, 0);
            compare(header.rightPadding, 0);
            header.iconComponent = headerIconComponent;
            verify(header.loadedIcon !== null);
            compare(header.leftPadding, 0);
            compare(header.rightPadding, 0);
            const slot = findChild(header, "headerIconSlot");
            compare(slot.width, 48);
            compare(slot.height, 48);
            compare(slot.mapToItem(header, 0, 0).x, 0);
            compare(header.titleLabel.mapToItem(header, 0, 0).x, 52);
            compare(header.titleLabel.width, 276);
            compare(header.implicitWidth, Math.max(header.titleLabel.implicitWidth, header.subtitleLabel.implicitWidth) + 52);
            verify(header.height >= 48);
            const icon = header.loadedIcon;
            const bounds = icon.mapToItem(header, 0, 0, icon.width, icon.height);
            compare(bounds.width, 40);
            compare(bounds.height, 20);
            compare(bounds.x, 4);
            compare(header.titleLabel.mapToItem(header, 0, 0).x - bounds.x - bounds.width, 8);
            header.iconComponent = null;
            compare(header.leftPadding, 0);
            compare(header.rightPadding, 0);
            compare(header.titleLabel.mapToItem(header, 0, 0).x, 0);
            compare(header.titleLabel.width, 328);
        }

        function test_navigator_propagates_live_motion_optout_to_both_buttons() {
            const header = createTemporaryObject(headerComponent, fixture, {
                width: 328,
                title: "October 2026",
                navigation: "sequence"
            });
            const previous = findChild(header, "headerPrevious");
            const next = findChild(header, "headerNext");
            verify(previous.animationsEnabled);
            verify(next.animationsEnabled);
            header.navigationAnimationsEnabled = false;
            verify(!previous.animationsEnabled);
            verify(!next.animationsEnabled);
            header.navigationAnimationsEnabled = true;
            verify(previous.animationsEnabled);
            verify(next.animationsEnabled);
        }

        function test_action_wraps_and_requests_without_mutating_expansion() {
            const row = createTemporaryObject(actionComponent, fixture, {
                "width": 328,
                "text": "Details",
                "disclosure": true,
                "expanded": true
            });
            const spy = createTemporaryObject(spyComponent, fixture, {
                "target": row,
                "signalName": "clicked"
            });
            compare(row.font.family, fixture.font.family);
            compare(row.height, 36);
            compare(row.leftPadding, 12);
            compare(row.rightPadding, 12);
            compare(row.implicitWidth, row.contentItem.implicitWidth + 24);
            compare(row.topPadding + row.bottomPadding, 8);
            mouseMove(row, row.width / 2, row.height / 2);
            tryCompare(row, "hovered", true);
            tryCompare(row.background, "color", Shared.PopupStyle.buttonHover);
            compare(row.label.mapToItem(row.background, 0, 0).x, 12);
            compare(row.background.width - row.label.mapToItem(row.background, row.label.width, 0).x, 12);
            const label = row.contentItem.children[0];
            compare(label.horizontalAlignment, Text.AlignLeft);
            row.font.family = "serif";
            compare(label.font.family, "serif");
            mouseClick(row);
            compare(spy.count, 1);
            verify(row.expanded);
            mouseMove(fixture, 410, 790);
            tryCompare(row, "hovered", false);
            verify(!row.visualFocus);
            tryCompare(row.background, "color", Shared.PopupStyle.buttonFill);
            fixture.forceActiveFocus();
            keyClick(Qt.Key_Tab);
            verify(row.visualFocus);
            keyClick(Qt.Key_Space);
            compare(spy.count, 2);
            row.width = 100;
            row.text = "Long controls label with no lost text";
            tryVerify(() => {
                return row.height > 36;
            });
            verify(!label.truncated);
            verify(label.contentHeight <= row.height);
        }

        function test_property_empty_and_technical_font() {
            const row = createTemporaryObject(propertyComponent, fixture, {
                "width": 328,
                "label": "MAC"
            });
            const value = findChild(row, "propertyValue");
            const label = findChild(row, "propertyLabel");
            compare(label.mapToItem(row, 0, 0).x, 12);
            compare(value.mapToItem(row, value.width, 0).x, 316);
            compare(value.text, "");
            row.value = "Unknown";
            compare(value.text, "Unknown");
            compare(value.font.family, fixture.font.family);
            row.font.family = "serif";
            compare(value.font.family, "serif");
            compare(label.font.family, "serif");
            row.monospace = true;
            compare(value.font.family, "Dank Mono");
            compare(label.font.family, "serif");
            compare(row.height, Math.max(20, label.height, value.height));
        }

        function test_property_list_shared_columns_wrap_and_narrow_stack() {
            const list = createTemporaryObject(listComponent, fixture, {
                "width": 328,
                "rows": [
                    {
                        "label": "IPv6",
                        "value": "2001:0db8:85a3:0000:0000:8a2e:0370:7334/128",
                        "monospace": true
                    },
                    {
                        "label": "Download",
                        "value": "1.0 KiB/s"
                    },
                    {
                        "label": "SSID",
                        "value": "<img src='file:///missing'>" + "LongSSID".repeat(12)
                    }
                ]
            });
            verify(waitForRendering(list));
            const rows = list.contentItem.children.filter(child => {
                return child instanceof Shared.PropertyRow;
            });
            compare(rows.length, 3);
            compare(list.labelColumnWidth, 92);
            for (let i = 0; i < rows.length; i++) {
                const label = findChild(rows[i], "propertyLabel");
                const value = findChild(rows[i], "propertyValue");
                compare(label.width, 92);
                compare(value.x, 100);
                compare(value.x + value.width, 304);
                compare(label.mapToItem(list, 0, 0).x, 12);
                compare(value.mapToItem(list, value.width, 0).x, 316);
                compare(value.horizontalAlignment, Text.AlignRight);
                compare(value.textFormat, Text.PlainText);
                verify(!value.truncated);
                verify(value.contentWidth <= value.width + 1);
                compare(value.y, label.y);
                if (i)
                    compare(rows[i].y, rows[i - 1].y + rows[i - 1].height + Style.spaceAttached);
            }
            verify(findChild(rows[0], "propertyValue").lineCount > 1);
            list.width = 180;
            verify(waitForRendering(list));
            for (const row of rows) {
                const label = findChild(row, "propertyLabel");
                const value = findChild(row, "propertyValue");
                verify(row.stacked);
                compare(value.x, 0);
                compare(value.width, 156);
                compare(value.y, label.height + 4);
                verify(value.contentWidth <= value.width + 1);
                verify(value.y + value.height <= row.height);
            }
            list.rows = [];
            tryCompare(list, "height", 0);
        }

        name: "PopupPatterns"
        when: windowShown
    }
}
