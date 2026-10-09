import QtQuick
import QtTest
import ".." as Shared

Item {
    id: fixture
    width: 180
    height: 80
    Component {
        id: opticalComponent
        Shared.BarIconSlot {
            contentComponent: Item {
                readonly property rect layoutBounds: Qt.rect(-3, 7, 22, 14)
                readonly property rect opticalBounds: Qt.rect(0, 7, 18, 14)
                implicitWidth: 40
                implicitHeight: 32
            }
        }
    }
    Component {
        id: slotComponent
        Shared.BarIconSlot {
            contentComponent: Item {
                property bool largest: true
                readonly property rect layoutBounds: Qt.rect(-3, 7, 18, 14)
                implicitWidth: 40
                implicitHeight: 32
                Rectangle {
                    x: -3
                    y: 7
                    width: parent.largest ? 18 : 5
                    height: 14
                    color: "white"
                }
            }
        }
    }
    TestCase {
        name: "BarIconSlot"
        when: windowShown
        function test_optical_bearings_preserve_full_canvas() {
            const slot = createTemporaryObject(opticalComponent, fixture);
            compare(slot.width, 40);
            compare(slot.layoutBounds, Qt.rect(8, 7, 22, 14));
            compare(slot.opticalBounds, Qt.rect(11, 7, 18, 14));
            compare(slot.loadedContent.mapToItem(slot, -3, 7), Qt.point(8, 7));
            compare(slot.loadedContent.width, 40);
        }
        function test_native_origin_normalized_and_largest_reserved() {
            const slot = createTemporaryObject(slotComponent, fixture);
            verify(slot);
            compare(slot.width, 40);
            compare(slot.height, 28);
            const content = slot.loadedContent;
            for (const largest of [true, false, true]) {
                content.largest = largest;
                compare(slot.width, 40);
                compare(slot.layoutBounds, Qt.rect(11, 7, 18, 14));
                compare(content.mapToItem(slot, -3, 7), Qt.point(11, 7));
                compare(content.width, 40);
                compare(content.height, 32);
            }
        }
    }
}
