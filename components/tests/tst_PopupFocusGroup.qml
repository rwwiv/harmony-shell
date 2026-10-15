import QtQuick
import QtTest
import ".." as Shared

Item {
    id: fixture
    width: 400
    height: 400
    Component {
        id: groupFactory
        Item {
            property alias group: group
            property alias before: before
            property alias after: after
            property list<Item> peers: [one, two, three, four, five]
            Shared.PopupCommand {
                id: before
                text: "Before"
            }
            Shared.PopupCommand {
                id: one
                y: 44
                text: "One"
            }
            Shared.PopupCommand {
                id: two
                y: 88
                text: "Two"
            }
            Shared.PopupCommand {
                id: three
                y: 132
                text: "Three"
            }
            Shared.PopupCommand {
                id: four
                y: 176
                text: "Four"
            }
            Shared.PopupCommand {
                id: five
                y: 220
                text: "Five"
            }
            Shared.PopupCommand {
                id: after
                y: 264
                text: "After"
            }
            Shared.PopupFocusGroup {
                id: group
                members: parent.peers
            }
        }
    }
    TestCase {
        name: "PopupFocusGroup"
        when: windowShown
        function init() {
            failOnWarning(/.*/);
        }
        function build() {
            const host = createTemporaryObject(groupFactory, fixture);
            verify(waitForRendering(host));
            return host;
        }
        function test_one_tab_stop_and_roving_pointer_focus() {
            const host = build();
            host.before.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Tab);
            verify(host.peers[0].activeFocus);
            keyClick(Qt.Key_Down);
            verify(host.peers[1].activeFocus);
            verify(host.peers[1].visualFocus);
            keyClick(Qt.Key_Tab);
            verify(host.after.activeFocus);
            keyClick(Qt.Key_Backtab);
            verify(host.peers[1].activeFocus);
            mouseClick(host.peers[3], 30, 20);
            compare(host.group.currentIndex, 3);
            verify(!host.peers[3].visualFocus);
            compare(host.peers.filter(peer => peer.activeFocusOnTab).length, 1);
        }
        function test_axis_home_end_and_no_wrap_data() {
            return [
                {
                    tag: "vertical",
                    axis: "vertical",
                    next: Qt.Key_Down,
                    cross: Qt.Key_Right
                },
                {
                    tag: "horizontal",
                    axis: "horizontal",
                    next: Qt.Key_Right,
                    cross: Qt.Key_Down
                }
            ];
        }
        function test_tab_walk_visits_peers_and_can_restore_roving_default() {
            const host = build();
            host.group.tabWalk = true;
            host.before.forceActiveFocus(Qt.TabFocusReason);
            for (const peer of host.peers) {
                keyClick(Qt.Key_Tab);
                verify(peer.activeFocus);
            }
            keyClick(Qt.Key_Tab);
            verify(host.after.activeFocus);
            keyClick(Qt.Key_Backtab);
            verify(host.peers[4].activeFocus);
            host.group.tabWalk = false;
            compare(host.peers.filter(peer => peer.activeFocusOnTab).length, 1);
            keyClick(Qt.Key_Backtab);
            verify(host.before.activeFocus);
        }
        function test_axis_home_end_and_no_wrap(data) {
            const host = build();
            host.group.axis = data.axis;
            host.group.focusMember(0, Qt.TabFocusReason);
            keyClick(data.cross);
            compare(host.group.currentIndex, 0);
            keyClick(data.next);
            compare(host.group.currentIndex, 1);
            keyClick(Qt.Key_End);
            compare(host.group.currentIndex, 4);
            keyClick(data.next);
            compare(host.group.currentIndex, 4);
            keyClick(Qt.Key_Home);
            compare(host.group.currentIndex, 0);
        }
        function test_two_members_every_arrow_and_only_stop_tabs() {
            const host = build();
            host.group.members = host.peers.slice(0, 2);
            host.group.onlyStop = true;
            host.group.focusMember(0, Qt.TabFocusReason);
            for (const key of [Qt.Key_Left, Qt.Key_Up, Qt.Key_Right, Qt.Key_Down]) {
                const old = host.group.currentIndex;
                keyClick(key);
                compare(host.group.currentIndex, 1 - old);
            }
            keyClick(Qt.Key_Tab);
            compare(host.group.currentIndex, 1);
            keyClick(Qt.Key_Backtab);
            compare(host.group.currentIndex, 0);
            verify(host.peers[0].visualFocus);
        }
        function test_grid_crosses_rows_short_row_and_mirrors_data() {
            return [
                {
                    tag: "ltr",
                    mirrored: false,
                    next: Qt.Key_Right
                },
                {
                    tag: "rtl",
                    mirrored: true,
                    next: Qt.Key_Left
                }
            ];
        }
        function test_grid_crosses_rows_short_row_and_mirrors(data) {
            const host = build();
            host.group.axis = "grid";
            host.group.columns = 3;
            host.group.LayoutMirroring.enabled = data.mirrored;
            host.group.focusMember(2, Qt.TabFocusReason);
            keyClick(Qt.Key_Down);
            compare(host.group.currentIndex, 2);
            keyClick(data.next);
            compare(host.group.currentIndex, 3);
            keyClick(Qt.Key_Up);
            compare(host.group.currentIndex, 0);
            keyClick(Qt.Key_Down);
            compare(host.group.currentIndex, 3);
            keyClick(Qt.Key_End);
            compare(host.group.currentIndex, 4);
            keyClick(data.next);
            compare(host.group.currentIndex, 4);
            keyClick(Qt.Key_Home);
            compare(host.group.currentIndex, 0);
        }
        function test_skips_unavailable_but_keeps_enabled_blocked_peer() {
            const host = build();
            host.peers[1].enabled = false;
            host.peers[2].visible = false;
            host.peers[3].pending = true;
            host.group.focusMember(0, Qt.TabFocusReason);
            keyClick(Qt.Key_Down);
            compare(host.group.currentIndex, 3);
            verify(host.peers[3].activeFocus);
            host.group.wrap = true;
            keyClick(Qt.Key_End);
            keyClick(Qt.Key_Down);
            compare(host.group.currentIndex, 0);
        }
        function test_grid_layout_direction_rtl_without_mirroring() {
            const host = build();
            host.group.axis = "grid";
            host.group.columns = 3;
            host.group.layoutDirection = Qt.RightToLeft;
            host.group.onlyStop = true;
            host.group.focusMember(0, Qt.TabFocusReason);
            keyClick(Qt.Key_Left);
            compare(host.group.currentIndex, 1);
            keyClick(Qt.Key_Down);
            compare(host.group.currentIndex, 4);
            keyClick(Qt.Key_Up);
            compare(host.group.currentIndex, 1);
            keyClick(Qt.Key_Right);
            compare(host.group.currentIndex, 0);
            keyClick(Qt.Key_Right);
            compare(host.group.currentIndex, 0);
            host.group.axis = "horizontal";
            keyClick(Qt.Key_Left);
            compare(host.group.currentIndex, 1);
            keyClick(Qt.Key_Right);
            compare(host.group.currentIndex, 0);
        }
        function test_membership_restores_peer_focus_policy() {
            const host = build();
            host.group.focusMember(1, Qt.MouseFocusReason);
            host.group.members = [host.peers[1], host.peers[0]];
            compare(host.group.currentIndex, 0);
            verify(host.peers[1].activeFocus);
            compare(host.peers[2].Keys.forwardTo.length, 0);
            verify(host.peers[2].activeFocusOnTab);
            host.group.members = [];
            verify(host.peers[0].activeFocusOnTab);
            verify(host.peers[1].activeFocusOnTab);
            compare(host.peers[0].Keys.forwardTo.length, 0);
        }
    }
}
