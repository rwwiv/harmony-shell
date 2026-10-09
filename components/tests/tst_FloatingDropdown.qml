import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".." as Shared

Item {
    id: host
    width: 360
    height: 260
    Controls.Button {
        id: trigger
        x: 12
        y: 200
        width: 328
        height: 36
    }
    Shared.FloatingDropdown {
        id: popup
        trigger: trigger
        host: host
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
            compare(host.height, 260);
            let point = popup.background.mapToItem(host, 0, 0);
            verify(point.y >= 0 && point.y + popup.height <= trigger.y);
            popup.close();
            trigger.y = 4;
            trigger.x = 300;
            popup.open();
            tryCompare(popup, "opened", true);
            verify(!popup.flipped);
            point = popup.background.mapToItem(host, 0, 0);
            verify(point.x >= 0 && point.x + popup.width <= host.width);
            verify(point.y >= trigger.y + trigger.height);
            host.height = 100;
            tryVerify(() => popup.height < 124);
            point = popup.background.mapToItem(host, 0, 0);
            verify(point.y + popup.height <= host.height);
            popup.close();
        }
    }
}
