pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import QtTest
import ".." as Panel
import "../components" as Shared

Item {
    id: fixture
    // Keep GPU pixel fixtures within the offscreen GL scissor at fractional DPR.
    width: 1920
    height: 1200
    Text {
        id: applicationFontReference
        visible: false
    }
    Component {
        id: controllerFactory
        QtObject {
            property var entries: []
            property var drawnIds: []
            property int mappedCount: 0
            property var invocations: []
            property var dismissed: []
            readonly property int unseen: entries.filter(value => value.missed).length
            function listMapped() {
                mappedCount++;
                for (const value of entries) {
                    value.wasDrawn = true;
                    value.missed = false;
                }
                entries = entries.slice();
            }
            function dismissEntry(value, fromList) {
                if (!value || !fromList)
                    return false;
                dismissed = dismissed.concat([value.key]);
                entries = entries.filter(candidate => candidate !== value);
                return true;
            }
            function invokeEntry(value, identifier) {
                if (!value || !value.members.length || !value.actions.some(action => action.identifier === identifier))
                    return false;
                invocations = invocations.concat([
                    {
                        key: value.key,
                        identifier: identifier
                    }
                ]);
                if (!value.resident)
                    entries = entries.filter(candidate => candidate !== value);
                return true;
            }
        }
    }
    Component {
        id: coordinatorFactory
        Panel.PopupCoordinator {}
    }
    TestCase {
        id: test
        name: "NotificationList"
        when: windowShown
        property var controller
        property var content
        property string contentSource
        property string routingSource
        property string sourceNameResolverSource
        SignalSpy {
            id: closes
            target: test.content || null
            signalName: "closeRequested"
        }
        function initTestCase() {
            // Instantiate the actual service-free inline types, not the class C host.
            const request = new XMLHttpRequest();
            request.open("GET", Qt.resolvedUrl("../NotificationListSurface.qml"), false);
            request.send();
            const source = request.responseText;
            const resolverStart = source.indexOf("            resolveSourceName:");
            sourceNameResolverSource = source.slice(resolverStart + "            resolveSourceName:".length, source.indexOf("            resolveIcon:", resolverStart)).trim().replace(/DesktopEntries\./g, "desktopEntries.");
            routingSource = source.slice(source.indexOf("    function toggle("), source.indexOf("    Instantiator {")).replace(/Quickshell\./g, "platform.").replace(/Hyprland\./g, "compositor.");
            const start = source.indexOf("    component Content: FocusScope {");
            verify(start > 0);
            contentSource = 'pragma ComponentBehavior: Bound\nimport QtQuick\nimport QtQuick.Controls.Basic as Controls\nimport ".."\nimport "../components"\nimport "../components/PanelStyle.js" as Style\nimport "../Notifications.js" as Rules\nimport "../NotificationFrame.js" as Frame\nItem { property alias content: content\n' + source.slice(start, source.lastIndexOf("}")) + '\nContent { id: content; x: 100; y: 40; height: 320; animationsEnabled: false; controller: parent.controller }\nproperty var controller: null\n}';
        }
        function value(key, live = false) {
            return {
                key: key,
                received: new Date(2026, 9, 16, 12, key).getTime(),
                summary: "Message " + key,
                body: "",
                members: live ? [true] : [],
                actions: [],
                hints: {},
                image: "",
                count: 1,
                missed: false,
                urgency: 1,
                expireTimeout: 5000
            };
        }
        function test_history_toggle_explicit_screen_and_ipc_defaults_share_open_close() {
            const route = createTemporaryQmlObject('import QtQuick\nItem {\n' + 'property bool shown: false; property var targetScreen: null\n' + 'property var platform: ({screens: [{name: "first"}, {name: "focused"}, {name: "controls"}]})\n' + 'property var compositor: ({focusedMonitor: {name: "focused"}})\n' + 'property var controller: ({ready: true, listOpen: false})\n' + 'property var opens: []; property int closes: 0; property int dismisses: 0; property int cancels: 0; property int yields: 0\n' + 'property var window: ({viewContent: {open: keyboard => opens = opens.concat([{screen: targetScreen.name, keyboard: keyboard}]), close: () => closes++}})\n' + 'property var coordinator: ({dismiss: () => dismisses++, hosts: [{popup: {cancelMapping: () => cancels++}, childPopup: {cancelMapping: () => cancels++}}]})\n' + 'property var services: ({notificationSurfaces: [{close: () => yields++}]})\n' + routingSource + '\n}', fixture, Qt.resolvedUrl("NotificationHistoryFixture.qml").toString());
            verify(route);
            route.toggle(route.platform.screens[2], false);
            verify(route.shown && route.controller.listOpen);
            compare(route.opens, [
                {
                    screen: "controls",
                    keyboard: false
                }
            ]);
            compare(route.dismisses, 0);
            compare(route.cancels, 0);
            compare(route.yields, 1);
            route.toggle();
            verify(!route.shown && !route.controller.listOpen);
            route.toggle();
            compare(route.opens[1], {
                screen: "focused",
                keyboard: true
            });
            route.close();
            route.compositor = {
                focusedMonitor: null
            };
            route.toggle();
            compare(route.opens[2], {
                screen: "first",
                keyboard: true
            });
            route.close();
            route.controller = {
                ready: false,
                listOpen: false
            };
            route.toggle(route.platform.screens[2], true);
            verify(!route.shown);
            compare(route.opens.length, 3);
        }
        function init() {
            controller = createTemporaryObject(controllerFactory, fixture);
            const wrapper = createTemporaryQmlObject(contentSource, fixture, Qt.resolvedUrl("NotificationListFixture.qml").toString());
            wrapper.controller = controller;
            wrapper.width = fixture.width;
            wrapper.height = fixture.height;
            content = wrapper.content;
            verify(content);
            content.groupSources = false;
            content.surfaceActive = true;
            closes.clear();
        }
        function cleanup() {
            content.close();
            mouseMove(fixture, 10, 10);
        }
        function populate(count) {
            controller.entries = Array.from({
                length: count
            }, (_, index) => value(count - index));
            content.open(true);
            content.frameSubmitted(true);
            content.forceActiveFocus();
            content.focusEntry(controller.entries[0]?.key ?? null);
        }
        function populateSources() {
            content.groupSources = true;
            controller.entries = [7, 6, 5, 4, 3].map(key => Object.assign(value(key, key === 5), {
                    appName: [7, 5, 4].includes(key) ? "Mail" : "Chat",
                    desktopEntry: [7, 5, 4].includes(key) ? "org.mail" : "org.chat"
                }));
            content.open(true);
            content.frameSubmitted(true);
        }
        function test_sources_collapse_by_identity_keep_newest_visible_and_preserve_cards() {
            populateSources();
            compare(content.groups.map(group => group.sourceName), ["Mail", "Chat"]);
            compare(content.groups.map(group => group.slots.length), [3, 2]);
            compare(content.visibleSlots().map(slot => slot.key), [7, 6]);
            const group = content.groups[0];
            const older = group.slots[1].card;
            verify(!older.visible && !older.enabled);
            const start = content.groups[1].y;
            content.toggleSource(group.sourceKey);
            compare(group.reveal, 1);
            verify(older.visible && older.enabled);
            compare(content.visibleSlots().map(slot => slot.key), [7, 5, 4, 6]);
            verify(content.groups[1].y > start);
            verify(older.listY > group.slots[0].card.listY);
            content.toggleSource(group.sourceKey);
            compare(group.reveal, 0);
            compare(group.slots[1].card, older);
            verify(!older.visible && !older.enabled);
            compare(content.groups[1].y, start);
        }
        function test_source_clear_confirms_scope_includes_live_and_keeps_other_sources() {
            populateSources();
            const group = content.groups[0];
            group.clearControl.clicked();
            verify(content.confirming);
            const confirmation = findChild(content, "notificationListConfirmation");
            compare(confirmation.summary, "Clear notifications from Mail?");
            verify(confirmation.body.includes("1"));
            content.cancelClear();
            compare(controller.entries.length, 5);
            verify(group.clearControl.activeFocus);
            content.beginClear(group.sourceKey);
            controller.entries = [Object.assign(value(8), {
                    appName: "Mail",
                    desktopEntry: "org.mail"
                })].concat(controller.entries);
            content.confirmCommand.clicked();
            compare(controller.dismissed.slice().sort(), [4, 5, 7, 8]);
            compare(controller.entries.map(entry => entry.appName), ["Chat", "Chat"]);
            compare(content.groups.length, 1);
            verify(!content.confirming);
            content.beginClear();
            content.confirmCommand.clicked();
            compare(controller.entries.length, 0);
        }
        function test_collapsed_stack_has_inset_clear_in_timestamp_lane_without_backing() {
            populateSources();
            const group = content.groups[0];
            const toggle = group.toggleControl;
            const clear = group.clearControl;
            const card = group.slots[0].card;
            compare(findChild(group, "notificationSourceHeading"), null);
            verify(!toggle.visible);
            verify(clear.visible && clear.enabled);
            verify(clear.x >= 0 && clear.x + clear.width <= group.width);
            verify(clear.y >= 0 && clear.y + clear.height <= card.height);
            compare(clear.background.color.a, 0);
            compare(clear.background.border.width, 0);
            compare(clear.background.width, 28);
            compare(clear.background.height, 28);
            compare(clear.background.radius, 14);
            compare(card.mapToItem(group, 0, 0).y, group.contentTop);
            compare(group.contentTop, 0);
            fuzzyCompare(clear.x + clear.width / 2, card.paintedItem.x + card.dismissControl.x + card.dismissControl.width / 2, 0.001);
            fuzzyCompare(clear.y + clear.height / 2, card.frameOffset.y + card.dismissControl.y + card.dismissControl.height / 2, 0.001);
            mouseMove(card, card.width - 24, 22);
            verify(!card.dismissControl.visible && !card.dismissControl.enabled);
            compare(findChild(card, "notificationReceivedTime").opacity, 0);
            compare(group.stackDepth, 20 * content.s);
            const layers = group.children.filter(child => child.objectName === "notificationSourceLayer");
            compare(layers.length, 2);
            const front = findChild(card, "notificationFrame");
            verify(layers.every(layer => Qt.colorEqual(layer.edge, front.border.color)));
            verify(layers.every(layer => Math.abs(layer.color.a - front.color.a) < 0.01));
            verify(layers[1].color.r < layers[0].color.r && layers[0].color.r < front.color.r);
            verify(layers.every(layer => layer.y < group.contentBottom));
            compare(layers[0].covers.length, 1);
            compare(layers[1].covers.length, 2);
            compare(Math.abs(layers[1].y - layers[0].y), 10 * content.s);
            group.sourceName = "A very long application name that must not cover the Clear command";
            verify(clear.Accessible.name.includes(group.sourceName));
            const x = clear.x;
            card.swipeOffset = 20;
            compare(clear.x, x + 20);
            card.swipeOffset = 0;
        }
        function test_collapsed_backing_never_increases_front_card_opacity() {
            populateSources();
            const card = content.groups[0].slots[0].card;
            const reference = createTemporaryQmlObject('import QtQuick; Rectangle { x: 600; y: 40; width: 40; height: 40 }', fixture);
            reference.color = findChild(card, "notificationFrame").color;
            verify(waitForRendering(content));
            const image = grabImage(fixture);
            const point = card.mapToItem(fixture, 200, card.height - 10);
            const scale = image.width / fixture.width;
            const expected = image.pixel(Math.floor((reference.x + 20) * scale), Math.floor((reference.y + 20) * scale));
            const actual = image.pixel(Math.floor(point.x * scale), Math.floor(point.y * scale));
            fuzzyCompare(actual.r, expected.r, 0.01);
            fuzzyCompare(actual.g, expected.g, 0.01);
            fuzzyCompare(actual.b, expected.b, 0.01);
        }
        function test_single_source_notification_has_no_group_chrome_padding_or_disclosure() {
            content.groupSources = true;
            controller.entries = [Object.assign(value(1), {
                    appName: "Mail",
                    desktopEntry: "org.mail"
                })];
            content.open(false);
            content.frameSubmitted(true);
            const group = content.groups[0];
            const card = group.slots[0].card;
            verify(!group.hasStack);
            compare(group.contentTop, 0);
            compare(group.footerHeight, 0);
            compare(group.stackDepth, 0);
            compare(group.height, card.height);
            compare(card.mapToItem(group, 0, 0).y, 0);
            verify(!group.toggleControl.visible && !group.clearControl.visible);
            verify(!card.disclosureOnClick);
            verify(card.dismissControl.enabled);
            mouseMove(card, card.width - 24, 22);
            tryVerify(() => card.dismissControl.visible);
        }
        function test_expanded_group_clear_keeps_confirmation_scoped_and_cancel_returns_to_x() {
            populateSources();
            const group = content.groups[0];
            content.toggleSource(group.sourceKey);
            const clear = group.clearControl;
            mouseMove(clear, clear.width / 2, clear.height / 2);
            mouseClick(clear, clear.width / 2, clear.height / 2);
            verify(content.confirming);
            compare(content.clearSourceKey, group.sourceKey);
            compare(content.clearEntries.map(entry => entry.key), [7, 5, 4]);
            verify(group.expanded);
            compare(controller.dismissed, []);
            content.cancelClear();
            verify(group.expanded && clear.activeFocus);
            verify(!clear.visualFocus);
        }
        function test_expanded_group_footer_orders_collapse_then_clear_with_scoped_spacing() {
            populateSources();
            const group = content.groups[0];
            const first = group.slots[0].card;
            const older = group.slots[1].card;
            const frame = findChild(first, "notificationFrame");
            compare(frame.height, first.height);
            const top = first.mapToItem(group, 0, 0).y;
            content.toggleSource(group.sourceKey);
            compare(first.mapToItem(group, 0, 0).y, top);
            const collapse = group.toggleControl;
            const clear = group.clearControl;
            verify(collapse.visible && clear.visible);
            compare(clear.background.color.a, Shared.PopupStyle.osdSurface.a);
            compare(clear.background.border.width, 1);
            compare(findChild(first, "notificationReceivedTime").opacity, 1);
            compare(collapse.text, "Collapse");
            verify(findChild(collapse, "notificationSourceChevron"));
            compare(clear.x - collapse.x - collapse.width, 4);
            compare(clear.y, collapse.y);
            compare(collapse.y - group.contentBottom, 8 * content.s);
            compare(group.height, collapse.y + collapse.height);
            compare(content.groups[1].y - group.y - group.height, 24 * content.s);
            compare(content.footerCommand.y - content.listView.height, 16 * content.s);
            compare(content.footerCommand.x + content.footerCommand.width / 2, content.width / 2);
            compare(findChild(older, "notificationFrame").height, older.height);
            mouseMove(first, first.width - 24, 22);
            tryVerify(() => first.dismissControl.visible && first.dismissControl.enabled);
            collapse.clicked();
            verify(!group.expanded && !collapse.visible && first.activeFocus);
            verify(!first.dismissControl.visible && !first.dismissControl.enabled);
            content.groupSources = false;
            compare(content.footerCommand.y - content.listView.height, 8 * content.s);
        }
        function test_rear_corners_have_no_gap_or_double_fill() {
            populateSources();
            const group = content.groups[0];
            const layers = group.children.filter(child => child.objectName === "notificationSourceLayer");
            const front = findChild(group.slots[0].card, "notificationFrame");
            const samples = [
                {
                    x: 200,
                    y: group.contentTop + 5,
                    color: front.color
                },
                {
                    x: 10,
                    y: group.contentTop + group.firstHeight - 3,
                    color: layers[0].color
                },
                {
                    x: 150,
                    y: group.contentTop + group.firstHeight + 4,
                    color: layers[0].color
                },
                {
                    x: 150,
                    y: group.contentTop + group.firstHeight + 14,
                    color: layers[1].color
                }
            ];
            const references = samples.map((sample, index) => {
                const reference = createTemporaryQmlObject('import QtQuick; Rectangle { x: 600; width: 40; height: 40 }', fixture);
                reference.y = 40 + index * 50;
                reference.color = sample.color;
                return reference;
            });
            verify(waitForRendering(fixture));
            const image = grabImage(fixture);
            const scale = image.width / fixture.width;
            for (let index = 0; index < samples.length; index++) {
                const sample = samples[index];
                const reference = references[index];
                const point = group.mapToItem(fixture, sample.x, sample.y);
                const actual = image.pixel(Math.floor(point.x * scale), Math.floor(point.y * scale));
                const expected = image.pixel(Math.floor((reference.x + 20) * scale), Math.floor((reference.y + 20) * scale));
                fuzzyCompare(actual.r, expected.r, 0.015, "red at " + JSON.stringify(sample));
                fuzzyCompare(actual.g, expected.g, 0.015, "green at " + JSON.stringify(sample));
                fuzzyCompare(actual.b, expected.b, 0.015, "blue at " + JSON.stringify(sample));
            }
        }
        function test_clicking_collapsed_card_or_exposed_stack_expands_without_dismissal() {
            populateSources();
            const group = content.groups[0];
            const card = group.slots[0].card;
            mouseClick(card, 80, 20);
            verify(group.expanded);
            compare(controller.dismissed, []);
            content.toggleSource(group.sourceKey);
            mouseClick(group.stackControl, group.width / 2, group.firstHeight + 5 * content.s);
            verify(group.expanded);
            compare(controller.dismissed, []);
            content.toggleSource(group.sourceKey);
            mouseMove(card.dismissControl, 12, 12);
            mouseClick(card.dismissControl, 12, 12);
            compare(controller.dismissed, []);
            verify(content.confirming);
            compare(content.clearSourceKey, group.sourceKey);
            verify(!group.expanded);
            content.cancelClear();
            content.toggleSource(group.sourceKey);
            mouseMove(card.dismissControl, 12, 12);
            mouseClick(card.dismissControl, 12, 12);
            compare(controller.dismissed, [7]);
        }
        function test_rear_tier_border_pixels_keep_front_border_opacity() {
            populateSources();
            const group = content.groups[0];
            const layer = group.children.find(child => child.objectName === "notificationSourceLayer");
            const front = findChild(group.slots[0].card, "notificationFrame");
            const reference = createTemporaryQmlObject('import QtQuick; Rectangle { x: 600; y: 40; width: 80; height: 44; radius: 22; border.width: 1 }', fixture);
            reference.color = layer.color;
            reference.border.color = front.border.color;
            verify(waitForRendering(fixture));
            const image = grabImage(fixture);
            const scale = image.width / fixture.width;
            const point = layer.mapToItem(fixture, layer.width / 2, layer.height - 1);
            const actual = image.pixel(Math.floor(point.x * scale), Math.floor(point.y * scale));
            const expected = image.pixel(Math.floor((reference.x + reference.width / 2) * scale), Math.floor((reference.y + reference.height - 1) * scale));
            fuzzyCompare(actual.r, expected.r, 0.01);
            fuzzyCompare(actual.g, expected.g, 0.01);
            fuzzyCompare(actual.b, expected.b, 0.01);
        }
        function test_collapsed_source_default_action_waits_for_expansion_but_action_button_does_not() {
            content.groupSources = true;
            controller.entries = [2, 1].map(key => Object.assign(value(key, true), {
                    appName: "Mail",
                    actions: [
                        {
                            identifier: "default",
                            text: "Open"
                        }
                    ],
                    resident: true
                }));
            content.open(true);
            content.frameSubmitted(true);
            const group = content.groups[0];
            const card = group.slots[0].card;
            content.focusEntry(2);
            keyClick(Qt.Key_Return);
            verify(group.expanded);
            compare(controller.invocations, []);
            content.toggleSource(group.sourceKey);
            mouseClick(card, 80, 20);
            verify(group.expanded);
            compare(controller.invocations, []);
            content.toggleSource(group.sourceKey);
            card.actionRow.children[0].clicked();
            compare(controller.invocations, [
                {
                    key: 2,
                    identifier: "default"
                }
            ]);
            verify(!group.expanded);
        }
        function test_clear_confirmation_uses_compact_bounded_pill_commands_data() {
            return [
                {
                    tag: "native",
                    scale: 1
                },
                {
                    tag: "boosted",
                    scale: 1.2247
                }
            ];
        }
        function test_clear_confirmation_uses_compact_bounded_pill_commands(data) {
            content.sizeBoost = data.scale;
            populateSources();
            content.beginClear();
            const confirmation = findChild(content, "notificationListConfirmation");
            const cancel = content.cancelCommand;
            const confirm = content.confirmCommand;
            compare(confirm.text, "Clear all");
            compare(cancel.font.pixelSize, 13);
            compare(confirm.font.pixelSize, 13);
            compare(cancel.height, 32);
            compare(confirm.height, 32);
            compare(cancel.width, cancel.implicitWidth);
            compare(confirm.width, confirm.implicitWidth);
            compare(cancel.background.height, 28);
            compare(confirm.background.height, 28);
            compare(cancel.background.radius, 14);
            compare(confirm.background.radius, 14);
            verify(cancel.background.x >= 0);
            verify(cancel.background.width <= cancel.width);
            verify(confirmation.height <= confirmation.naturalHeight + 48 * content.s);
            const cancelBounds = cancel.background.mapToItem(confirmation, 0, 0);
            const confirmBounds = confirm.background.mapToItem(confirmation, 0, 0);
            verify(cancelBounds.x + cancel.background.width < confirmBounds.x);
            content.cancelClear();
            content.beginClear(content.groups[0].sourceKey);
            compare(confirm.text, "Clear");
            compare(cancel.width, cancel.implicitWidth);
            compare(confirm.width, confirm.implicitWidth);
        }
        function test_source_disclosure_moves_cards_down_and_up_without_fading_and_reverses() {
            populateSources();
            content.animationsEnabled = true;
            wait(120);
            const group = content.groups[0];
            const card = group.slots[1].card;
            const following = content.groups[1];
            const resting = following.y;
            content.toggleSource(group.sourceKey);
            verify(group.animating);
            wait(60);
            verify(group.reveal > 0 && group.reveal < 1);
            const position = card.listY;
            verify(position > group.slots[0].y && position < group.slots[0].y + group.slots[0].height + 8 * content.s);
            verify(group.slots[1].cardClip.clip);
            verify(group.slots[1].cardClip.y >= group.slots[0].height);
            fuzzyCompare(card.mapToItem(group.body, 0, 0).y, card.listY - group.y - group.contentTop, 0.001);
            verify(!card.enabled);
            compare(card.opacity, 1);
            verify(following.y > resting);
            content.toggleSource(group.sourceKey);
            fuzzyCompare(card.listY, position, 0.001);
            wait(60);
            verify(card.listY < position);
            tryCompare(group, "reveal", 0);
            tryCompare(group, "animating", false);
            compare(following.y, resting);
            verify(!card.visible);
            content.toggleSource(group.sourceKey);
            tryCompare(group, "reveal", 1);
            tryVerify(() => card.enabled);
            verify(card.listY > position);
            content.toggleSource(group.sourceKey);
            wait(50);
            content.animationsEnabled = false;
            compare(group.reveal, 0);
            verify(!group.animating);
        }
        function test_source_disclosure_queues_arrivals_and_keyboard_skips_collapsed_cards() {
            populateSources();
            content.focusEntry(7);
            keyClick(Qt.Key_Down);
            compare(content.focusedKey, 6);
            content.focusEntry(7);
            keyClick(Qt.Key_Right);
            verify(content.groups[0].expanded);
            keyClick(Qt.Key_Tab);
            verify(content.groups[0].toggleControl.activeFocus);
            keyClick(Qt.Key_Tab);
            verify(content.groups[0].clearControl.activeFocus);
            content.focusEntry(5);
            keyClick(Qt.Key_Left);
            compare(content.focusedKey, 7);
            verify(!content.groups[0].expanded);
            content.animationsEnabled = true;
            content.toggleSource(content.groups[0].sourceKey);
            controller.entries = [Object.assign(value(8), {
                    appName: "Calendar",
                    desktopEntry: "org.calendar"
                })].concat(controller.entries);
            compare(content.groups.length, 2);
            tryCompare(content, "frozen", false);
            tryVerify(() => content.groups.length === 3);
            compare(content.groups[0].sourceName, "Calendar");
        }
        function test_source_arrival_reorders_groups_without_resetting_expansion_or_focus() {
            populateSources();
            const mail = content.groups[0];
            content.toggleSource(mail.sourceKey);
            content.focusEntry(5);
            controller.entries = [Object.assign(value(8), {
                    appName: "Chat",
                    desktopEntry: "org.chat.desktop"
                })].concat(controller.entries);
            compare(content.groups.map(group => group.sourceName), ["Chat", "Mail"]);
            compare(content.groups[1], mail);
            verify(mail.expanded);
            compare(content.focusedKey, 5);
            verify(mail.slots[1].card.activeFocus);
            compare(content.visibleSlots().map(slot => slot.key), [8, 7, 5, 4]);
        }
        function test_source_display_name_resolution_keeps_grouping_and_clear_identity() {
            content.resolveSourceName = entry => entry.desktopEntry === "org.mail" ? "Mail display name" : entry.appName;
            populateSources();
            const group = content.groups[0];
            compare(group.sourceName, "Mail display name");
            compare(group.sourceKey, "desktop:org.mail");
            compare(group.slots.length, 3);
            content.beginClear(group.sourceKey);
            compare(findChild(content, "notificationListConfirmation").summary, "Clear notifications from Mail display name?");
            content.confirmCommand.clicked();
            compare(controller.entries.map(entry => entry.appName), ["Chat", "Chat"]);
        }
        function test_production_source_name_resolver_looks_up_desktop_then_sender_ids() {
            const resolver = createTemporaryQmlObject('import QtQuick\nimport "../Notifications.js" as Rules\nQtObject {\n' + 'id: fixture; property var lookups: []\n' + 'property var names: ({"com.slack.Slack": {name:"Slack"}, "org.mail": {name:"Localized Mail"}})\n' + 'function findEntry(id) { lookups = lookups.concat([id]); return names[id] || null; }\n' + 'property var desktopEntries: ({byId: id => fixture.findEntry(id)})\n' + 'property var resolveSourceName: ' + sourceNameResolverSource + '\n}', fixture, Qt.resolvedUrl("SourceNameResolverFixture.qml").toString());
            verify(resolver);
            compare(resolver.resolveSourceName({
                desktopEntry: " com.slack.Slack.desktop ",
                appName: "raw sender"
            }), "Slack");
            compare(resolver.lookups, ["com.slack.Slack"]);
            resolver.lookups = [];
            compare(resolver.resolveSourceName({
                desktopEntry: "missing",
                appName: "com.slack.Slack"
            }), "Slack");
            compare(resolver.lookups, ["missing", "com.slack.Slack"]);
            compare(resolver.resolveSourceName({
                desktopEntry: "org.mail",
                appName: "Mail"
            }), "Localized Mail");
            compare(resolver.resolveSourceName({
                appName: "org.example.Editor"
            }), "Editor");
            compare(resolver.resolveSourceName({
                appName: "notify-send"
            }), "notify-send");
        }
        function test_source_collapse_clamps_bottom_and_runtime_rollback_restores_flat_cards() {
            content.groupSources = true;
            populate(20);
            const group = content.groups[0];
            const first = group.slots[0].card;
            content.toggleSource(group.sourceKey);
            content.listView.contentY = content.scroll.maximumY;
            verify(content.listView.contentY > 0);
            content.toggleSource(group.sourceKey);
            compare(content.scroll.maximumY, 0);
            compare(content.listView.contentY, 0);
            content.groupSources = false;
            compare(content.groups.length, 0);
            compare(content.visibleSlots().length, 20);
            compare(content.slots[0].card, first);
            verify(content.slots.every(slot => slot.card.visible && slot.card.enabled));
            compare(content.slots[1].card.y, content.slots[0].height + 8 * content.s);
            content.groupSources = true;
            compare(content.groups.length, 1);
            compare(content.visibleSlots().length, 1);
        }
        function test_received_time_uses_quiet_application_font_without_display_boost_data() {
            return [
                {
                    tag: "native",
                    scale: 1
                },
                {
                    tag: "boosted",
                    scale: 1.2247
                }
            ];
        }
        function test_received_time_uses_quiet_application_font_without_display_boost(data) {
            content.sizeBoost = data.scale;
            populate(1);
            const card = content.slots[0].card;
            const time = findChild(card, "notificationReceivedTime");
            verify(time);
            compare(time.font.pixelSize, 13);
            compare(time.font.family, applicationFontReference.font.family);
            compare(time.font.family, card.messageFont.family);
            verify(card.trailingLaneWidth >= time.implicitWidth);
        }
        function test_history_alignment_preserves_scroll_motion_and_frame_clearance() {
            const dpr = 4 / 3;
            content.frameDevicePixelRatio = dpr;
            content.sizeBoost = Math.sqrt(1.5);
            content.x = 100.5;
            content.y = 62.25;
            populate(12);
            const card = content.slots[0].card;
            const viewport = content.listView.parent;
            const offset = Qt.point(card.frameOffset.x, card.frameOffset.y);
            verify(viewport.clip);
            verify(!content.listView.clip);
            fuzzyCompare(viewport.width * dpr, Math.round(viewport.width * dpr), 0.00001);
            fuzzyCompare(viewport.height * dpr, Math.round(viewport.height * dpr), 0.00001);
            const point = card.paintedItem.mapToItem(viewport, 0, 0);
            verify(point.x >= 0 && point.y >= 0);
            verify(point.x + card.width <= viewport.width);
            content.scroll.velocity = 100;
            content.scroll.momentum.running = true;
            verify(card.frameAlignmentMoving);
            content.listView.contentY += 13.29;
            compare(card.frameOffset, offset);
            content.scroll.stop();
            verify(!card.frameAlignmentMoving);
            tryVerify(() => Math.abs(card.frameOffset.y - offset.y) > 0.001);
            const reference = createTemporaryQmlObject('import QtQuick; import ".."; OsdPresentation { animationsEnabled: false }', fixture, Qt.resolvedUrl("HistoryPhaseReference.qml").toString());
            reference.sizeScale = content.sizeBoost;
            const osd = reference.children[0];
            const position = card.paintedItem.mapToItem(fixture, 0, 0);
            fuzzyCompare((position.x - osd.x) * dpr, Math.round((position.x - osd.x) * dpr), 0.00001);
            fuzzyCompare((position.y - osd.y) * dpr, Math.round((position.y - osd.y) * dpr), 0.00001);
        }
        function test_history_edge_fade_layer_preserves_osd_perimeter_pixels_data() {
            return [
                {
                    tag: "first",
                    index: 0,
                    scroll: 0
                },
                {
                    tag: "interior",
                    index: 1,
                    scroll: 0
                },
                {
                    tag: "scrolled",
                    index: 1,
                    scroll: 13.29
                }
            ];
        }
        function test_history_edge_fade_layer_preserves_osd_perimeter_pixels(data) {
            // Keep the compared edges within the offscreen GL scissor at 1, 4/3 and 2.
            createTemporaryQmlObject('import QtQuick; Rectangle { anchors.fill: parent; color: "#181615"; z: -1 }', fixture, Qt.resolvedUrl("HistoryPixelBackdrop.qml").toString());
            const dpr = fixture.Screen.devicePixelRatio;
            content.frameDevicePixelRatio = dpr;
            content.sizeBoost = Math.max(1, Math.min(1.25, Math.sqrt(2 / dpr)));
            content.x = Math.round(100.3 * dpr) / dpr;
            content.y = 624;
            controller.entries = Array.from({
                length: 12
            }, (_, index) => value(12 - index));
            content.open(false);
            content.frameSubmitted(true);
            content.listView.contentY = data.scroll;
            const card = content.slots[data.index].card;
            const reference = createTemporaryQmlObject('import QtQuick; import ".."; OsdPresentation { x: 600; y: 624; animationsEnabled: false }', fixture, Qt.resolvedUrl("HistoryPixelReference.qml").toString());
            reference.sizeScale = content.sizeBoost;
            verify(content.edgeFade.active);
            verify(content.listView.parent.layer.enabled);
            verify(waitForRendering(fixture));
            const image = grabImage(fixture);
            const a = reference.children[0].mapToItem(fixture, 0, 0);
            const b = card.paintedItem.mapToItem(fixture, 0, 0);
            const width = Math.ceil(card.width * dpr);
            const height = Math.ceil(card.height * dpr);
            let mismatches = 0;
            let first = "";
            for (let y = 0; y <= height; y++) {
                for (let x = 0; x <= width; x++) {
                    if (Math.min(x, y, width - x, height - y) > 3)
                        continue;
                    const expected = image.pixel(Math.floor(a.x * dpr) + x, Math.floor(a.y * dpr) + y);
                    const actual = image.pixel(Math.floor(b.x * dpr) + x, Math.floor(b.y * dpr) + y);
                    const delta = Math.max(Math.abs(actual.r - expected.r), Math.abs(actual.g - expected.g), Math.abs(actual.b - expected.b), Math.abs(actual.a - expected.a));
                    if (delta > 1 / 255 + 0.00001) {
                        mismatches++;
                        if (!first)
                            first = x + "," + y + " " + actual + " vs " + expected;
                    }
                }
            }
            compare(mismatches, 0, "layered history perimeter mismatches, first: " + first);
        }
        function press(key, modifiers = Qt.NoModifier, repeat = false) {
            const event = {
                key: key,
                modifiers: modifiers,
                isAutoRepeat: repeat,
                accepted: false
            };
            content.handleKey(event);
            return event;
        }
        function averageAlpha(image, x, y) {
            let alpha = 0;
            for (let dy = 0; dy < 2; dy++) {
                for (let dx = 0; dx < 2; dx++)
                    alpha += image.alpha(x + dx, y + dy);
            }
            return alpha / 4;
        }
        function openGestureMenu(arrival = false, key = Qt.Key_Menu, modifiers = Qt.NoModifier) {
            const entry = value(1, true);
            entry.actions = ["default", "one", "two", "three"].map(identifier => ({
                        identifier: identifier,
                        text: identifier
                    }));
            controller.entries = [entry];
            content.open(true);
            content.frameSubmitted(true);
            const card = content.focusedCard;
            keyClick(key, modifiers);
            verify(card.menuOpen);
            if (arrival)
                controller.entries = [value(2)].concat(controller.entries);
            return card;
        }
        function closeGestureMenuSynchronously(arrival = false) {
            const card = openGestureMenu(arrival);
            card.closeDropdown();
            verify(!card.menuOpen);
            verify(content.pendingFocusReturn !== null);
            return card;
        }
        function test_first_frame_clears_missed_but_request_and_cancelled_mapping_do_not() {
            const entry = value(1);
            entry.missed = true;
            controller.entries = [entry];
            content.open(true);
            compare(controller.unseen, 1);
            content.frameSubmitted(false);
            compare(controller.mappedCount, 0);
            content.close();
            content.frameSubmitted(true);
            compare(controller.unseen, 1);
            content.open(true);
            content.frameSubmitted(true);
            compare(controller.unseen, 0);
            compare(controller.mappedCount, 1);
            compare(content.missedKeys, [1]);
            content.frameSubmitted(true);
            compare(controller.mappedCount, 1);
            content.close();
            compare(content.missedKeys, []);
            compare(content.listView.contentY, content.listView.originY);
        }
        function test_keyboard_no_wrap_home_end_page_and_identity() {
            populate(30);
            press(Qt.Key_Up);
            compare(content.focusedKey, 30);
            press(Qt.Key_Down);
            compare(content.focusedKey, 29);
            press(Qt.Key_PageDown);
            verify(content.focusedKey < 29);
            press(Qt.Key_PageUp);
            verify(content.focusedKey >= 29);
            press(Qt.Key_End);
            compare(content.focusedKey, 1);
            press(Qt.Key_Down);
            compare(content.focusedKey, 1);
            press(Qt.Key_Home);
            compare(content.focusedKey, 30);
            controller.entries = [value(31)].concat(controller.entries);
            compare(content.focusedKey, 30);
        }
        function test_delete_ignores_autorepeat_and_readonly_enter_dismisses() {
            populate(3);
            press(Qt.Key_Delete, Qt.NoModifier, true);
            compare(controller.entries.length, 3);
            press(Qt.Key_Delete);
            compare(controller.entries.length, 2);
            compare(content.focusedKey, 2);
            press(Qt.Key_Return);
            compare(controller.entries.length, 1);
            compare(controller.invocations, []);
        }
        function test_clear_confirmation_clearance_keeps_region_cancel_and_includes_live() {
            controller.entries = [value(1, true)];
            content.open(true);
            content.frameSubmitted(true);
            const trigger = content.footerCommand;
            const rect = trigger.mapToItem(content, 0, 0);
            const region = content.inputRegion.height;
            content.beginClear();
            verify(content.cancelCommand.activeFocus);
            compare(content.inputRegion.height >= region, true);
            const verb = content.confirmCommand;
            const at = verb.mapToItem(content, 0, 0);
            verify(at.x + verb.width <= rect.x || at.x >= rect.x + trigger.width || at.y + verb.height <= rect.y || at.y >= rect.y + trigger.height, "confirming verb overlaps old footer trigger");
            press(Qt.Key_Escape);
            verify(!content.confirming);
            verify(trigger.activeFocus);
            compare(controller.entries.length, 1);
            content.beginClear();
            content.clearAll();
            compare(controller.entries.length, 0);
            compare(controller.dismissed, [1]);
            verify(content.shown);
            verify(findChild(content, "notificationListEmpty").visible);
            verify(!trigger.visible);
        }
        function test_empty_and_history_cards_share_header_centred_artwork() {
            populate(0);
            const empty = findChild(content, "notificationListEmpty");
            verify(empty.visible);
            const emptyArtwork = findChild(empty, "notificationArtwork");
            const emptyTitle = findChild(empty, "notificationSummary");
            compare(emptyTitle.lineCount, 1);
            compare(emptyTitle.text, "No notifications");
            fuzzyCompare(emptyArtwork.y + emptyArtwork.height / 2, empty.height / 2, 0.01);
            fuzzyCompare(emptyArtwork.y + emptyArtwork.height / 2, emptyTitle.y + emptyTitle.height / 2, 0.01);
            populate(1);
            const card = content.slots[0].card;
            const artwork = findChild(card, "notificationArtwork");
            const title = findChild(card, "notificationSummary");
            compare(title.lineCount, 1);
            fuzzyCompare(artwork.y + artwork.height / 2, title.y + title.height / 2, 0.01);
        }
        function test_empty_state_is_content_sized_centred_and_has_matching_input_bounds_data() {
            return [
                {
                    tag: "native",
                    scale: 1
                },
                {
                    tag: "boosted",
                    scale: 1.2247
                }
            ];
        }
        function test_empty_state_is_content_sized_centred_and_has_matching_input_bounds(data) {
            content.sizeBoost = data.scale;
            content.frameDevicePixelRatio = 4 / 3;
            populate(0);
            const empty = findChild(content, "notificationListEmpty");
            const title = findChild(empty, "notificationSummary");
            verify(waitForPolish(empty));
            verify(empty.width < content.width * 0.8);
            fuzzyCompare(empty.x + empty.width / 2, content.width / 2, 0.01);
            fuzzyCompare(empty.width, Math.ceil(empty.readingLeft + title.implicitWidth + empty.readingRight), 0.01);
            compare(content.inputRegion.x, empty.x - content.frameClearance);
            compare(content.inputRegion.width, empty.width + 2 * content.frameClearance);
            content.width = 160;
            compare(empty.width, 160);
            compare(empty.x, 0);
            populate(1);
            compare(content.inputRegion.x, -content.frameClearance);
            compare(content.inputRegion.width, content.width + 2 * content.frameClearance);
        }
        function test_clear_all_is_a_compact_floating_hover_pill_data() {
            return [
                {
                    tag: "native",
                    scale: 1
                },
                {
                    tag: "boosted",
                    scale: 1.2247
                }
            ];
        }
        function test_grouped_clear_all_stays_centred_and_close_to_short_or_scrolling_content_data() {
            return [
                {
                    tag: "short",
                    count: 1
                },
                {
                    tag: "scrolling",
                    count: 12
                }
            ];
        }
        function test_grouped_clear_all_stays_centred_and_close_to_short_or_scrolling_content(data) {
            content.groupSources = true;
            content.sizeBoost = 1.2247;
            controller.entries = Array.from({
                length: data.count
            }, (_, index) => Object.assign(value(data.count - index), {
                    appName: "Source " + index
                }));
            content.open(false);
            content.frameSubmitted(true);
            const button = content.footerCommand;
            fuzzyCompare(button.x + button.width / 2, content.width / 2, 0.001);
            fuzzyCompare(button.y - content.listView.height, 16 * content.s, 0.001);
            fuzzyCompare(content.inputRegion.height, button.y + button.height, 0.001);
            verify(button.y + button.height <= content.height);
            if (data.count === 1)
                compare(content.listView.height, content.entriesHeight);
            else
                verify(content.listView.height < content.entriesHeight);
        }
        function test_clear_all_is_a_compact_floating_hover_pill(data) {
            content.sizeBoost = data.scale;
            populate(1);
            const button = content.footerCommand;
            verify(button.visible);
            compare(findChild(content, "notificationListFooter"), null);
            compare(button.font.pixelSize, 13);
            verify(button.width < content.width / 2);
            fuzzyCompare(button.x + button.width / 2, content.width / 2, 0.01);
            fuzzyCompare(button.width, Math.ceil(button.implicitWidth), 0.01);
            compare(button.leftPadding, button.rightPadding);
            compare(button.leftPadding, 16);
            compare(button.topPadding, 4);
            compare(button.bottomPadding, 4);
            compare(button.height, button.implicitHeight);
            compare(button.height, 32);
            const border = button.background.border.color.toString();
            const rest = grabImage(content);
            const middle = Math.floor(button.x + button.width / 2);
            const top = Math.floor(button.y);
            mouseMove(button, button.width / 2, button.height / 2);
            tryCompare(button, "hovered", true);
            compare(button.background.color.toString(), Shared.PopupStyle.hoverFill.toString());
            compare(button.background.width, button.width);
            compare(button.background.height, button.height);
            compare(button.background.x, 0);
            compare(button.background.y, 0);
            compare(button.background.border.width, 1);
            compare(button.background.border.color.toString(), border);
            fuzzyCompare(button.background.radius, button.background.height / 2, 0.01);
            const label = button.label.mapToItem(button, 0, 0);
            fuzzyCompare(label.y + button.label.height / 2, button.background.y + button.background.height / 2, 0.5);
            fuzzyCompare(label.x, button.width - label.x - button.label.width, 0.01);
            const hovered = grabImage(content);
            verify(Qt.colorEqual(hovered.pixel(middle, top + 2), Shared.PopupStyle.hoverFill));
            verify(Qt.colorEqual(hovered.pixel(middle, Math.floor(button.y + button.height) - 3), Shared.PopupStyle.hoverFill));
            verify(Qt.colorEqual(hovered.pixel(middle, top), rest.pixel(middle, top)));
            // The space beside the floating command has no former stadium backing.
            verify(Qt.colorEqual(hovered.pixel(4, Math.floor(button.y + button.height / 2)), hovered.pixel(4, Math.floor(button.y - 4 * data.scale))));
            mouseClick(button, button.width / 2, button.height / 2);
            verify(content.confirming);
            verify(content.cancelCommand.activeFocus);
            compare(controller.entries.length, 1);
        }
        function test_thirty_entries_fade_boundaries_and_click_under_top_ramp() {
            populate(30);
            verify(!content.edgeFade.fadeTop);
            verify(content.edgeFade.fadeBottom);
            verify(waitForRendering(content));
            const atStart = grabImage(content);
            verify(averageAlpha(atStart, 150, 8) > 0);
            compare(averageAlpha(atStart, 150, 8), averageAlpha(atStart, 150, 60));
            content.listView.contentY = 130;
            verify(content.edgeFade.fadeTop);
            verify(content.edgeFade.fadeBottom);
            content.listView.contentY = content.listView.contentHeight - content.listView.height;
            verify(content.edgeFade.fadeTop);
            verify(!content.edgeFade.fadeBottom);
            compare(content.slots[29].card.y + content.slots[29].card.height, content.listView.contentHeight);
            verify(waitForRendering(content));
            const atEnd = grabImage(content);
            const lastBottom = Math.round(content.listView.height);
            verify(averageAlpha(atEnd, 150, lastBottom - 8) > 0);
            compare(averageAlpha(atEnd, 150, lastBottom - 8), averageAlpha(atEnd, 150, lastBottom - 60));
            content.listView.contentY = 52;
            const card = content.slots[1].card;
            press(Qt.Key_Down);
            verify(card.activeFocus);
            const dismiss = card.dismissControl;
            verify(dismiss.visible);
            // Put the target's centre in the top alpha ramp. Input is not masked by alpha.
            content.listView.contentY = card.y + dismiss.y + dismiss.height / 2 - 8;
            verify(waitForRendering(content));
            const old = controller.entries.length;
            mouseClick(dismiss, dismiss.width / 2, dismiss.height / 2);
            compare(controller.entries.length, old - 1);
        }
        function test_scroll_anchor_arrival_and_wheel_step() {
            populate(30);
            content.listView.contentY = 130;
            const anchor = content.slots.find(slot => slot.y + slot.height > 130);
            const before = anchor.y - content.listView.contentY;
            controller.entries = [value(31)].concat(controller.entries);
            const after = content.slots.find(slot => slot.key === anchor.key);
            compare(after.y - content.listView.contentY, before);
            const position = content.listView.contentY;
            content.scroll.stepWheel(-240);
            tryCompare(content.listView, "contentY", position + 240);
            content.scroll.move(17);
            compare(content.listView.contentY, position + 223);
        }
        function test_time_lane_readonly_authority_and_absolute_labels() {
            populate(1);
            content.now = new Date(2026, 9, 16, 18, 0);
            const card = content.slots[0].card;
            compare(card.timeLabel, "12:01");
            verify(card.readOnly);
            verify(!card.hasDefault);
            compare(card.actions, []);
            verify(card.trailingLaneWidth >= 35.2);
            verify(card.Accessible.description.includes("Enter to dismiss"));
            content.now = new Date(2026, 9, 20, 18, 0);
            compare(card.timeLabel, "Fri");
            content.now = new Date(2026, 9, 25, 18, 0);
            compare(card.timeLabel, "16 Oct");
        }
        function test_initial_focus_keeps_time_until_real_keyboard_navigation_data() {
            return [
                {
                    tag: "pointer-open",
                    keyboard: false
                },
                {
                    tag: "keyboard-open",
                    keyboard: true
                }
            ];
        }
        function test_initial_focus_keeps_time_until_real_keyboard_navigation(data) {
            mouseMove(fixture, 10, 10);
            controller.entries = [value(2), value(1)];
            content.open(data.keyboard);
            content.frameSubmitted(true);
            const first = content.slots[0].card;
            const second = content.slots[1].card;
            verify(first.activeFocus);
            compare(first.dismissAmount, 0);
            compare(findChild(first, "notificationReceivedTime").opacity, 1);
            press(Qt.Key_Down);
            verify(second.activeFocus);
            compare(first.dismissAmount, 0);
            compare(second.dismissAmount, 1);
            compare(findChild(second, "notificationReceivedTime").opacity, 0);
            content.surfaceActive = false;
            for (const slot of content.slots) {
                compare(slot.card.dismissAmount, 0);
                compare(findChild(slot.card, "notificationReceivedTime").opacity, 1);
            }
        }
        function test_inactive_surface_drops_hover_controls_and_pointer_freeze() {
            populate(2);
            const card = content.slots[0].card;
            mouseMove(card, 80, 20);
            tryCompare(content, "frozen", true);
            compare(card.dismissAmount, 1);
            content.surfaceActive = false;
            compare(card.dismissAmount, 0);
            compare(findChild(card, "notificationReceivedTime").opacity, 1);
            verify(!content.frozen);
        }
        function test_caret_updates_frozen_footer_region_without_admitting_arrivals_or_stealing_focus() {
            const entry = value(2);
            entry.body = "Long notification body ".repeat(8);
            controller.entries = [entry, value(1)];
            content.open(true);
            content.frameSubmitted(true);
            const card = content.slots[0].card;
            const height = card.height;
            const footerY = content.footerCommand.y;
            const inputHeight = content.inputRegion.height;
            const key = content.focusedKey;
            mouseMove(card, 80, 20);
            verify(waitForPolish(card));
            verify(!card.bodyExpanded);
            compare(card.height, height);
            const caret = card.expandControl;
            verify(caret.visible);
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.height > height);
            tryCompare(card, "height", card.naturalHeight);
            verify(findChild(card, "notificationBody").lineCount > 2);
            compare(content.slots[0].card, card);
            compare(content.slots[1].card.y, card.height + 8);
            compare(content.footerCommand.y - footerY, card.height - height);
            compare(content.inputRegion.height - inputHeight, card.height - height);
            compare(content.focusedKey, key);
            compare(content.listView.contentY, content.listView.originY);
            controller.entries = [value(3)].concat(controller.entries);
            compare(content.slots.map(slot => slot.key), [2, 1]);
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryCompare(card, "height", height);
            verify(content.frozen);
            compare(content.slots.map(slot => slot.key), [2, 1]);
            compare(content.footerCommand.y, footerY);
            compare(content.inputRegion.height, inputHeight);
            compare(controller.dismissed, []);
            compare(controller.invocations, []);
            mouseMove(fixture, 10, 10);
            tryCompare(content, "frozen", false);
            tryCompare(content, "entriesHeight", height + 44 + 44 + 16);
            compare(content.focusedKey, key);
            compare(content.slots.map(slot => slot.key), [3, 2, 1]);
        }
        function test_animated_caret_tracks_history_viewport_footer_and_holds_arrivals_after_pointer_leave() {
            content.height = 700;
            const entry = value(2);
            entry.body = "Long notification body ".repeat(8);
            controller.entries = [entry, value(1)];
            content.open(true);
            content.frameSubmitted(true);
            const card = content.slots[0].card;
            const following = content.slots[1].card;
            verify(waitForPolish(card));
            const collapsed = card.height;
            const caret = card.expandControl;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.height > collapsed);
            const expanded = card.height;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryCompare(card, "height", collapsed);
            content.animationsEnabled = true;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.bodyRevealAmount > 0.1 && card.bodyRevealAmount < 0.9);
            verify(card.frameAlignmentMoving);
            verify(following.frameAlignmentMoving);
            wait(0);
            verify(card.height > collapsed && card.height < expanded);
            compare(following.y, card.height + 8);
            compare(content.listView.height, card.height + following.height + 8);
            compare(content.footerCommand.y, content.listView.height + 8);
            compare(content.inputRegion.height, content.footerCommand.y + content.footerCommand.height);
            const followingHeight = following.height;
            controller.entries[1].body = "Queued body ".repeat(30);
            controller.entries = controller.entries.slice();
            compare(following.height, followingHeight);
            mouseMove(fixture, 10, 10);
            verify(content.frozen);
            compare(following.height, followingHeight);
            controller.entries = [value(3)].concat(controller.entries);
            compare(content.slots.map(slot => slot.key), [2, 1]);
            tryCompare(card, "bodyAnimating", false);
            tryCompare(card, "height", expanded);
            tryCompare(content, "frozen", false);
            verify(!card.frameAlignmentMoving);
            verify(!following.frameAlignmentMoving);
            tryVerify(() => following.height > followingHeight);
            tryCompare(content, "entriesHeight", expanded + following.height + 44 + 16);
            compare(content.slots.map(slot => slot.key), [3, 2, 1]);
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.bodyRevealAmount > 0.1 && card.bodyRevealAmount < 0.9);
            wait(0);
            verify(card.height > collapsed && card.height < expanded);
            compare(following.y, card.y + card.height + 8);
            compare(content.footerCommand.y, content.entriesHeight + 8);
            compare(content.inputRegion.height, content.footerCommand.y + content.footerCommand.height);
            tryCompare(card, "bodyAnimating", false);
            tryCompare(card, "height", collapsed);
            compare(following.y, card.y + collapsed + 8);
            compare(content.footerCommand.y, content.entriesHeight + 8);
        }
        function test_history_animated_caret_reversal_keeps_current_height_and_footer() {
            content.height = 700;
            const entry = value(2);
            entry.body = "Long notification body ".repeat(8);
            controller.entries = [entry, value(1)];
            content.open(true);
            content.frameSubmitted(true);
            const card = content.slots[0].card;
            verify(waitForPolish(card));
            const collapsed = card.height;
            content.animationsEnabled = true;
            const caret = card.expandControl;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.bodyRevealAmount > 0.1 && card.bodyRevealAmount < 0.9);
            const amount = card.bodyRevealAmount;
            const height = card.height;
            const footerY = content.footerCommand.y;
            caret.clicked();
            compare(card.bodyRevealAmount, amount);
            compare(card.height, height);
            compare(content.footerCommand.y, footerY);
            verify(card.bodyAnimating);
            tryVerify(() => card.bodyRevealAmount < amount);
            wait(0);
            compare(content.slots[1].card.y, card.height + 8);
            compare(content.footerCommand.y, content.entriesHeight + 8);
            compare(content.inputRegion.height, content.footerCommand.y + content.footerCommand.height);
            tryCompare(card, "bodyAnimating", false);
            tryCompare(card, "height", collapsed);
            compare(content.slots[1].card.y, collapsed + 8);
            compare(content.footerCommand.y, content.entriesHeight + 8);
        }
        function test_history_disclosure_optout_snaps_without_stale_layout() {
            content.height = 700;
            const entry = value(2);
            entry.body = "Long notification body ".repeat(8);
            controller.entries = [entry, value(1)];
            content.open(true);
            content.frameSubmitted(true);
            const card = content.slots[0].card;
            verify(waitForPolish(card));
            const collapsed = card.height;
            const caret = card.expandControl;
            content.animationsEnabled = true;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.bodyRevealAmount > 0.1 && card.bodyRevealAmount < 0.9);
            content.animationsEnabled = false;
            tryCompare(card, "bodyRevealAmount", 1);
            verify(!card.bodyAnimating);
            tryVerify(() => card.height === card.naturalHeight);
            compare(content.slots[1].card.y, card.height + 8);
            compare(content.footerCommand.y, content.entriesHeight + 8);
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryCompare(card, "height", collapsed);
            compare(card.bodyRevealAmount, 0);
            wait(220);
            compare(card.height, collapsed);
            compare(content.slots[1].card.y, collapsed + 8);
            compare(content.footerCommand.y, content.entriesHeight + 8);
            compare(content.inputRegion.height, content.footerCommand.y + content.footerCommand.height);
        }
        function test_scrolled_caret_expansion_preserves_anchor_focus_and_inactive_expanded_state() {
            populate(12);
            const entry = controller.entries[2];
            entry.body = "Long notification body ".repeat(8);
            controller.entries = controller.entries.slice();
            const card = content.slots[2].card;
            verify(waitForPolish(card));
            tryVerify(() => card.canExpandBody && card.height > 44);
            // Body text and host layout polish separately. Do not click a caret
            // whose centre is still outside the card's current input clip.
            tryVerify(() => card.paintedItem.contains(card.expandControl.mapToItem(card.paintedItem, card.expandControl.width / 2, card.expandControl.height / 2)));
            content.refresh();
            content.listView.contentY = card.y - 12;
            const before = content.listView.contentY;
            const key = content.focusedKey;
            const height = card.height;
            verify(waitForPolish(card));
            const caret = card.expandControl;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.height > height);
            compare(content.listView.contentY, before);
            compare(content.focusedKey, key);
            content.surfaceActive = false;
            verify(card.height > height);
            verify(card.bodyExpanded);
            compare(content.listView.contentY, before);
            compare(content.focusedKey, key);
            mouseMove(fixture, 10, 10);
            verify(card.bodyExpanded);
            content.surfaceActive = true;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryCompare(card, "height", height);
            compare(content.listView.contentY, before);
            compare(content.focusedKey, key);
        }
        function test_caret_keyboard_and_pointer_targets_do_not_invoke_notification() {
            const entry = value(2, true);
            entry.body = "Long notification body ".repeat(8);
            entry.actions = [
                {
                    identifier: "default",
                    text: "Open"
                }
            ];
            controller.entries = [entry, value(1)];
            content.open(true);
            content.frameSubmitted(true);
            const card = content.focusedCard;
            const caret = card.expandControl;
            verify(waitForPolish(card));
            tryVerify(() => caret.visible);
            keyClick(Qt.Key_Tab);
            verify(caret.activeFocus);
            verify(card.focusWithin);
            const height = card.height;
            keyClick(Qt.Key_Space);
            tryCompare(card, "bodyExpanded", true);
            tryVerify(() => card.height > height);
            verify(caret.activeFocus);
            keyClick(Qt.Key_Return);
            tryCompare(card, "bodyExpanded", false);
            tryCompare(card, "height", height);
            verify(caret.activeFocus);
            compare(controller.dismissed, []);
            compare(controller.invocations, []);
            content.focusFollowsPointer = true;
            const position = caret.mapToItem(content, caret.width / 2, caret.height / 2);
            compare(content.pointerTarget(position), caret);
            verify(content.followPointer(position));
            verify(caret.activeFocus);
            keyClick(Qt.Key_Down);
            compare(content.focusedKey, 1);
        }
        function test_caret_keeps_other_frozen_content_resize_queued() {
            const entry = value(2);
            entry.body = "Long notification body ".repeat(8);
            controller.entries = [entry, value(1)];
            content.open(true);
            content.frameSubmitted(true);
            const card = content.slots[0].card;
            const other = content.slots[1].card;
            const height = card.height;
            const otherHeight = other.height;
            mouseMove(card, 80, 20);
            controller.entries[1].body = "Queued body ".repeat(30);
            controller.entries = controller.entries.slice();
            tryVerify(() => other.naturalHeight > otherHeight);
            compare(other.height, otherHeight);
            const caret = card.expandControl;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.height > height);
            compare(other.height, otherHeight);
            compare(other.y, card.height + 8);
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryCompare(card, "height", height);
            compare(other.height, otherHeight);
            mouseMove(fixture, 10, 10);
            tryVerify(() => other.height > otherHeight);
        }
        function test_pointer_target_transfer_preserves_scroll_and_confirmation_safety() {
            content.focusFollowsPointer = true;
            populate(6);
            content.listView.contentY = 13;
            const card = content.slots[2].card;
            const point = card.paintedItem.mapToItem(content, 70, 20);
            const scrollY = content.listView.contentY;
            verify(content.followPointer(point));
            compare(content.focusedKey, card.entry.key);
            verify(card.activeFocus);
            verify(!content.keyboardInput);
            compare(content.listView.contentY, scrollY);
            content.surfaceActive = false;
            verify(!content.followPointer(point));
            content.surfaceActive = true;
            content.beginClear();
            verify(content.cancelCommand.activeFocus);
            const confirm = content.confirmCommand;
            const confirmPoint = confirm.mapToItem(content, confirm.width / 2, confirm.height / 2);
            verify(content.followPointer(confirmPoint));
            verify(confirm.activeFocus);
            compare(controller.entries.length, 6);
            content.close();
            verify(!content.followPointer(confirmPoint));
        }
        function test_mouse_background_click_clears_native_confirmation_focus_feedback() {
            populateSources();
            content.beginClear();
            const cancel = content.cancelCommand;
            const confirm = content.confirmCommand;
            verify(cancel.activeFocus && cancel.visualFocus);
            const confirmation = findChild(content, "notificationListConfirmation");
            mouseMove(confirmation, 80, 20);
            mouseClick(confirmation, 80, 20);
            verify(!content.keyboardInput);
            verify(!content.keyboardNavigated);
            verify(cancel.activeFocus);
            verify(!cancel.visualFocus);
            compare(controller.entries.length, 5);
            keyClick(Qt.Key_Tab);
            verify(content.keyboardInput);
            verify(confirm.activeFocus && confirm.visualFocus);
            mouseMove(confirmation, 80, 20);
            mouseClick(confirmation, 80, 20);
            verify(!confirm.visualFocus);
            compare(controller.entries.length, 5);
        }
        function test_mouse_group_footer_click_and_gap_click_end_keyboard_focus_feedback() {
            populateSources();
            const group = content.groups[0];
            content.focusEntry(7);
            keyClick(Qt.Key_Right);
            keyClick(Qt.Key_Tab);
            verify(group.toggleControl.activeFocus && group.toggleControl.visualFocus);
            mouseMove(group, 4, group.contentBottom + 4);
            mouseClick(group, 4, group.contentBottom + 4);
            verify(!content.keyboardInput);
            verify(!group.toggleControl.visualFocus);
            keyClick(Qt.Key_Tab);
            verify(group.clearControl.activeFocus && group.clearControl.visualFocus);
            mouseMove(group.toggleControl, group.toggleControl.width / 2, group.toggleControl.height / 2);
            mouseClick(group.toggleControl, group.toggleControl.width / 2, group.toggleControl.height / 2);
            verify(!content.keyboardInput);
            verify(!group.toggleControl.visualFocus);
            verify(!group.expanded);
            compare(controller.dismissed, []);
        }
        function test_mouse_opened_confirmation_does_not_inherit_keyboard_focus_feedback() {
            populateSources();
            const clear = content.groups[0].clearControl;
            mouseMove(clear, clear.width / 2, clear.height / 2);
            mouseClick(clear, clear.width / 2, clear.height / 2);
            verify(content.confirming);
            verify(!content.keyboardInput);
            verify(content.cancelCommand.activeFocus);
            verify(!content.cancelCommand.visualFocus);
            compare(controller.entries.length, 5);
        }
        function test_mouse_takeover_keeps_keyboard_dismiss_target_until_release_and_queues_arrival() {
            populate(3);
            keyClick(Qt.Key_Down);
            const card = content.slots[1].card;
            const dismiss = card.dismissControl;
            verify(dismiss.visible);
            mousePress(dismiss, dismiss.width / 2, dismiss.height / 2);
            verify(!content.keyboardInput);
            compare(content.pointerPressTarget, dismiss);
            verify(dismiss.visible);
            verify(content.frozen);
            controller.entries = [value(4)].concat(controller.entries);
            compare(content.slots.length, 3);
            mouseRelease(dismiss, dismiss.width / 2, dismiss.height / 2);
            compare(controller.dismissed, [2]);
            tryVerify(() => content.slots.some(slot => slot.key === 4));
            tryCompare(content, "pointerPressTarget", null);
        }
        function test_real_pointer_movement_retargets_entry_without_stationary_takeover() {
            content.focusFollowsPointer = true;
            populate(3);
            mouseMove(content, 5, 5);
            const second = content.slots[1].card;
            mouseMove(second, 80, 20);
            tryCompare(content, "focusedKey", second.entry.key);
            verify(second.activeFocus);
            press(Qt.Key_Down);
            const selected = content.focusedKey;
            controller.entries = [value(4)].concat(controller.entries);
            wait(0);
            compare(content.focusedKey, selected);
            const first = content.slots[0].card;
            mouseMove(first, 80, 20);
            tryCompare(content, "focusedKey", first.entry.key);
            verify(!content.keyboardInput);
        }
        function test_pointer_action_focus_preserves_activation_and_arrow_navigation() {
            content.focusFollowsPointer = true;
            const live = value(2, true);
            live.actions = [
                {
                    identifier: "one",
                    text: "One"
                }
            ];
            controller.entries = [live, value(1)];
            content.open(false);
            content.frameSubmitted(true);
            const card = content.slots[0].card;
            const action = card.actionRow.children.find(item => item.objectName === "notificationAction");
            verify(action);
            verify(content.followPointer(action.mapToItem(content, action.width / 2, action.height / 2)));
            verify(action.activeFocus);
            compare(content.focusedKey, 2);
            keyClick(Qt.Key_Return);
            compare(controller.invocations, [
                {
                    key: 2,
                    identifier: "one"
                }
            ]);
            press(Qt.Key_Down);
            compare(content.focusedKey, 1);
            verify(content.focusedCard.activeFocus);
        }
        function test_cards_only_pointer_freeze_gaps_margins_and_arrivals() {
            populate(3);
            verify(waitForRendering(content));
            const first = content.slots[0].card;
            mouseMove(first, 80, 20);
            tryCompare(content, "frozen", true);
            controller.entries = [value(4)].concat(controller.entries);
            compare(content.slots.map(slot => slot.key), [3, 2, 1]);
            // The gap is input region, but is not a freeze zone.
            mouseMove(content, 80, 48);
            tryCompare(content, "frozen", false);
            tryCompare(content, "entriesHeight", 200);
            compare(content.slots.map(slot => slot.key), [4, 3, 2, 1]);
            mouseMove(content, -8, 20);
            controller.entries = [value(5)].concat(controller.entries);
            compare(content.slots[0].key, 5);
            verify(!content.frozen);
        }
        function test_live_default_handoff_other_actions_menu_and_tab_cycle() {
            const entry = value(1, true);
            entry.actions = ["default", "one", "two", "three"].map(identifier => ({
                        identifier: identifier,
                        text: identifier
                    }));
            entry.resident = true;
            controller.entries = [entry];
            content.open(true);
            content.frameSubmitted(true);
            const card = content.focusedCard;
            compare(content.commands().length, 2);
            keyClick(Qt.Key_Tab);
            verify(content.commands()[0].activeFocus);
            keyClick(Qt.Key_Tab);
            verify(card.overflowControl.activeFocus);
            keyClick(Qt.Key_Tab);
            verify(content.footerCommand.activeFocus);
            keyClick(Qt.Key_Tab);
            verify(card.activeFocus);
            keyClick(Qt.Key_Menu);
            verify(card.menuOpen);
            verify(content.frozen);
            controller.entries = [value(2)].concat(controller.entries);
            compare(content.slots.map(slot => slot.key), [1]);
            keyClick(Qt.Key_Escape);
            verify(!card.menuOpen);
            tryCompare(card, "activeFocus", true);
            tryCompare(content, "entriesHeight", card.height + 44 + 8);
            compare(content.focusedKey, 1);
            content.invoke(1, "one");
            compare(controller.invocations, [
                {
                    key: 1,
                    identifier: "one"
                }
            ]);
            compare(controller.entries.length, 2);
            compare(closes.count, 0);
            content.invoke(1);
            compare(controller.invocations[1], {
                key: 1,
                identifier: "default"
            });
            compare(closes.count, 1);
        }
        function test_real_key_delete_once_and_empty_focus() {
            populate(1);
            keyClick(Qt.Key_Delete);
            compare(controller.entries.length, 0);
            verify(findChild(content, "notificationListEmpty").activeFocus);
        }
        function test_menu_escape_without_arrival_returns_to_originating_entry_data() {
            return [
                {
                    tag: "Menu",
                    key: Qt.Key_Menu,
                    modifiers: Qt.NoModifier
                },
                {
                    tag: "ShiftF10",
                    key: Qt.Key_F10,
                    modifiers: Qt.ShiftModifier
                }
            ];
        }
        function test_menu_escape_without_arrival_returns_to_originating_entry(row) {
            const card = openGestureMenu(false, row.key, row.modifiers);
            keyClick(Qt.Key_Escape);
            verify(!card.menuOpen);
            tryCompare(card, "activeFocus", true);
            compare(content.Window.window.activeFocusItem, card);
        }
        function test_menu_return_cannot_steal_later_keyboard_navigation() {
            closeGestureMenuSynchronously(true);
            keyClick(Qt.Key_Tab);
            verify(content.footerCommand.activeFocus);
            compare(content.pendingFocusReturn, null);
            wait(0);
            verify(content.footerCommand.activeFocus);
        }
        function test_menu_return_cannot_steal_unrelated_focus() {
            closeGestureMenuSynchronously(true);
            fixture.forceActiveFocus();
            verify(fixture.activeFocus);
            wait(0);
            verify(fixture.activeFocus);
            compare(content.pendingFocusReturn, null);
        }
        function test_menu_return_cancels_when_entry_removed_before_callback() {
            closeGestureMenuSynchronously(true);
            controller.entries = controller.entries.filter(entry => entry.key !== 1);
            const survivor = content.slots.find(slot => slot.key === 2).card;
            verify(survivor.activeFocus);
            wait(0);
            verify(survivor.activeFocus);
            compare(content.pendingFocusReturn, null);
        }
        function test_menu_return_cannot_survive_close_and_reopen() {
            for (let opening = 0; opening < 3; opening++) {
                closeGestureMenuSynchronously(true);
                content.close();
                compare(content.pendingFocusReturn, null);
                compare(findChild(content, "notificationListFocusReturn").running, false);
                compare(findChild(content, "notificationListThaw").running, false);
                controller.entries = [value(10 + opening)];
                content.open(true);
                content.frameSubmitted(true);
                content.footerCommand.forceActiveFocus(Qt.TabFocusReason);
                wait(0);
                verify(content.footerCommand.activeFocus);
                compare(content.focusedKey, 10 + opening);
                compare(content.pendingFocusReturn, null);
            }
        }
        function test_arrivals_preserve_card_and_action_focus_not_sizing_delegates() {
            const entry = value(1, true);
            entry.actions = [
                {
                    identifier: "one",
                    text: "One"
                }
            ];
            controller.entries = [entry];
            content.open(true);
            content.frameSubmitted(true);
            const card = content.focusedCard;
            controller.entries = [value(2)].concat(controller.entries);
            compare(content.Window.window.activeFocusItem, card);
            keyClick(Qt.Key_Tab);
            const action = content.commands()[0];
            verify(action.activeFocus);
            controller.entries = [value(3)].concat(controller.entries);
            compare(content.Window.window.activeFocusItem, action);
            compare(content.focusedKey, 1);
        }
        function test_first_arrival_slots_survive_coalescing_and_replacement() {
            const first = value(1, true);
            const second = value(2, true);
            second.received = first.received;
            controller.entries = [first, second];
            content.open(true);
            content.frameSubmitted(true);
            compare(content.slots.map(slot => slot.key), [2, 1]);
            const card = content.slots[1].card;
            first.summary = "Replacement";
            first.count = 3;
            controller.entries = controller.entries.slice();
            compare(content.slots[1].card, card);
            compare(card.summary, "Replacement");
            compare(card.entry.count, 3);
        }
        function test_snapshot_sanitization_cannot_retain_action_or_progress_authority() {
            const stale = value(1);
            stale.actions = [
                {
                    identifier: "default",
                    text: "Open"
                }
            ];
            stale.hints = {
                value: 80
            };
            stale.image = "image://native-notification/stale";
            controller.entries = [stale];
            content.open(true);
            content.frameSubmitted(true);
            const card = content.slots[0].card;
            compare(card.actions, []);
            compare(card.entry.hints, {});
            compare(card.entry.image, "");
            verify(!card.hasDefault);
            card.invoked("default");
            compare(controller.invocations, []);
            compare(controller.entries.length, 0);
            compare(closes.count, 0);
        }
        function test_popup_open_and_toggle_leave_history_open() {
            const coordinator = createTemporaryObject(coordinatorFactory, fixture);
            const calls = [];
            const popup = {
                opened: false
            };
            popup.open = () => {
                popup.opened = true;
                calls.push("popup");
            };
            popup.close = () => {
                popup.opened = false;
            };
            const host = {
                popup: popup,
                selectedControl: null
            };
            coordinator.notificationList = {
                close: () => calls.push("list")
            };
            coordinator.toggle(host, fixture, "audio");
            compare(calls, ["popup"]);
            coordinator.toggle(host, fixture, "audio", true);
            compare(calls, ["popup"]);
            coordinator.notificationList = null;
            coordinator.toggle(host, fixture, "audio");
            compare(calls, ["popup", "popup"]);
        }
    }
}
