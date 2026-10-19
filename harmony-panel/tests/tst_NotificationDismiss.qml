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
    TestCase {
        name: "NotificationDismiss"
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
    }
}
