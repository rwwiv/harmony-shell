pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Panel
import "../components" as Shared
import "../components/PanelStyle.js" as Style

Item {
    id: scene
    width: 800
    height: 800
    Text {
        id: systemFontReference
        visible: false
    }
    Component {
        id: factory
        Panel.NotificationCard {
            x: 100
            y: 100
            popupHost: scene
        }
    }
    Component {
        id: metricsFactory
        TextMetrics {}
    }
    Component {
        id: osdReferenceFactory
        Panel.OsdView {
            animationsEnabled: false
            snapshot: ({
                    kind: "info",
                    level: -1,
                    muted: false,
                    text: ""
                })
        }
    }
    Component {
        id: osdPresentationFactory
        Panel.OsdPresentation {
            animationsEnabled: false
        }
    }
    TestCase {
        id: tests
        name: "NotificationCard"
        when: windowShown
        property var card
        SignalSpy {
            id: dismissed
            signalName: "dismissed"
        }
        SignalSpy {
            id: invoked
            signalName: "invoked"
        }
        function value(extra) {
            return Object.assign({
                key: 1,
                appName: "Test app",
                summary: "A summary",
                body: "",
                plainBody: "",
                urgency: 1,
                expireTimeout: 5000,
                count: 1,
                members: [
                    {}
                ],
                actions: [],
                hints: {}
            }, extra || {});
        }
        function init() {
            failOnWarning(/.*/);
            card = createTemporaryObject(factory, scene, {
                entry: value(),
                animationsEnabled: false
            });
            verify(card);
            dismissed.target = card;
            invoked.target = card;
            dismissed.clear();
            invoked.clear();
            mouseMove(scene, 10, 10);
        }
        function cleanup() {
            dismissed.target = null;
            invoked.target = null;
            mouseRelease(scene, 10, 10, Qt.LeftButton);
        }
        function test_anatomy_data() {
            return [
                {
                    tag: "native",
                    s: 1
                },
                {
                    tag: "boosted",
                    s: 1.2247
                }
            ];
        }
        function test_anatomy(data) {
            card.sizeBoost = data.s;
            fuzzyCompare(card.width, 300 * data.s, 0.01);
            fuzzyCompare(card.height, 44 * data.s, 0.01);
            const frame = findChild(card, "notificationFrame");
            fuzzyCompare(frame.radius, 22 * data.s, 0.01);
            compare(frame.border.width, 1);
            compare(frame.color.toString(), Shared.PopupStyle.osdSurface.toString());
            compare(frame.border.color.toString(), Shared.PopupStyle.osdEdge.toString());
            compare(card.opacity, 1);
            compare(card.layer.enabled, false);
            const title = findChild(card, "notificationSummary");
            fuzzyCompare(title.x, 50.6 * data.s, 0.01);
            compare(title.font.pixelSize, Style.contentSize);
            const x = title.x;
            card.entry = value({
                plainBody: "A body",
                body: "A body",
                image: "",
                hints: {
                    value: 25
                },
                actions: [
                    {
                        identifier: "open",
                        text: "Open"
                    }
                ]
            });
            tryVerify(() => card.height > 44 * data.s);
            compare(title.x, x);
            fuzzyCompare(findChild(card, "notificationBody").mapToItem(card, 0, 0).x, x, 0.01);
            fuzzyCompare(findChild(card, "notificationProgress").parent.x, x, 0.01);
            fuzzyCompare(findChild(card, "notificationProgress").height, 4.4 * data.s, 0.01);
            compare(findChild(card, "notificationProgressFill").width, findChild(card, "notificationProgress").width / 4);
        }
        function test_dismiss_lane_is_reserved_and_sticky_at_rest() {
            const title = findChild(card, "notificationSummary");
            const button = findChild(card, "notificationDismiss");
            const width = title.width;
            compare(button.visible, false);
            card.freezeZone = true;
            compare(button.visible, true);
            compare(title.width, width);
            card.freezeZone = false;
            card.entry = value({
                urgency: 2
            });
            compare(button.visible, true);
            card.entry = value({
                expireTimeout: 0
            });
            compare(button.visible, true);
            compare(title.width, width);
        }
        function test_frame_perimeter_matches_osd_without_fractional_clipping_data() {
            return [
                {
                    tag: "native",
                    s: 1
                },
                {
                    tag: "fractional",
                    s: 1.2247
                }
            ];
        }
        function test_frame_alignment_matches_padded_osd_phase_data() {
            return [
                {
                    tag: "100-percent",
                    dpr: 1
                },
                {
                    tag: "133-percent",
                    dpr: 4 / 3
                },
                {
                    tag: "200-percent",
                    dpr: 2
                }
            ];
        }
        function test_frame_alignment_matches_padded_osd_phase(data) {
            const boost = Math.max(1, Math.min(1.25, Math.sqrt(2 / data.dpr)));
            const reference = createTemporaryObject(osdPresentationFactory, scene, {
                sizeScale: boost
            });
            verify(reference);
            const osd = reference.children[0];
            card.sizeBoost = boost;
            card.frameDevicePixelRatio = data.dpr;
            const origin = Qt.point(2880 - card.width - 24, 62.37);
            card.frameOrigin = origin;
            const frame = findChild(card, "notificationFrame");
            const dx = (origin.x + frame.x - osd.x) * data.dpr;
            const dy = (origin.y + frame.y - osd.y) * data.dpr;
            fuzzyCompare(dx, Math.round(dx), 0.00001);
            fuzzyCompare(dy, Math.round(dy), 0.00001);
            verify(Math.abs(card.frameOffset.x) <= 0.5 / data.dpr);
            verify(Math.abs(card.frameOffset.y) <= 0.5 / data.dpr);
            compare(frame.width, card.width);
            compare(frame.height, card.height);
            compare(card.paintedItem.x, frame.x);
            compare(card.paintedItem.y, frame.y);
            const offset = Qt.point(card.frameOffset.x, card.frameOffset.y);
            card.swipeOffset = 19.17;
            compare(card.frameOffset, offset);
            fuzzyCompare(frame.x, offset.x + 19.17, 0.00001);
            // Scroll retains a constant paint offset until travel stops.
            card.frameAlignmentMoving = true;
            card.frameOrigin = Qt.point(origin.x, origin.y - 13.29);
            compare(card.frameOffset, offset);
            card.frameAlignmentMoving = false;
            const afterScroll = (card.frameOrigin.y + frame.y - osd.y) * data.dpr;
            fuzzyCompare(afterScroll, Math.round(afterScroll), 0.00001);
            // Detached exits retain their captured alignment after a reroute/DPR change.
            const captured = Qt.point(card.frameOffset.x, card.frameOffset.y);
            card.snapshotPaint = true;
            card.frameOrigin = Qt.point(0, 0);
            card.frameDevicePixelRatio = 1.5;
            compare(card.frameOffset, captured);
        }
        function test_frame_alignment_without_native_dpr_preserves_geometry() {
            card.sizeBoost = 1.2247;
            card.frameOrigin = Qt.point(2488.57, 62);
            compare(card.frameOffset, Qt.point(0, 0));
        }
        function test_frame_perimeter_matches_osd_without_fractional_clipping(data) {
            card.sizeBoost = data.s;
            const reference = createTemporaryObject(osdReferenceFactory, scene, {
                x: card.x,
                y: card.y + 200,
                sizeScale: data.s
            });
            verify(reference);
            const rendered = grabImage(scene);
            const sx = rendered.width / scene.width;
            const sy = rendered.height / scene.height;
            const width = Math.ceil(card.width * sx);
            const height = Math.ceil(card.height * sy);
            let mismatches = 0;
            let first = "";
            for (let y = 0; y <= height; y++) {
                for (let x = 0; x <= width; x++) {
                    if (Math.min(x, y, width - x, height - y) >= 4)
                        continue;
                    const actual = rendered.pixel(Math.round(card.x * sx) + x, Math.round(card.y * sy) + y);
                    const expected = rendered.pixel(Math.round(reference.x * sx) + x, Math.round(reference.y * sy) + y);
                    // Separate canvas positions can round antialiasing by one channel step.
                    const delta = Math.max(Math.abs(actual.r - expected.r), Math.abs(actual.g - expected.g), Math.abs(actual.b - expected.b), Math.abs(actual.a - expected.a));
                    if (delta > 1 / 255 + 0.00001) {
                        mismatches++;
                        if (!first)
                            first = x + "," + y + ": " + actual + " vs " + expected;
                    }
                }
            }
            compare(mismatches, 0, "outer-frame mismatches; first at " + first);
            card.swipeOffset = 30;
            fuzzyCompare(findChild(card, "notificationFrame").mapToItem(card, 0, 0).x, card.paintedItem.mapToItem(card, 0, 0).x, 0.01);
        }
        function test_frozen_content_remains_clipped_inside_the_frame() {
            card.sizeBoost = 1.2247;
            card.entry = value({
                image: "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='200' height='100'><rect width='200' height='100' fill='red'/></svg>"
            });
            const preview = findChild(card, "notificationImage");
            tryCompare(preview, "status", Image.Ready);
            card.heldHeight = 44 * card.sizeBoost;
            card.frozen = true;
            verify(card.paintedItem.clip);
            const x = Math.round(card.x + card.readingLeft + preview.width / 2);
            const y = Math.ceil(card.y + card.height) + 12;
            tryVerify(() => Qt.colorEqual(grabImage(scene).pixel(x, Math.floor(card.y + card.height) - 3), "red"));
            const rendered = grabImage(scene);
            verify(Qt.colorEqual(rendered.pixel(x, y), rendered.pixel(card.x - 10, y)));
            // Confirm the sampled region contains content when clipping is disabled.
            card.paintedItem.clip = false;
            tryVerify(() => Qt.colorEqual(grabImage(scene).pixel(x, y), "red"));
        }
        function test_duplicate_preview_has_no_reserved_height_and_distinct_image_returns() {
            const icon = "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='40' height='20'><rect width='40' height='20' fill='red'/></svg>";
            const photo = "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='80' height='40'><rect width='80' height='40' fill='blue'/></svg>";
            card.entry = value({appIcon: icon});
            const artwork = findChild(card, "notificationArtwork");
            const preview = findChild(card, "notificationImage");
            tryCompare(artwork, "status", Image.Ready);
            const iconOnlyHeight = card.height;
            card.entry = value({appIcon: icon, image: icon});
            verify(!preview.visible);
            compare(preview.source.toString(), "");
            compare(card.height, iconOnlyHeight);
            verify(!card.hasExtra);
            compare(card.artworkSource, icon);
            card.entry = value({appIcon: icon, image: photo});
            tryCompare(preview, "status", Image.Ready);
            verify(preview.visible);
            verify(card.height > iconOnlyHeight);
            card.entry = value({appIcon: icon, image: icon});
            verify(!preview.visible);
            compare(card.height, iconOnlyHeight);
            // The same card implementation serves read-only history entries.
            card.entry = value({appIcon: icon, image: icon, members: []});
            verify(!preview.visible);
            compare(card.height, iconOnlyHeight);
        }
        function test_popup_text_roles_ignore_card_geometry_boost_data() {
            return [
                {
                    tag: "native",
                    s: 1
                },
                {
                    tag: "boosted",
                    s: 1.25
                }
            ];
        }
        function test_popup_text_roles_ignore_card_geometry_boost(data) {
            card.sizeBoost = data.s;
            card.entry = value({
                count: 12,
                body: "Notification details",
                plainBody: "Notification details",
                actions: [
                    {
                        identifier: "open",
                        text: "Open report"
                    }
                ]
            });
            compare(findChild(card, "notificationSummary").font.pixelSize, Style.contentSize);
            compare(findChild(card, "notificationBody").font.pixelSize, Style.quietSize);
            compare(findChild(card, "notificationRepeat").font.pixelSize, Style.quietSize);
            for (const name of ["notificationSummary", "notificationBody", "notificationRepeat"])
                compare(findChild(card, name).font.family, systemFontReference.font.family);
            const action = findChild(card, "notificationAction");
            compare(action.font.pixelSize, Style.quietSize);
            compare(action.label.font.pixelSize, Style.quietSize);
            compare(action.font.family, findChild(card, "notificationSummary").font.family);
            const metrics = createTemporaryObject(metricsFactory, scene, {
                font: action.font,
                text: action.text
            });
            verify(metrics);
            const widthLimit = (card.width - card.readingLeft - card.readingRight - 4 * data.s) / 2;
            verify(action.width <= widthLimit);
            verify(action.label.width >= metrics.advanceWidth);
            fuzzyCompare(card.width, 300 * data.s, 0.01);
            fuzzyCompare(action.height, 35.2 * data.s, 0.01);
            verify(waitForPolish(card));
            verify(!action.label.truncated);
            tryVerify(() => card.height >= action.mapToItem(card, 0, 0).y + action.height);
        }
        function test_dismiss_ink_and_action_text_match_reading_edges_data() {
            return [
                {
                    tag: "native",
                    s: 1
                },
                {
                    tag: "boosted",
                    s: 1.2247
                }
            ];
        }
        function test_dismiss_ink_and_action_text_match_reading_edges(data) {
            card.sizeBoost = data.s;
            card.entry = value({
                expireTimeout: 0,
                actions: [
                    {
                        identifier: "a",
                        text: "Open"
                    },
                    {
                        identifier: "b",
                        text: "Open elsewhere"
                    }
                ]
            });
            const button = findChild(card, "notificationDismiss");
            compare(button.font.pixelSize, 16);
            compare(button.width, 24);
            compare(button.height, 24);
            const metrics = createTemporaryObject(metricsFactory, scene, {
                font: button.font,
                text: button.glyph
            });
            verify(metrics);
            const inkEnd = (button.label.width - metrics.advanceWidth) / 2 + metrics.tightBoundingRect.x + metrics.tightBoundingRect.width;
            fuzzyCompare(button.label.mapToItem(card, inkEnd, 0).x, card.width - card.readingRight, 0.01);
            const action = findChild(card, "notificationAction");
            tryVerify(() => card.height >= action.mapToItem(card, 0, 0).y + action.height);
            compare(action.horizontalAlignment, Text.AlignLeft);
            fuzzyCompare(action.label.mapToItem(card, 0, 0).x, card.readingLeft, 0.01);
        }
        function test_artwork_is_smaller_and_centred_on_header_data() {
            return [
                {
                    tag: "native-single-line",
                    s: 1,
                    multiline: false
                },
                {
                    tag: "native-multiline",
                    s: 1,
                    multiline: true
                },
                {
                    tag: "boosted-single-line",
                    s: 1.25,
                    multiline: false
                },
                {
                    tag: "boosted-multiline",
                    s: 1.25,
                    multiline: true
                }
            ];
        }
        function test_artwork_is_smaller_and_centred_on_header(data) {
            card.sizeBoost = data.s;
            card.entry = value({
                appIcon: "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='40' height='20'><rect width='40' height='20' fill='red'/></svg>",
                body: data.multiline ? "Body text ".repeat(20) : "",
                plainBody: data.multiline ? "Body text ".repeat(20) : ""
            });
            card.resolveIcon = name => name;
            const artwork = findChild(card, "notificationArtwork");
            verify(artwork);
            tryCompare(artwork, "status", Image.Ready);
            const title = findChild(card, "notificationSummary");
            compare(title.lineCount, 1);
            fuzzyCompare(artwork.width, 20 * data.s, 0.01);
            fuzzyCompare(artwork.height, 20 * data.s, 0.01);
            fuzzyCompare(artwork.x + artwork.width / 2, (13.2 + 24.2 / 2) * data.s, 0.01);
            const dismiss = findChild(card, "notificationDismiss");
            fuzzyCompare(artwork.y + artwork.height / 2, title.y + title.height / 2, 0.01);
            fuzzyCompare(artwork.mapToItem(card, 0, artwork.height / 2).y, dismiss.mapToItem(card, 0, dismiss.height / 2).y, 0.01);
            compare(artwork.verticalAlignment, Image.AlignVCenter);
            fuzzyCompare(artwork.paintedHeight, 10 * data.s, 0.01);
            tryVerify(() => Qt.colorEqual(grabImage(card).pixel(Math.round(artwork.x + artwork.width / 2), Math.round(artwork.y + artwork.height / 2)), "red"));
            card.entry = value();
            const fallback = findChild(card, "notificationArtworkFallback");
            verify(fallback.visible);
            fuzzyCompare(fallback.y + artwork.height / 2, title.y + title.height / 2, 0.01);
            fuzzyCompare(fallback.scale * 22, artwork.width, 0.01);
            card.entry = value({
                summary: "\uf0f3    Alert"
            });
            const glyph = findChild(card, "notificationArtworkGlyph");
            verify(glyph.visible);
            fuzzyCompare(glyph.y + glyph.height / 2, title.y + title.height / 2, 0.01);
            fuzzyCompare(glyph.width, artwork.width, 0.01);
            fuzzyCompare(glyph.font.pixelSize, Math.round(artwork.width / 1.1), 0.01);
        }
        function test_repeat_glyph_and_plain_accessible_text() {
            card.entry = value({
                summary: "\uf0f3    Alert",
                body: "      Message",
                plainBody: "      Message",
                count: 4
            });
            compare(card.summary, "Alert");
            compare(card.body, "Message");
            compare(card.Accessible.name, "Test app. Alert. Message");
            compare(findChild(card, "notificationSummary").text, "Alert");
            const before = findChild(card, "notificationSummary").width;
            card.entry = value({
                summary: "Alert",
                count: 1
            });
            verify(findChild(card, "notificationSummary").width > before);
            card.entry = value({
                summary: "ordinary    words"
            });
            compare(card.summary, "ordinary    words");
        }
        function test_default_click_right_click_and_no_hover_without_default() {
            const title = findChild(card, "notificationSummary");
            const ink = title.color;
            mouseMove(card, 80, 20);
            tryCompare(card, "hovered", true);
            compare(title.color, ink);
            mouseClick(card, 80, 20);
            compare(dismissed.count, 1);
            card.entry = value({
                actions: [
                    {
                        identifier: "default",
                        text: "default"
                    }
                ]
            });
            mouseMove(scene, 10, 10);
            mouseMove(card, 80, 20);
            compare(title.color.toString(), Shared.PopupStyle.quietHoverText.toString());
            mouseClick(card, 80, 20);
            compare(invoked.count, 1);
            compare(invoked.signalArguments[0][0], "default");
            mouseClick(card, 80, 20, Qt.RightButton);
            compare(dismissed.count, 2);
            compare(invoked.count, 1);
        }
        function test_blank_action_labels_do_not_reserve_space_or_remove_default_click_data() {
            return [
                {
                    tag: "native",
                    s: 1
                },
                {
                    tag: "boosted",
                    s: 1.25
                }
            ];
        }
        function test_blank_action_labels_do_not_reserve_space_or_remove_default_click(data) {
            card.sizeBoost = data.s;
            const body = "Message details that wrap onto a second line in the notification card.";
            card.entry = value({
                body: body,
                plainBody: body
            });
            verify(waitForPolish(card));
            const height = card.naturalHeight;
            const labels = ["", " \t\n", undefined];
            for (const label of labels) {
                card.entry = value({
                    body: body,
                    plainBody: body,
                    actions: [
                        {
                            identifier: "default",
                            text: label
                        },
                        {
                            identifier: "empty",
                            text: label
                        }
                    ]
                });
                compare(card.actions.length, 0);
                verify(!card.actionRow.visible);
                verify(card.hasDefault);
                verify(waitForPolish(card));
                compare(card.naturalHeight, height);
                mouseClick(card, 80, 20);
                compare(invoked.signalArguments[invoked.count - 1][0], "default");
            }
            compare(invoked.count, labels.length);
            compare(dismissed.count, 0);
            card.entry = value({
                actions: [
                    {
                        identifier: "default",
                        text: ""
                    }
                ]
            });
            verify(waitForPolish(card));
            fuzzyCompare(card.naturalHeight, 44 * data.s, 0.01);
        }
        function test_blank_labels_do_not_consume_action_or_overflow_slots() {
            card.entry = value({
                actions: [
                    {
                        identifier: "default",
                        text: ""
                    },
                    {
                        identifier: "open",
                        text: "Open"
                    },
                    {
                        identifier: "empty",
                        text: "   "
                    },
                    {
                        identifier: "reply",
                        text: "Reply"
                    }
                ]
            });
            compare(card.actions.map(action => action.identifier), ["open", "reply"]);
            verify(card.actionRow.visible);
            verify(!card.overflowControl.visible);
            verify(card.hasDefault);
        }
        function test_actions_and_overflow_are_not_background_clicks() {
            card.entry = value({
                actions: [
                    {
                        identifier: "default",
                        text: "Edit"
                    },
                    {
                        identifier: "open",
                        text: "Open"
                    },
                    {
                        identifier: "save",
                        text: "Save"
                    }
                ]
            });
            const action = findChild(card, "notificationAction");
            verify(action.visible);
            verify(waitForPolish(card));
            tryVerify(() => card.height >= action.mapToItem(card, 0, 0).y + action.height + 4.4);
            verify(action.enabled);
            mousePress(action, action.width / 2, action.height / 2);
            verify(action.down, "command press, card height " + card.height + ", command position " + action.mapToItem(card, 0, 0) + ", width " + action.width);
            mouseRelease(action, action.width / 2, action.height / 2);
            compare(invoked.count, 1);
            compare(invoked.signalArguments[0][0], "default");
            compare(dismissed.count, 0);
            const overflow = findChild(card, "notificationOverflow");
            verify(overflow.visible);
            mouseClick(overflow, overflow.width / 2, overflow.height / 2);
            tryCompare(card, "menuOpen", true);
            compare(invoked.count, 1);
            verify(waitForPolish(overflow.menuContent));
            const command = findChild(overflow.menuContent, "notificationAction-open");
            verify(command);
            mouseClick(command, command.width / 2, command.height / 2);
            compare(invoked.count, 2);
            compare(invoked.signalArguments[1][0], "open");
            compare(card.menuOpen, false);
        }
        function test_two_actions_then_read_only_has_no_authority() {
            card.entry = value({
                actions: [
                    {
                        identifier: "a",
                        text: "A"
                    },
                    {
                        identifier: "b",
                        text: "B"
                    }
                ]
            });
            compare(findChild(card, "notificationOverflow").visible, false);
            const commands = findChild(card, "notificationAction").parent.children.filter(item => item.objectName === "notificationAction");
            compare(commands.length, 2);
            tryVerify(() => card.height > 44);
            compare(commands[0].width, commands[1].width);
            for (const command of commands)
                mouseClick(command, command.width / 2, command.height / 2);
            compare(invoked.count, 2);
            compare(invoked.signalArguments.map(args => args[0]).sort().join(","), "a,b");
            invoked.clear();
            card.entry = value({
                members: [],
                actions: []
            });
            compare(card.hasDefault, false);
            mouseClick(card, 80, 20);
            compare(invoked.count, 0);
            compare(dismissed.count, 1);
        }
        function test_dismiss_button_and_action_context_click_do_not_invoke_default() {
            card.entry = value({
                expireTimeout: 0,
                actions: [
                    {
                        identifier: "default",
                        text: "Open"
                    }
                ]
            });
            const button = findChild(card, "notificationDismiss");
            mouseClick(button, button.width / 2, button.height / 2);
            compare(dismissed.count, 1);
            compare(invoked.count, 0);
            const action = findChild(card, "notificationAction");
            tryVerify(() => card.height >= action.mapToItem(card, 0, 0).y + action.height);
            mouseClick(action, action.width / 2, action.height / 2, Qt.RightButton);
            compare(dismissed.count, 2);
            compare(invoked.count, 0);
        }
        function test_horizontal_touchpad_projection_and_vertical_passthrough() {
            const vertical = {
                pixelDelta: Qt.point(0, 60),
                phase: Qt.ScrollUpdate,
                accepted: true
            };
            card.swipeWheel(vertical, 1000);
            compare(vertical.accepted, false);
            compare(card.swipeOffset, 0);
            card.swipeWheel({
                pixelDelta: Qt.point(20, 0),
                phase: Qt.ScrollBegin
            }, 1000);
            compare(card.swipeOffset, 20);
            verify(card.pressing);
            card.swipeWheel({
                pixelDelta: Qt.point(30, 0),
                phase: Qt.ScrollUpdate
            }, 1050);
            compare(card.swipeOffset, 50);
            compare(card.releaseVelocity, 600);
            card.swipeWheel({
                pixelDelta: Qt.point(0, 0),
                phase: Qt.ScrollEnd
            }, 1051);
            compare(dismissed.count, 1);
            compare(card.pressing, false);
            card.swipeOffset = 0;
            card.swipeWheel({
                pixelDelta: Qt.point(0, 0),
                phase: Qt.ScrollEnd
            }, 1100);
            compare(dismissed.count, 1);
        }
        function test_hover_and_press_optout_snap_without_double_fade() {
            card.entry = value({
                actions: [
                    {
                        identifier: "default",
                        text: "default"
                    }
                ]
            });
            card.animationsEnabled = true;
            mouseMove(card, 80, 20);
            wait(20);
            card.animationsEnabled = false;
            const title = findChild(card, "notificationSummary");
            compare(title.color.toString(), Shared.PopupStyle.quietHoverText.toString());
            compare(card.opacity, 1);
            compare(card.layer.enabled, false);
            mousePress(card, 80, 20);
            compare(title.color.toString(), Shared.PopupStyle.quietPressedText.toString());
            mouseRelease(card, 80, 20);
        }
        function test_replacement_progress_jumps_and_frozen_height_thaws() {
            card.entry = value({
                hints: {
                    value: 20
                }
            });
            const fill = findChild(card, "notificationProgressFill");
            compare(fill.width, fill.parent.width * .2);
            card.animationsEnabled = true;
            card.entry = value({
                hints: {
                    value: 80
                }
            });
            compare(fill.width, fill.parent.width * .8);
            card.heldHeight = card.height;
            card.frozen = true;
            const height = card.height;
            card.entry = value({
                body: "Long body ".repeat(30),
                plainBody: "Long body ".repeat(30)
            });
            compare(card.height, height);
            card.frozen = false;
            tryVerify(() => card.height > height);
        }
        function test_caret_expands_body_without_hover_expansion_or_tooltip_flicker_data() {
            return [
                {
                    tag: "native",
                    s: 1
                },
                {
                    tag: "boosted",
                    s: 1.2247
                }
            ];
        }
        function test_caret_expands_body_without_hover_expansion_or_tooltip_flicker(data) {
            card.sizeBoost = data.s;
            card.entry = value({
                summary: "A very long summary ".repeat(10),
                body: "A long body ".repeat(30),
                plainBody: "A long body ".repeat(30),
                image: "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='20' height='400'><rect width='20' height='400' fill='white'/></svg>"
            });
            const image = findChild(card, "notificationImage");
            tryCompare(image, "status", Image.Ready);
            verify(image.height <= 88 * data.s);
            compare(image.fillMode, Image.PreserveAspectFit);
            verify(findChild(card, "notificationSummary").truncated);
            const body = findChild(card, "notificationBody");
            compare(body.maximumLineCount, 2);
            tryVerify(() => card.height >= image.mapToItem(card, 0, image.height).y + findChild(card, "notificationSummary").y - 0.01);
            const collapsedHeight = card.height;
            verify(card.Accessible.description.includes(card.body));
            const hoverChanges = createTemporaryQmlObject('import QtTest\nSignalSpy {signalName: "hoveredChanged"}', scene);
            hoverChanges.target = card;
            card.showDismiss = Qt.binding(() => card.hovered);
            mouseMove(body, 15, 10);
            tryCompare(card, "hovered", true);
            const count = hoverChanges.count;
            verify(!findChild(card, "notificationTextTooltip"));
            const dismiss = findChild(card, "notificationDismiss");
            const caret = card.expandControl;
            verify(caret.visible);
            compare(caret.width, 24);
            compare(caret.height, 24);
            compare(caret.x, dismiss.x);
            verify(caret.y >= dismiss.y + dismiss.height);
            const position = caret.mapToItem(card, 0, 0);
            for (let elapsed = 0; elapsed < Style.tooltipDelay * 2; elapsed += 50) {
                wait(50);
                verify(card.hovered);
                verify(dismiss.visible);
                verify(!card.bodyExpanded);
                compare(card.height, collapsedHeight);
                compare(hoverChanges.count, count);
            }
            mouseClick(caret, caret.width / 2, caret.height / 2);
            verify(card.bodyExpanded);
            tryVerify(() => body.lineCount > 2 && !body.truncated);
            tryVerify(() => card.height > collapsedHeight);
            compare(caret.mapToItem(card, 0, 0), position);
            compare(caret.Accessible.name, "Collapse message");
            verify(caret.Accessible.checked);
            mouseMove(scene, 10, 10);
            tryCompare(card, "hovered", false);
            verify(card.bodyExpanded);
            mouseClick(caret, caret.width / 2, caret.height / 2);
            verify(!card.bodyExpanded);
            tryCompare(body, "maximumLineCount", 2);
            tryCompare(card, "height", collapsedHeight);
            compare(caret.mapToItem(card, 0, 0), position);
            compare(invoked.count, 0);
            compare(dismissed.count, 0);
            caret.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Space);
            verify(card.bodyExpanded);
            keyClick(Qt.Key_Space);
            verify(!card.bodyExpanded);
            compare(invoked.count, 0);
            compare(dismissed.count, 0);
        }
        function test_body_disclosure_animates_height_and_only_extra_text_opacity() {
            verify("bodyRevealAmount" in card);
            const message = "Animated message details ".repeat(20);
            card.entry = value({
                body: message,
                plainBody: message
            });
            tryCompare(card.expandControl, "visible", true);
            tryVerify(() => card.height >= card.expandControl.y + 24);
            const collapsed = card.height;
            const title = findChild(card, "notificationSummary");
            const caretPosition = card.expandControl.mapToItem(card, 0, 0);
            const preview = findChild(card, "notificationBodyPreview");
            const extra = findChild(card, "notificationBodyExtra");
            verify(preview && extra);
            card.animationsEnabled = true;
            mouseClick(card.expandControl, 12, 12);
            tryVerify(() => card.bodyAnimating && card.bodyRevealAmount > 0 && card.bodyRevealAmount < 1);
            verify(card.height > collapsed);
            verify(extra.opacity > 0 && extra.opacity < 1);
            compare(preview.opacity, 1);
            compare(title.opacity, 1);
            compare(card.expandControl.mapToItem(card, 0, 0), caretPosition);
            tryCompare(card, "bodyAnimating", false, Style.disclosureMotionDuration * 4);
            compare(card.bodyRevealAmount, 1);
            compare(extra.opacity, 1);
            const expanded = card.height;
            verify(expanded > collapsed);
            mouseClick(card.expandControl, 12, 12);
            tryVerify(() => card.bodyAnimating && card.bodyRevealAmount > 0 && card.bodyRevealAmount < 1);
            verify(card.height > collapsed && card.height < expanded);
            verify(findChild(card, "notificationBody").lineCount > 2);
            verify(extra.opacity > 0 && extra.opacity < 1);
            compare(preview.opacity, 1);
            compare(card.expandControl.mapToItem(card, 0, 0), caretPosition);
            tryCompare(card, "bodyAnimating", false, Style.disclosureMotionDuration * 4);
            compare(card.bodyRevealAmount, 0);
            compare(extra.opacity, 0);
            tryCompare(card, "height", collapsed);
        }
        function test_body_disclosure_reversal_is_continuous_and_optout_snaps() {
            verify("bodyRevealAmount" in card);
            const message = "Animation reversal details ".repeat(20);
            card.entry = value({
                body: message,
                plainBody: message
            });
            tryCompare(card.expandControl, "visible", true);
            card.animationsEnabled = true;
            card.bodyExpanded = true;
            tryVerify(() => card.bodyRevealAmount > 0 && card.bodyRevealAmount < 0.9);
            const expanding = card.bodyRevealAmount;
            card.bodyExpanded = false;
            fuzzyCompare(card.bodyRevealAmount, expanding, 0.001);
            tryVerify(() => card.bodyRevealAmount < expanding);
            const collapsing = card.bodyRevealAmount;
            card.bodyExpanded = true;
            fuzzyCompare(card.bodyRevealAmount, collapsing, 0.001);
            card.animationsEnabled = false;
            compare(card.bodyRevealAmount, 1);
            verify(!card.bodyAnimating);
            card.bodyExpanded = false;
            compare(card.bodyRevealAmount, 0);
            tryVerify(() => card.height === card.nonBodyHeight() + card.bodyViewport.height);
            const height = card.height;
            wait(Style.disclosureMotionDuration * 2);
            compare(card.height, height);
            verify(!card.bodyAnimating);
        }
        function test_caret_only_appears_for_truncated_body_without_adding_a_row() {
            const body = findChild(card, "notificationBody");
            verify(!card.expandControl.visible);
            compare(card.height, 44);
            card.entry = value({
                body: "Short message",
                plainBody: "Short message"
            });
            verify(waitForPolish(card.bodyViewport.parent));
            verify(!card.expandControl.visible);
            compare(body.width, card.width - card.readingLeft - card.readingRight);
            const shortHeight = card.height;
            card.entry = value({
                body: "A complete line\nAnd another line",
                plainBody: "A complete line\nAnd another line",
                safeBody: "A complete line<br>And another line"
            });
            tryCompare(body, "lineCount", 2);
            verify(waitForPolish(card.bodyViewport.parent));
            verify(!card.expandControl.visible);
            verify(card.height > shortHeight);
            card.entry = value({
                body: "A longer message ".repeat(30),
                plainBody: "A longer message ".repeat(30)
            });
            tryCompare(card.expandControl, "visible", true);
            compare(body.lineCount, 2);
            compare(body.width, card.width - card.readingLeft - card.readingRight - card.expandControl.width - 6);
            fuzzyCompare(card.naturalHeight, card.bodyViewport.parent.y + card.bodyViewport.height + findChild(card, "notificationSummary").y, 0.01);
        }
        function test_oversized_expanded_body_scrolls_without_losing_default_click() {
            const message = "A line of message text. ".repeat(100);
            card.expandedHeightLimit = 180;
            card.entry = value({
                body: message,
                plainBody: message,
                actions: [
                    {
                        identifier: "default",
                        text: ""
                    }
                ]
            });
            tryCompare(card.expandControl, "visible", true);
            tryVerify(() => card.height >= card.expandControl.y + card.expandControl.height);
            const fade = findChild(card, "notificationBodyFade");
            verify(fade);
            verify(!fade.enabled);
            mouseClick(card.expandControl, 12, 12);
            verify(card.bodyExpanded);
            const viewport = card.bodyViewport;
            tryVerify(() => viewport.interactive && viewport.contentHeight > viewport.height);
            tryCompare(card, "height", 180);
            verify(fade.enabled);
            verify(fade.active);
            verify(!fade.fadeTop);
            verify(fade.fadeBottom);
            verify(viewport.layer.enabled);
            mouseWheel(viewport, viewport.width / 2, viewport.height / 2, 0, -120);
            tryVerify(() => viewport.contentY > 0);
            verify(fade.fadeTop);
            mouseClick(viewport, viewport.width / 2, viewport.height / 2);
            compare(invoked.count, 1);
            compare(invoked.signalArguments[0][0], "default");
            compare(dismissed.count, 0);
            viewport.contentY = fade.end;
            verify(fade.fadeTop);
            verify(!fade.fadeBottom);
            mouseClick(card.expandControl, 12, 12);
            verify(!card.bodyExpanded);
            compare(viewport.contentY, 0);
            tryVerify(() => !viewport.interactive);
            verify(!fade.enabled);
            verify(!fade.active);
            const verticalEnd = {
                pixelDelta: Qt.point(0, 0),
                phase: Qt.ScrollEnd,
                accepted: true
            };
            card.swipeWheel(verticalEnd);
            verify(!verticalEnd.accepted);
        }
        function test_swipe_projection_and_optout() {
            compare(card.projectedEnd(10, 10000), 1010);
            compare(card.projectedEnd(10, -10000), -990);
            card.swipeOffset = 20;
            compare(card.releaseSwipe(0), false);
            compare(card.swipeOffset, 0);
            card.swipeOffset = 20;
            compare(card.releaseSwipe(400), true);
            compare(dismissed.count, 1);
        }
        function test_settle_can_be_caught_and_optout_finishes() {
            card.animationsEnabled = true;
            card.swipeOffset = 100;
            compare(card.releaseSwipe(0), false);
            const animation = findChild(card, "notificationSettle");
            verify(animation.running);
            compare(animation.duration, Style.settleMotionDuration);
            animation.pause();
            card.swipeOffset = 60;
            const offset = card.swipeOffset;
            card.beginSwipe();
            compare(card.catchOffset, offset);
            wait(30);
            compare(card.swipeOffset, offset);
            card.releaseSwipe(0);
            card.animationsEnabled = false;
            compare(card.swipeOffset, 0);
        }
        function test_cancel_returns_on_settle_without_optout() {
            card.animationsEnabled = true;
            card.swipeOffset = 100;
            compare(card.releaseSwipe(0), false);
            const animation = findChild(card, "notificationSettle");
            verify(animation.running);
            tryCompare(card, "swipeOffset", 0, Style.settleMotionDuration * 3);
            compare(animation.running, false);
            compare(dismissed.count, 0);
        }
        function test_drag_threshold_keeps_click_and_drag_does_not_click() {
            mousePress(card, 80, 20);
            mouseMove(card, 82, 20, 10);
            mouseRelease(card, 82, 20);
            compare(dismissed.count, 1);
            dismissed.clear();
            mousePress(card, 80, 20);
            mouseMove(card, 110, 20, 20);
            mouseMove(card, 250, 20, 20);
            verify(card.swipeOffset > card.width / 2, "drag tracks beyond half width, offset " + card.swipeOffset);
            mouseRelease(card, 250, 20);
            compare(dismissed.count, 1);
            compare(invoked.count, 0);
        }
        function test_pointer_press_catches_settle_and_stationary_release_has_no_stale_fling() {
            card.animationsEnabled = true;
            card.swipeOffset = 100;
            card.releaseSwipe(0);
            const animation = findChild(card, "notificationSettle");
            verify(animation.running);
            animation.pause();
            card.swipeOffset = 60;
            const x = card.swipeOffset;
            mousePress(card, x + 25, 20);
            const caught = card.swipeOffset;
            wait(30);
            compare(card.swipeOffset, caught);
            mouseRelease(card, x + 25, 20);
            dismissed.clear();
            card.animationsEnabled = false;
            mousePress(card, 50, 20);
            mouseMove(card, 80, 20, 20);
            mouseMove(card, 120, 20, 20);
            verify(card.swipeOffset < card.width / 2);
            wait(120);
            mouseRelease(card, 120, 20);
            compare(dismissed.count, 0);
            compare(card.swipeOffset, 0);
        }
    }
}
