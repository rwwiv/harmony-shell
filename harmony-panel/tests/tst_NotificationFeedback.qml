pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Panel
import "../components" as Shared

// Real hover events must not seed the swipe suite's synthetic pointer velocity.
Item {
    id: scene
    width: 800
    height: 800
    Component {
        id: factory
        Panel.NotificationCard {
            x: 100
            y: 100
            popupHost: scene
            animationsEnabled: false
            entry: ({
                    key: 1,
                    summary: "Sticky notification",
                    members: [true],
                    urgency: 2,
                    expireTimeout: 0,
                    actions: [
                        {
                            identifier: "default",
                            text: "default"
                        }
                    ]
                })
        }
    }
    Component {
        id: metricsFactory
        TextMetrics {}
    }
    TestCase {
        name: "NotificationFeedback"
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
        function init() {
            failOnWarning(/.*/);
            card = createTemporaryObject(factory, scene);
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
            mouseMove(scene, 10, 10);
        }
        function test_hover_and_hit_target_stay_small_data() {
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
        function test_hover_and_hit_target_stay_small(data) {
            card.sizeBoost = data.s;
            const button = findChild(card, "notificationDismiss");
            verify(button.visible);
            compare(button.font.pixelSize, 16);
            compare(button.width, 24);
            compare(button.height, 24);
            mouseMove(button, button.width / 2, button.height / 2);
            tryCompare(button, "hovered", true);
            compare(button.background.width, 24);
            compare(button.background.height, 24);
            compare(button.background.radius, 12);
            fuzzyCompare(button.background.mapToItem(card, 0, 0).y, button.mapToItem(card, 0, 0).y, 0.01);
            compare(button.background.color.toString(), Shared.PopupStyle.hoverFill.toString());
            mouseClick(button, button.width / 2, button.height / 2);
            compare(dismissed.count, 1);
            compare(invoked.count, 0);
            mouseMove(button, button.width + 2, button.height / 2);
            tryCompare(button, "hovered", false);
            mouseClick(button, button.width + 2, button.height / 2);
            compare(dismissed.count, 1);
            compare(invoked.count, 1);
            compare(invoked.signalArguments[0][0], "default");
        }
        function test_action_hover_is_a_centred_pill_data() {
            return [
                {
                    tag: "single",
                    s: 1,
                    actions: [
                        {
                            identifier: "view",
                            text: "View"
                        }
                    ]
                },
                {
                    tag: "unequal-boosted",
                    s: 1.25,
                    actions: [
                        {
                            identifier: "view",
                            text: "View"
                        },
                        {
                            identifier: "open",
                            text: "Open report"
                        }
                    ]
                }
            ];
        }
        function test_action_hover_is_a_centred_pill(data) {
            card.sizeBoost = data.s;
            card.entry = {
                key: 1,
                summary: "Build is ready",
                members: [true],
                urgency: 2,
                expireTimeout: 0,
                actions: data.actions
            };
            verify(waitForPolish(card));
            const actions = Array.from(card.actionRow.children).filter(child => child.objectName === "notificationAction");
            compare(actions.length, data.actions.length);
            for (let index = 0; index < actions.length; index++) {
                const action = actions[index];
                mouseMove(action, action.width / 2, action.height / 2);
                tryCompare(action, "hovered", true);
                const background = action.background;
                fuzzyCompare(background.radius, background.height / 2, 0.01);
                fuzzyCompare(background.width, action.width, 0.01);
                fuzzyCompare(background.mapToItem(card, 0, 0).x, action.mapToItem(card, 0, 0).x, 0.01);
                const metrics = createTemporaryObject(metricsFactory, scene, {
                    font: action.font,
                    text: action.text
                });
                verify(metrics);
                verify(!action.label.truncated, "label width " + action.label.width + ", natural " + action.label.implicitWidth + ", target " + action.width);
                fuzzyCompare(background.mapToItem(card, background.width / 2, 0).x, action.label.mapToItem(card, metrics.tightBoundingRect.x + metrics.tightBoundingRect.width / 2, 0).x, 1);
                // The shared text column snaps its centred position to pixels.
                fuzzyCompare(background.mapToItem(card, background.width / 2, background.height / 2).y, action.label.mapToItem(card, action.label.width / 2, action.label.height / 2).y, 0.5);
                compare(background.color.toString(), Shared.PopupStyle.hoverFill.toString());
                if (index === 0)
                    fuzzyCompare(action.label.mapToItem(card, 0, 0).x, card.readingLeft, 0.01);
                mouseClick(action, action.width / 2, action.height / 2);
                compare(invoked.count, index + 1);
                compare(invoked.signalArguments[index][0], data.actions[index].identifier);
                compare(dismissed.count, 0);
            }
        }
    }
}
