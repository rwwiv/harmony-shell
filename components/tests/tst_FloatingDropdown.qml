import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".." as Shared

Item {
    id: testHost
    width: 360
    height: 260
    Controls.Button {
        id: testTrigger
        x: 12
        y: 200
        width: 328
        height: 36
    }
    Shared.FloatingDropdown {
        id: popup
        trigger: testTrigger
        host: testHost
        contentItem: Item {
            implicitHeight: 108
        }
    }
    TestCase {
        name: "FloatingDropdown"
        when: windowShown
        function test_flips_and_clamps_without_resizing_host() {
            popup.open();
            tryCompare(popup, "opened", true);
            verify(popup.flipped);
            compare(popup.height, 124);
            compare(testHost.height, 260);
            let point = popup.background.mapToItem(testHost, 0, 0);
            verify(point.y >= 0 && point.y + popup.height <= testTrigger.y);
            popup.close();
            testTrigger.y = 4;
            testTrigger.x = 300;
            popup.open();
            tryCompare(popup, "opened", true);
            verify(!popup.flipped);
            point = popup.background.mapToItem(testHost, 0, 0);
            verify(point.x >= 0 && point.x + popup.width <= testHost.width);
            verify(point.y >= testTrigger.y + testTrigger.height);
            testHost.height = 100;
            tryVerify(() => popup.height < 124);
            point = popup.background.mapToItem(testHost, 0, 0);
            verify(point.y + popup.height <= testHost.height);
            popup.close();
        }
    }
}
