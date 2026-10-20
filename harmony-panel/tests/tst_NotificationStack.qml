pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Panel
import "../Notifications.js" as Rules
import "../components/PanelStyle.js" as Style

Item {
    id: scene
    width: 1000
    height: 900
    property alias backend: controller
    property alias routeState: route
    property bool captureGate: false
    QtObject {
        id: first
        property string name: "first"
    }
    QtObject {
        id: second
        property string name: "second"
    }
    QtObject {
        id: route
        property var notificationScreen: null
    }
    QtObject {
        id: controller
        property var entries: []
        property var restored: null
        property var drawnIds: []
        property bool frozen: false
        property bool yielded: false
        property var fullscreen: null
        property bool listOpen: false
        property var dndState: QtObject {
            property bool enabled: false
        }
        signal entryEnded(var key, bool expired)
        function dismissEntry(entry) {
            entryEnded(entry.key, false);
            entries = entries.filter(value => value !== entry);
        }
        function invokeEntry(entry, identifier) {
            dismissEntry(entry);
        }
    }
    Component {
        id: factory
        Panel.BandRegistry {
            x: 500
            y: 60
            screen: first
            screens: [first, second]
            focusedScreen: "first"
            route: scene.routeState
            controller: scene.backend
            animationsEnabled: false
            popupHost: scene
            captureActive: scene.captureGate
        }
    }
    TestCase {
        id: tests
        name: "NotificationStack"
        when: windowShown
        property var stack
        function entry(key, extra) {
            return Object.assign({
                key: key,
                received: key,
                appName: "Test",
                summary: "Card " + key,
                body: "",
                plainBody: "",
                urgency: 1,
                expireTimeout: 5000,
                remaining: 5000,
                count: 1,
                members: [
                    {}
                ],
                actions: [],
                hints: {},
                wasDrawn: false
            }, extra || {});
        }
        function init() {
            failOnWarning(/.*/);
            scene.captureGate = false;
            controller.entries = [];
            controller.drawnIds = [];
            controller.restored = null;
            controller.listOpen = false;
            controller.dndState.enabled = false;
            route.notificationScreen = null;
            stack = createTemporaryObject(factory, scene);
            verify(stack);
            mouseMove(scene, 10, 10);
        }
        function cleanup() {
            mouseMove(scene, 10, 10);
        }
        function add(key, extra) {
            controller.entries = [entry(key, extra)].concat(controller.entries);
        }
        function test_recovered_readonly_pending_cards_remain_visible_until_ended() {
            controller.entries = [entry(-1, {
                    received: 1,
                    members: [],
                    recoveryPending: true,
                    expireTimeout: 0,
                    wasDrawn: true
                }), entry(-2, {
                    received: 0,
                    members: [],
                    recoveryPending: false
                })];
            compare(stack.slots.length, 1);
            compare(stack.slots[0].key, -1);
            verify(stack.slots[0].card.readOnly);
            verify(!stack.slots[0].card.hasDefault);
            compare(stack.slots[0].card.actions.length, 0);
            compare(controller.drawnIds, [-1]);
            controller.entryEnded(-1, false);
            controller.entries[0].recoveryPending = false;
            controller.entries = controller.entries.slice();
            compare(stack.slots.length, 0);
            compare(controller.entries.length, 2);
        }
        function test_native_phase_offset_moves_paint_and_input_together() {
            stack.frameDevicePixelRatio = 4 / 3;
            stack.sizeBoost = Math.sqrt(1.5);
            controller.entries = [entry(3), entry(2), entry(1)];
            for (const candidate of stack.slots) {
                compare(candidate.input.x, candidate.card.x + candidate.card.paintedItem.x);
                compare(candidate.input.y, candidate.card.y + candidate.card.paintedItem.y);
            }
            const slot = stack.slots[1];
            const card = slot.card;
            compare(slot.input.x, card.x + card.paintedItem.x);
            compare(slot.input.y, card.y + card.paintedItem.y);
            const offset = Qt.point(card.frameOffset.x, card.frameOffset.y);
            card.swipeOffset = 31.37;
            compare(card.frameOffset, offset);
            compare(slot.input.x, card.x + card.paintedItem.x);
            stack.y += 0.29;
            compare(slot.input.y, card.y + card.paintedItem.y);
            compare(slot.input.width, card.width);
        }
        function test_refresh_exception_releases_guard_and_later_arrival_recovers() {
            add(1);
            const incumbent = stack.slots[0].card;
            const screens = stack.screens;
            // Install the failing collaborator without invoking its change handler.
            stack.updating = true;
            stack.screens = {
                length: 1,
                includes: function () {
                    throw new Error("screen lookup failed");
                }
            };
            stack.updating = false;
            let failure = "";
            try {
                stack.refresh();
            } catch (error) {
                failure = String(error);
            }
            const guardedAfterFailure = stack.updating;
            // Restore the collaborator, preserving the guard state under test.
            stack.updating = true;
            stack.screens = screens;
            stack.updating = guardedAfterFailure;
            compare(failure, "Error: screen lookup failed");
            verify(!stack.updating);
            add(2);
            compare(stack.slots.map(slot => slot.key).join(","), "2,1");
            compare(controller.drawnIds.join(","), "2,1");
            compare(stack.slots[1].card, incumbent);
            verify(!stack.updating);
        }
        function test_oversized_newcomer_preserves_fitting_timed_incumbents_data() {
            return [
                {
                    tag: "normal",
                    urgency: 1
                },
                {
                    tag: "critical",
                    urgency: 2
                }
            ];
        }
        function test_oversized_newcomer_preserves_fitting_timed_incumbents(data) {
            stack.availableHeight = 96;
            add(1);
            add(2);
            const cards = stack.slots.map(slot => slot.card);
            compare(stack.height, 96);
            const oversized = entry(3, {
                urgency: data.urgency,
                body: "Oversized body ".repeat(50),
                plainBody: "Oversized body ".repeat(50),
                image: "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='20' height='400'><rect width='20' height='400' fill='white'/></svg>"
            });
            controller.entries = [oversized].concat(controller.entries);
            for (let tick = 0; tick < 3; tick++) {
                stack.refresh();
                compare(stack.slots.map(slot => slot.key).join(","), "2,1");
                compare(controller.drawnIds.join(","), "2,1");
                compare(stack.slots[0].card, cards[0]);
                compare(stack.slots[1].card, cards[1]);
                for (const value of controller.entries) {
                    const advances = Rules.countsHold(value, controller.listOpen, controller.drawnIds.includes(value.key), controller.frozen, controller.yielded, false);
                    compare(advances, value.key !== 3);
                    if (advances)
                        value.remaining -= 100;
                }
                controller.entries = controller.entries.slice();
            }
            compare(controller.entries.find(value => value.key === 1).remaining, 4700);
            compare(controller.entries.find(value => value.key === 2).remaining, 4700);
            compare(oversized.remaining, 5000);
            compare(controller.entries.length, 3);
            verify(controller.entries.includes(oversized));
        }
        function test_card_hover_freezes_arrivals_gaps_and_clock_admission() {
            add(1);
            add(2);
            add(3);
            compare(stack.slots.length, 3);
            const card = stack.slots[1].card;
            const y = card.y;
            mouseMove(card, 80, 20);
            tryCompare(stack, "frozen", true);
            compare(controller.frozen, true);
            verify(!Rules.countsHold(card.entry, false, true, controller.frozen, false, false));
            add(4);
            compare(stack.slots.length, 3);
            compare(card.y, y);
            compare(controller.drawnIds.includes(4), false);
            controller.dismissEntry(controller.entries.find(entry => entry.key === stack.slots[2].key));
            compare(stack.slots.length, 3);
            compare(stack.slots[2].card, null);
            compare(card.y, y);
            mouseMove(scene, 10, 10);
            tryCompare(stack, "frozen", false);
            compare(stack.slots.length, 3);
            compare(stack.slots[0].key, 4);
            compare(controller.frozen, false);
            verify(Rules.countsHold(card.entry, false, true, controller.frozen, false, false));
        }
        function test_gaps_and_outer_margin_do_not_freeze() {
            add(1);
            add(2);
            mouseMove(stack, 100, stack.slots[0].height + 4);
            compare(stack.frozen, false);
            add(3);
            compare(stack.slots[0].key, 3);
            mouseMove(stack, -8, 20);
            compare(stack.frozen, false);
            add(4);
            compare(stack.slots[0].key, 4);
            compare(controller.frozen, false);
            compare(stack.inputItems.length, 4);
            compare(stack.inputItems[0].height, stack.slots[0].height + 8);
        }
        function test_caret_expands_and_collapses_frozen_incumbent_without_admitting_arrivals() {
            add(1);
            add(2, {
                body: "Long notification body ".repeat(12),
                plainBody: "Long notification body ".repeat(12)
            });
            const card = stack.slots[0].card;
            const following = stack.slots[1].card;
            const height = card.height;
            mouseMove(card, 80, 20);
            verify(waitForPolish(card));
            verify(card.hovered);
            verify(!card.bodyExpanded);
            compare(card.height, height);
            const caret = card.expandControl;
            verify(caret.visible);
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.height > height);
            tryCompare(card, "height", card.naturalHeight);
            verify(findChild(card, "notificationBody").lineCount > 2);
            compare(stack.slots[0].card, card);
            compare(stack.slots[0].input.height, card.height + 8);
            compare(following.y, card.height + 8);
            add(3);
            compare(stack.slots.map(slot => slot.key), [2, 1]);
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryCompare(card, "height", height);
            verify(card.hovered);
            verify(stack.frozen);
            compare(stack.slots.map(slot => slot.key), [2, 1]);
            compare(following.y, height + 8);
            compare(stack.slots[0].input.height, height + 8);
            compare(controller.entries.length, 3);
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.height > height);
            const expanded = card.height;
            mouseMove(scene, 10, 10);
            tryCompare(stack, "frozen", false);
            compare(card.height, expanded);
            verify(card.bodyExpanded);
            compare(stack.slots.map(slot => slot.key), [3, 2, 1]);
        }
        function test_body_removed_during_disclosure_releases_the_layout_hold() {
            add(1, {
                body: "Message details ".repeat(20),
                plainBody: "Message details ".repeat(20)
            });
            const card = stack.slots[0].card;
            tryVerify(() => card.height >= card.expandControl.y + 24);
            stack.animationsEnabled = true;
            mouseClick(card.expandControl, 12, 12);
            tryVerify(() => card.bodyAnimating && card.bodyRevealAmount > 0);
            Object.assign(controller.entries[0], {
                body: "",
                plainBody: ""
            });
            controller.entries = controller.entries.slice();
            mouseMove(scene, 10, 10);
            tryCompare(card, "bodyAnimating", false);
            tryCompare(stack, "frozen", false);
            tryCompare(card, "height", 44);
            add(2);
            compare(stack.slots.map(slot => slot.key), [2, 1]);
        }
        function test_animated_caret_tracks_input_following_cards_and_holds_arrivals_after_pointer_leave() {
            add(1);
            add(2, {
                body: "Long notification body ".repeat(12),
                plainBody: "Long notification body ".repeat(12)
            });
            const card = stack.slots[0].card;
            const following = stack.slots[1].card;
            verify(waitForPolish(card));
            const collapsed = card.height;
            const caret = card.expandControl;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.height > collapsed);
            const expanded = card.height;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryCompare(card, "height", collapsed);
            stack.animationsEnabled = true;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.bodyRevealAmount > 0.1 && card.bodyRevealAmount < 0.9);
            verify(card.bodyAnimating);
            verify(card.frameAlignmentMoving);
            verify(following.frameAlignmentMoving);
            wait(0);
            verify(card.height > collapsed && card.height < expanded);
            compare(stack.slots[0].height, card.height);
            compare(stack.slots[0].input.height, card.height + 8);
            compare(following.y, card.height + 8);
            compare(stack.height, card.height + following.height + 8);
            const followingHeight = following.height;
            Object.assign(controller.entries.find(value => value.key === 1), {
                body: "Queued body ".repeat(30),
                plainBody: "Queued body ".repeat(30)
            });
            controller.entries = controller.entries.slice();
            compare(following.height, followingHeight);
            mouseMove(scene, 10, 10);
            verify(stack.frozen);
            compare(following.height, followingHeight);
            add(3);
            compare(stack.slots.map(slot => slot.key), [2, 1]);
            tryCompare(card, "bodyAnimating", false);
            tryCompare(card, "height", expanded);
            tryCompare(stack, "frozen", false);
            tryVerify(() => following.height > followingHeight);
            verify(!card.frameAlignmentMoving);
            verify(!following.frameAlignmentMoving);
            compare(stack.slots.map(slot => slot.key), [3, 2, 1]);
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.bodyRevealAmount > 0.1 && card.bodyRevealAmount < 0.9);
            wait(0);
            verify(card.height > collapsed && card.height < expanded);
            const slot = stack.slots.find(value => value.card === card);
            compare(slot.input.height, card.height + 8);
            compare(following.y, card.y + card.height + 8);
            tryCompare(card, "bodyAnimating", false);
            tryCompare(card, "height", collapsed);
            compare(following.y, card.y + collapsed + 8);
            compare(slot.input.height, collapsed + 8);
        }
        function test_animated_exit_snapshot_pins_intermediate_disclosure_paint_data() {
            return [
                {
                    tag: "expanding",
                    collapse: false
                },
                {
                    tag: "collapsing",
                    collapse: true
                }
            ];
        }
        function test_animated_exit_snapshot_pins_intermediate_disclosure_paint(data) {
            stack.frameDevicePixelRatio = 4 / 3;
            stack.sizeBoost = Math.sqrt(1.5);
            add(1, {
                body: "Long notification body ".repeat(12),
                plainBody: "Long notification body ".repeat(12)
            });
            const card = stack.slots[0].card;
            verify(waitForPolish(card));
            const caret = card.expandControl;
            if (data.collapse) {
                mouseClick(caret, caret.width / 2, caret.height / 2);
                tryCompare(card, "bodyRevealAmount", 1);
                tryCompare(card, "height", card.naturalHeight);
            }
            stack.animationsEnabled = true;
            stack.dismissAnimation = "fade";
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.bodyRevealAmount > 0.1 && card.bodyRevealAmount < 0.9);
            wait(0);
            const amount = card.bodyRevealAmount;
            const height = card.height;
            const limit = card.expandedHeightLimit;
            const frameOffset = card.frameOffset;
            card.dismissed();
            compare(stack.exits[0], card);
            findChild(card, "notificationExitFade").pause();
            verify(!card.bodyAnimating);
            compare(card.bodyRevealAmount, amount);
            compare(card.height, height);
            compare(card.frameOffset, frameOffset);
            stack.availableHeight += 100;
            mouseMove(scene, 10, 10);
            wait(220);
            compare(card.bodyRevealAmount, amount);
            compare(card.height, height);
            compare(card.expandedHeightLimit, limit);
            compare(card.frameOffset, frameOffset);
            compare(findChild(card, "notificationBodyExtra").opacity, amount);
            stack.animationsEnabled = false;
        }
        function test_animated_caret_reversal_keeps_current_geometry_and_finishes_collapsed() {
            add(1);
            add(2, {
                body: "Long notification body ".repeat(12),
                plainBody: "Long notification body ".repeat(12)
            });
            const card = stack.slots[0].card;
            const following = stack.slots[1].card;
            verify(waitForPolish(card));
            const collapsed = card.height;
            stack.animationsEnabled = true;
            const caret = card.expandControl;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.bodyRevealAmount > 0.1 && card.bodyRevealAmount < 0.9);
            const amount = card.bodyRevealAmount;
            const height = card.height;
            // The clicked signal reverses at this exact rendered amount.
            caret.clicked();
            compare(card.bodyRevealAmount, amount);
            compare(card.height, height);
            verify(card.bodyAnimating);
            tryVerify(() => card.bodyRevealAmount < amount);
            wait(0);
            compare(following.y, card.height + 8);
            compare(stack.slots[0].input.height, card.height + 8);
            tryCompare(card, "bodyAnimating", false);
            tryCompare(card, "height", collapsed);
            compare(following.y, collapsed + 8);
            compare(stack.slots[0].input.height, collapsed + 8);
        }
        function test_disclosure_optout_snaps_layout_without_stale_final_tick() {
            add(1);
            add(2, {
                body: "Long notification body ".repeat(12),
                plainBody: "Long notification body ".repeat(12)
            });
            const card = stack.slots[0].card;
            const following = stack.slots[1].card;
            verify(waitForPolish(card));
            const collapsed = card.height;
            stack.animationsEnabled = true;
            const caret = card.expandControl;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.bodyRevealAmount > 0.1 && card.bodyRevealAmount < 0.9);
            stack.animationsEnabled = false;
            tryCompare(card, "bodyRevealAmount", 1);
            verify(!card.bodyAnimating);
            tryVerify(() => card.height === card.naturalHeight && following.y === card.height + 8);
            compare(stack.slots[0].input.height, card.height + 8);
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryCompare(card, "height", collapsed);
            compare(card.bodyRevealAmount, 0);
            wait(220);
            compare(card.height, collapsed);
            compare(following.y, collapsed + 8);
            compare(stack.slots[0].input.height, collapsed + 8);
        }
        function test_collapse_optout_admits_queued_arrival_using_final_height_without_eviction() {
            stack.availableHeight = 140;
            add(1, {
                body: "Very long notification body ".repeat(100),
                plainBody: "Very long notification body ".repeat(100)
            });
            const card = stack.slots[0].card;
            verify(waitForPolish(card));
            const collapsed = card.height;
            const caret = card.expandControl;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryCompare(card, "height", 140);
            stack.animationsEnabled = true;
            mouseClick(caret, caret.width / 2, caret.height / 2);
            verify(card.bodyAnimating);
            add(2);
            compare(stack.slots.map(slot => slot.key), [1]);
            mouseMove(scene, 10, 10);
            verify(stack.frozen);
            stack.animationsEnabled = false;
            tryCompare(stack, "frozen", false);
            tryCompare(stack, "height", collapsed + 44 + 8);
            compare(stack.slots.map(slot => slot.key), [2, 1]);
            compare(stack.slots[1].card, card);
            compare(card.height, collapsed);
            compare(stack.slots[1].input.height, collapsed);
            wait(220);
            compare(stack.slots.map(slot => slot.key), [2, 1]);
            compare(stack.slots[1].card, card);
        }
        function test_manual_exit_retains_expanded_body_paint() {
            add(1, {
                body: "Long notification body ".repeat(12),
                plainBody: "Long notification body ".repeat(12)
            });
            const card = stack.slots[0].card;
            const collapsed = card.height;
            const caret = card.expandControl;
            verify(waitForPolish(card));
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.height > collapsed);
            const expanded = card.height;
            const limit = card.expandedHeightLimit;
            stack.animationsEnabled = true;
            stack.dismissAnimation = "fade";
            card.dismissed();
            compare(stack.exits[0], card);
            findChild(card, "notificationExitFade").pause();
            stack.availableHeight += 100;
            compare(card.expandedHeightLimit, limit);
            mouseMove(scene, 10, 10);
            verify(card.bodyExpanded);
            compare(card.height, expanded);
            verify(findChild(card, "notificationBody").lineCount > 2);
            stack.animationsEnabled = false;
        }
        function test_oversized_expanded_body_uses_remaining_height_and_survives_pointer_leave() {
            stack.availableHeight = 300;
            add(1, {
                body: "Very long notification body ".repeat(100),
                plainBody: "Very long notification body ".repeat(100)
            });
            add(2);
            const card = stack.slots.find(slot => slot.key === 1).card;
            const collapsed = card.height;
            const caret = card.expandControl;
            verify(waitForPolish(card));
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.bodyExpanded && card.height > collapsed);
            tryCompare(card, "height", stack.availableHeight - card.y);
            verify(card.height <= stack.availableHeight - card.y);
            verify(card.bodyViewport.contentHeight > card.bodyViewport.height);
            const expanded = card.height;
            mouseMove(scene, 10, 10);
            tryCompare(stack, "frozen", false);
            compare(stack.slots.find(slot => slot.key === 1)?.card, card);
            verify(card.bodyExpanded);
            compare(card.height, expanded);
            verify(card.height <= stack.availableHeight - card.y);
        }
        function test_caret_does_not_apply_other_incumbents_queued_resize() {
            add(1);
            add(2, {
                body: "Long notification body ".repeat(12),
                plainBody: "Long notification body ".repeat(12)
            });
            const card = stack.slots[0].card;
            const other = stack.slots[1].card;
            const height = card.height;
            const otherHeight = other.height;
            mouseMove(card, 80, 20);
            Object.assign(controller.entries.find(value => value.key === 1), {
                body: "Queued body ".repeat(30),
                plainBody: "Queued body ".repeat(30)
            });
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
            mouseMove(scene, 10, 10);
            tryVerify(() => other.height > otherHeight);
        }
        function test_thaw_measures_expanded_incumbent_at_prospective_position_before_eviction() {
            stack.availableHeight = 300;
            add(1, {
                body: "Very long notification body ".repeat(100),
                plainBody: "Very long notification body ".repeat(100)
            });
            const card = stack.slots[0].card;
            const caret = card.expandControl;
            verify(waitForPolish(card));
            mouseClick(caret, caret.width / 2, caret.height / 2);
            tryVerify(() => card.bodyExpanded && card.height === 300);
            mouseMove(card, 80, 20);
            tryCompare(stack, "frozen", true);
            add(2);
            compare(stack.slots.map(slot => slot.key), [1]);
            compare(stack.slots[0].card, card);
            mouseMove(scene, 10, 10);
            tryCompare(stack, "frozen", false);
            compare(stack.slots.map(slot => slot.key), [2, 1]);
            compare(stack.slots[1].card, card);
            verify(card.bodyExpanded);
            tryCompare(card, "height", 248);
            compare(card.y, 52);
            compare(stack.height, 300);
            compare(stack.slots[1].input.height, 248);
            compare(controller.drawnIds, [2, 1]);
            verify(card.bodyViewport.contentHeight > card.bodyViewport.height);
        }
        function test_press_and_open_menu_hold_after_pointer_leaves_card() {
            add(1, {
                actions: [
                    {
                        identifier: "a",
                        text: "A"
                    },
                    {
                        identifier: "b",
                        text: "B"
                    },
                    {
                        identifier: "c",
                        text: "C"
                    }
                ]
            });
            const card = stack.slots[0].card;
            mousePress(card, 80, 20);
            mouseMove(scene, 10, 10);
            verify(stack.frozen);
            add(2);
            compare(stack.slots.length, 1);
            mouseRelease(scene, 10, 10);
            tryCompare(stack, "frozen", false);
            compare(stack.slots.length, 2);
            const menu = findChild(card, "notificationOverflow");
            mouseClick(menu, menu.width / 2, menu.height / 2);
            tryCompare(card, "menuOpen", true);
            mouseMove(scene, 10, 10);
            verify(stack.frozen);
            add(3);
            compare(stack.slots.length, 2);
            menu.closeDropdown();
            tryCompare(stack, "frozen", false);
            compare(stack.slots.length, 3);
        }
        function test_overflow_pauses_oldest_without_expiring_and_returns_bottom() {
            for (let key = 1; key <= 6; key++)
                add(key);
            compare(stack.slots.map(slot => slot.key).join(","), "6,5,4,3,2");
            compare(controller.entries.length, 6);
            compare(controller.drawnIds.includes(1), false);
            verify(!Rules.countsHold(controller.entries[5], false, false, false, false, false));
            controller.dismissEntry(controller.entries[0]);
            compare(stack.slots.map(slot => slot.key).join(","), "5,4,3,2,1");
        }
        function test_critical_incumbents_never_evicted_and_newcomer_waits() {
            for (let key = 1; key <= 5; key++)
                add(key, {
                    urgency: 2
                });
            add(6, {
                urgency: 2
            });
            compare(stack.slots.map(slot => slot.key).join(","), "5,4,3,2,1");
            add(7);
            compare(stack.slots.map(slot => slot.key).join(","), "5,4,3,2,1");
            compare(controller.entries.length, 7);
            controller.dismissEntry(controller.entries.find(entry => entry.key === 3));
            compare(stack.slots[0].key, 6);
            verify(!controller.drawnIds.includes(7));
        }
        function test_replacement_and_coalescing_keep_delegate_without_entrance_or_growth_under_hover() {
            add(1);
            add(2);
            const card = stack.slots[0].card;
            const height = card.height;
            mouseMove(card, 80, 20);
            tryCompare(stack, "frozen", true);
            Object.assign(controller.entries[0], {
                summary: "Replacement",
                body: "Long body ".repeat(30),
                plainBody: "Long body ".repeat(30),
                count: 3
            });
            controller.entries = controller.entries.slice();
            compare(stack.slots[0].card, card);
            compare(card.entry.count, 3);
            compare(card.entering, false);
            compare(card.height, height);
            mouseMove(scene, 10, 10);
            tryVerify(() => card.height > height);
            compare(stack.slots[1].card.y, card.height + 8);
        }
        function test_newcomers_keep_incumbents_visible_without_replaying_entrance() {
            add(1);
            add(2);
            const firstCard = stack.slots[0].card;
            compare(controller.drawnIds.join(","), "2,1");
            compare(firstCard.visible, true);
            add(3);
            compare(stack.slots.length, 3);
            compare(stack.slots[0].key, 3);
            compare(stack.slots.find(slot => slot.key === 2).card, firstCard);
            compare(firstCard.entering, false);
            compare(controller.yielded, false);
        }
        function test_capture_and_list_hide_all_paint_and_input_immediately() {
            add(1);
            add(2);
            const card = stack.slots[0].card;
            stack.captureActive = true;
            compare(stack.visible, false);
            compare(card.visible, false);
            compare(controller.drawnIds.length, 0);
            compare(stack.inputItems.length, 0);
            compare(controller.yielded, true);
            add(3);
            compare(stack.slots.length, 2);
            stack.captureActive = false;
            compare(stack.visible, true);
            compare(stack.slots.length, 3);
            controller.listOpen = true;
            compare(stack.visible, false);
            compare(controller.drawnIds.length, 0);
            controller.listOpen = false;
            compare(stack.visible, true);
        }
        function test_open_list_owns_drawn_ids_and_clock_gates_until_it_closes() {
            add(1);
            controller.listOpen = true;
            compare(controller.drawnIds.length, 0);
            controller.drawnIds = [99];
            controller.frozen = true;
            controller.yielded = false;
            add(2);
            controller.entries = controller.entries.slice();
            compare(controller.drawnIds.join(","), "99");
            compare(controller.frozen, true);
            compare(controller.yielded, false);
            controller.listOpen = false;
            compare(controller.drawnIds.join(","), "2,1");
            compare(controller.frozen, false);
            compare(controller.yielded, false);
        }
        function test_fullscreen_allows_normal_cards_and_dnd_still_holds_them() {
            stack.fullscreen = true;
            add(1);
            add(2, {
                urgency: 2
            });
            compare(controller.drawnIds.join(","), "2,1");
            compare(controller.fullscreen, true);
            stack.fullscreen = null;
            compare(stack.slots.length, 2);
            controller.dndState.enabled = true;
            compare(controller.drawnIds.length, 0);
            add(3, {
                appName: "notify-send"
            });
            compare(controller.drawnIds.join(","), "3");
            controller.dndState.enabled = false;
            compare(stack.slots.length, 3);
            compare(controller.entries.length, 3);
        }
        function test_fullscreen_changes_preserve_existing_cards_at_every_urgency() {
            add(1, {
                urgency: 0
            });
            add(2, {
                urgency: 1
            });
            add(3, {
                urgency: 2
            });
            const cards = stack.slots.map(slot => slot.card);
            for (const fullscreen of [true, false, null, true]) {
                stack.fullscreen = fullscreen;
                compare(controller.drawnIds.join(","), "3,2,1");
                compare(stack.exits.length, 0);
                for (let i = 0; i < cards.length; i++)
                    compare(stack.slots[i].card, cards[i]);
            }
        }
        function test_fullscreen_is_explicit_three_way() {
            compare(stack.workspaceFullscreen("first", [], null, []), null);
            const workspace = {
                id: 1,
                lastIpcObject: {
                    id: 1
                },
                hasFullscreen: false
            };
            const monitor = {
                name: "first",
                activeWorkspace: workspace
            };
            compare(stack.workspaceFullscreen("first", [monitor], null, []), false);
            workspace.hasFullscreen = true;
            compare(stack.workspaceFullscreen("first", [monitor], null, []), true);
            workspace.hasFullscreen = false;
            workspace.lastIpcObject = {
                id: 2
            };
            compare(stack.workspaceFullscreen("first", [monitor], null, []), null);
            workspace.lastIpcObject = {
                id: 1
            };
            compare(stack.workspaceFullscreen("first", [monitor], {
                monitor: monitor,
                wayland: {
                    fullscreen: true
                }
            }, []), true);
        }
        function test_first_arrival_uses_focused_second_screen() {
            stack.focusedScreen = "second";
            stack.animationsEnabled = true;
            const other = createTemporaryObject(factory, scene, {
                screen: second,
                x: 100,
                focusedScreen: "second",
                animationsEnabled: true
            });
            verify(other);
            add(1);
            compare(route.notificationScreen, second);
            compare(stack.slots.length, 0);
            compare(other.slots.length, 1);
            verify(other.slots[0].card.entering);
            compare(controller.drawnIds.join(","), "1");
        }
        function test_coalesced_arrival_moves_existing_stack_without_a_new_key() {
            const other = createTemporaryObject(factory, scene, {
                screen: second,
                x: 100,
                focusedScreen: "first"
            });
            verify(other);
            add(1);
            stack.focusedScreen = "second";
            other.focusedScreen = "second";
            controller.entries[0].members.push({});
            controller.entries[0].count++;
            controller.entries = controller.entries.slice();
            compare(route.notificationScreen, second);
            compare(stack.slots.length, 0);
            compare(other.slots.map(slot => slot.key).join(","), "1");
            stack.focusedScreen = "first";
            other.focusedScreen = "first";
            controller.entries[0].members.shift();
            controller.entries = controller.entries.slice();
            compare(route.notificationScreen, second);
        }
        function test_cross_screen_arrival_clears_old_pointer_and_menu_holds() {
            const other = createTemporaryObject(factory, scene, {
                screen: second,
                x: 100,
                focusedScreen: "first"
            });
            verify(other);
            add(1);
            const card = stack.slots[0].card;
            mouseMove(card, 80, 20);
            tryCompare(stack, "frozen", true);
            stack.focusedScreen = "second";
            other.focusedScreen = "second";
            add(2, {
                actions: [
                    {
                        identifier: "a",
                        text: "First"
                    },
                    {
                        identifier: "b",
                        text: "Second"
                    },
                    {
                        identifier: "c",
                        text: "Third"
                    }
                ]
            });
            compare(stack.slots.length, 0);
            compare(stack.frozen, false);
            mouseMove(scene, 10, 10);
            tryCompare(other, "frozen", false);
            compare(controller.frozen, false);
            compare(controller.drawnIds.join(","), "2,1");
            const moved = other.slots[0].card;
            verify(waitForPolish(moved));
            const menu = findChild(moved, "notificationOverflow");
            mouseClick(menu, menu.width / 2, menu.height / 2);
            tryCompare(moved, "menuOpen", true);
            mouseMove(scene, 10, 10);
            stack.focusedScreen = "first";
            other.focusedScreen = "first";
            add(3);
            compare(other.slots.length, 0);
            compare(other.frozen, false);
            compare(controller.frozen, false);
            compare(controller.drawnIds.join(","), "3,2,1");
            verify(stack.slots.every(slot => !slot.card.menuOpen));
        }
        function test_arrival_moves_whole_stack_but_focus_or_clock_publication_does_not() {
            const other = createTemporaryObject(factory, scene, {
                screen: second,
                x: 100,
                focusedScreen: "first"
            });
            verify(other);
            stack.animationsEnabled = true;
            other.animationsEnabled = true;
            add(1);
            compare(route.notificationScreen, first);
            compare(stack.slots.length, 1);
            compare(other.slots.length, 0);
            stack.focusedScreen = "second";
            other.focusedScreen = "second";
            controller.entries = controller.entries.slice();
            compare(route.notificationScreen, first);
            add(2);
            compare(route.notificationScreen, second);
            compare(stack.slots.length, 0);
            compare(other.slots.map(slot => slot.key).join(","), "2,1");
            compare(controller.drawnIds.join(","), "2,1");
            verify(!other.slots.find(slot => slot.key === 1).card.entering);
            verify(other.slots.find(slot => slot.key === 2).card.entering);
            stack.focusedScreen = "first";
            other.focusedScreen = "first";
            add(3);
            compare(route.notificationScreen, first);
            compare(stack.slots.map(slot => slot.key).join(","), "3,2,1");
            compare(other.slots.length, 0);
            stack.screens = [second];
            other.screens = [second];
            compare(route.notificationScreen, second);
            compare(other.slots.length, 3);
            verify(other.slots.every(slot => !slot.card.entering));
            compare(stack.slots.length, 0);
        }
        function test_burst_joins_single_entrance_and_optout_clears_exit_pixels() {
            stack.animationsEnabled = true;
            add(1);
            const animation = findChild(stack, "notificationEntrance");
            verify(animation.running);
            compare(animation.duration, 200);
            // Fix an in-flight amount: a wall-clock sleep need not include a render tick.
            animation.pause();
            stack.entranceAmount = 0.4;
            const firstCard = stack.slots[0].card;
            const offset = firstCard.x;
            verify(offset > 0);
            compare(firstCard.opacity, 1);
            fuzzyCompare(offset, (stack.width + stack.edgeInset) * 0.6, 0.01);
            add(2);
            compare(stack.slots[0].card.x, offset);
            compare(firstCard.x, offset);
            compare(stack.inputItems[0].x, offset);
            compare(firstCard.opacity, 1);
            compare(firstCard.y, 52);
            animation.resume();
            tryCompare(firstCard, "x", 0, 600);
            controller.dismissEntry(controller.entries[0]);
            compare(controller.drawnIds.join(","), "1");
            compare(stack.inputItems.length, 1);
            compare(stack.exits.length, 1);
            stack.animationsEnabled = false;
            compare(stack.exits.length, 0);
            compare(stack.entranceAmount, 1);
        }
        function test_slide_input_tracks_swipe_and_optout_without_moving_incumbents() {
            add(1);
            const incumbent = stack.slots[0].card;
            stack.animationsEnabled = true;
            add(2);
            const newcomer = stack.slots[0].card;
            const animation = findChild(stack, "notificationEntrance");
            verify(animation.running);
            animation.pause();
            stack.entranceAmount = 0;
            compare(newcomer.x, stack.width + stack.edgeInset);
            compare(stack.inputItems[0].x, newcomer.x);
            compare(incumbent.x, 0);
            newcomer.swipeOffset = 10;
            compare(stack.inputItems[0].x, newcomer.x + 10);
            stack.entranceAmount = 0.5;
            compare(stack.inputItems[0].x, newcomer.x + 10);
            compare(incumbent.x, 0);
            stack.animationsEnabled = false;
            compare(newcomer.x, 0);
            compare(newcomer.opacity, 1);
            compare(newcomer.entering, false);
            compare(stack.inputItems[0].x, newcomer.swipeOffset);
        }
        function test_exit_snapshot_detaches_from_current_and_future_entrance_motion() {
            stack.animationsEnabled = true;
            add(1);
            const card = stack.slots[0].card;
            const animation = findChild(stack, "notificationEntrance");
            animation.pause();
            stack.entranceAmount = 0.4;
            const offset = card.x;
            verify(offset > 0);
            controller.dismissEntry(controller.entries[0]);
            compare(stack.exits.length, 1);
            compare(stack.exits[0], card);
            compare(card.entering, false);
            compare(stack.inputItems.length, 0);
            const slide = findChild(card, "notificationExitSlide");
            verify(slide.running);
            fuzzyCompare(slide.to + card.x, card.width + stack.edgeInset, 0.01);
            animation.complete();
            compare(card.x, offset);
            add(2);
            verify(animation.running);
            compare(card.x, offset);
            stack.animationsEnabled = false;
            compare(stack.exits.length, 0);
        }
        function test_exit_mode_is_captured_and_timeout_always_slides_data() {
            return [
                {
                    tag: "dismiss-slide",
                    expired: false,
                    mode: "slide",
                    slide: true
                },
                {
                    tag: "dismiss-fade",
                    expired: false,
                    mode: "fade",
                    slide: false
                },
                {
                    tag: "timeout-slide",
                    expired: true,
                    mode: "slide",
                    slide: true
                },
                {
                    tag: "timeout-ignores-dismiss-fade",
                    expired: true,
                    mode: "fade",
                    slide: true
                }
            ];
        }
        function test_exit_mode_is_captured_and_timeout_always_slides(data) {
            add(1);
            const card = stack.slots[0].card;
            stack.animationsEnabled = true;
            stack.dismissAnimation = data.mode;
            controller.entryEnded(1, data.expired);
            controller.entries = [];
            compare(stack.exits.length, 1);
            compare(stack.inputItems.length, 0);
            compare(card.interactive, false);
            compare(card.slideExit, data.slide);
            const slide = findChild(card, "notificationExitSlide");
            const fade = findChild(card, "notificationExitFade");
            compare(slide.running, data.slide);
            compare(fade.running, !data.slide);
            stack.dismissAnimation = data.mode === "slide" ? "fade" : "slide";
            compare(card.slideExit, data.slide);
            if (data.slide) {
                slide.pause();
                compare(slide.duration, Style.notificationExitDuration);
                compare(slide.to, card.width + stack.edgeInset);
                card.swipeOffset = slide.to / 2;
                compare(card.opacity, 1);
                slide.complete();
            } else {
                fade.pause();
                card.exitAmount = 0.4;
                compare(card.opacity, 0.4);
                compare(card.swipeOffset, 0);
                fade.complete();
            }
            compare(stack.exits.length, 0);
        }
        function test_policy_hold_keeps_existing_fade_instead_of_dismiss_slide() {
            add(1);
            stack.animationsEnabled = true;
            controller.dndState.enabled = true;
            compare(stack.exits.length, 1);
            const card = stack.exits[0];
            compare(card.ended, false);
            compare(card.slideExit, false);
            verify(findChild(card, "notificationExitFade").running);
            compare(findChild(card, "notificationExitSlide").running, false);
            stack.animationsEnabled = false;
            compare(stack.exits.length, 0);
        }
        function test_restored_exit_distinguishes_manual_fade_from_timeout_data() {
            return [
                {
                    tag: "manual",
                    expired: false
                },
                {
                    tag: "timeout",
                    expired: true
                }
            ];
        }
        function test_restored_exit_distinguishes_manual_fade_from_timeout(data) {
            controller.restored = entry(1, {
                members: [],
                wasDrawn: true
            });
            const card = stack.slots[0].card;
            stack.animationsEnabled = true;
            stack.dismissAnimation = "fade";
            if (data.expired) {
                controller.entryEnded(1, true);
                controller.restored = null;
            } else {
                card.dismissed();
            }
            compare(controller.restored, null);
            compare(stack.exits.length, 1);
            compare(card.slideExit, data.expired);
            compare(stack.inputItems.length, 0);
            stack.animationsEnabled = false;
            compare(stack.exits.length, 0);
        }
        function test_optout_during_entrance_never_replays_old_cards_when_reenabled() {
            stack.animationsEnabled = true;
            add(1);
            const old = stack.slots[0].card;
            verify(old.entering);
            stack.animationsEnabled = false;
            compare(old.entering, false);
            stack.animationsEnabled = true;
            add(2);
            compare(old.opacity, 1);
            compare(old.entering, false);
            verify(stack.slots[0].card.entering);
        }
        function test_same_timestamp_burst_is_newest_first_and_mask_tracks_held_drag() {
            controller.entries = [entry(1, {
                    received: 1
                }), entry(2, {
                    received: 1
                })];
            compare(stack.slots.map(slot => slot.key).join(","), "2,1");
            const card = stack.slots[0].card;
            card.swipeOffset = 70;
            compare(stack.inputItems[0].x, 70);
            controller.entries = controller.entries.slice();
            compare(stack.inputItems[0].x, 70);
        }
        function test_short_screen_waits_and_reloaded_or_restored_cards_do_not_reenter() {
            stack.animationsEnabled = true;
            stack.availableHeight = 96;
            add(1, {
                lastGeneration: true
            });
            add(2, {
                lastGeneration: true
            });
            add(3, {
                lastGeneration: true
            });
            compare(stack.slots.length, 2);
            compare(stack.slots[0].card.entering, false);
            compare(controller.entries.length, 3);
            stack.availableHeight = 640;
            compare(stack.slots.length, 3);
            controller.entries = [];
            controller.restored = entry(10, {
                members: [],
                actions: [],
                wasDrawn: true
            });
            compare(stack.slots.length, 1);
            compare(stack.slots[0].card.readOnly, true);
            stack.slots[0].card.dismissed();
            compare(controller.restored, null);
        }
        function test_backend_clock_publication_keeps_open_menu_and_action_identity() {
            add(1, {
                actions: [
                    {
                        identifier: "a",
                        text: "A"
                    },
                    {
                        identifier: "b",
                        text: "B"
                    },
                    {
                        identifier: "c",
                        text: "C"
                    }
                ]
            });
            const card = stack.slots[0].card;
            tryVerify(() => card.height > 44);
            const menu = findChild(card, "notificationOverflow");
            mouseClick(menu, menu.width / 2, menu.height / 2);
            tryCompare(card, "menuOpen", true);
            const command = findChild(card, "notificationAction");
            controller.entries[0].remaining = 4800;
            controller.entries = controller.entries.slice();
            compare(card.menuOpen, true);
            compare(findChild(card, "notificationAction"), command);
            Object.assign(controller.entries[0], {
                summary: "Updated body only"
            });
            controller.entries = controller.entries.slice();
            compare(card.menuOpen, true);
            compare(findChild(card, "notificationAction"), command);
            menu.closeDropdown();
        }
        function test_caption_only_update_keeps_card_and_changes_the_actual_command() {
            add(1, {
                actions: [
                    {
                        identifier: "a",
                        text: "First"
                    }
                ]
            });
            const card = stack.slots[0].card;
            const firstCommand = findChild(card, "notificationAction");
            compare(firstCommand.text, "First");
            controller.entries[0].actions[0].text = "Second";
            controller.entries = controller.entries.slice();
            compare(stack.slots[0].card, card);
            compare(findChild(card, "notificationAction").text, "Second");
            compare(card.entering, false);
        }
        function test_capture_gate_hides_every_screen_during_reroute_until_helper_exit() {
            const other = createTemporaryObject(factory, scene, {
                screen: second,
                x: 100,
                focusedScreen: "first"
            });
            verify(other);
            add(1);
            compare(route.notificationScreen, first);
            scene.captureGate = true;
            compare(stack.visible, false);
            compare(other.visible, false);
            compare(controller.drawnIds.length, 0);
            stack.focusedScreen = "second";
            other.focusedScreen = "second";
            add(2);
            compare(route.notificationScreen, second);
            compare(stack.visible, false);
            compare(other.visible, false);
            compare(controller.drawnIds.length, 0);
            scene.captureGate = false;
            compare(stack.visible, false);
            compare(other.visible, true);
            compare(controller.drawnIds.join(","), "2,1");
        }
        function test_arrival_enters_immediately_and_critical_fits_first() {
            stack.animationsEnabled = true;
            add(1);
            compare(stack.slots.length, 1);
            compare(controller.drawnIds.length, 1);
            verify(stack.slots[0].card.entering);
            stack.animationsEnabled = false;
            controller.entries = [];
            stack.availableHeight = 96;
            add(2, {
                urgency: 2
            });
            add(3, {
                urgency: 2
            });
            add(4, {
                body: "large body ".repeat(50),
                plainBody: "large body ".repeat(50)
            });
            tryCompare(stack, "height", 96);
            compare(stack.slots.map(slot => slot.key).join(","), "3,2");
            verify(controller.entries.some(entry => entry.key === 4));
        }
    }
}
