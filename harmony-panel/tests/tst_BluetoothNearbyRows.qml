pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".."
import "../components"
import "../components/PanelStyle.js" as Style

TestCase {
    id: suite
    name: "BluetoothNearbyRows"
    when: windowShown
    visible: true
    width: 600
    height: 600
    Component {
        id: controlsComponent
        QtObject {
            property bool flatBluetooth: true
            property bool bluetooth: true
            property bool showAvailable: true
            property bool overview: false
            property real cornerRadius: 12
            property real detailCornerScale: 1
            property real pillWidth: 125
            property string selectedPath: ""
            property var selectedAnchor: null
            property var confirmation: null
            property var prompt: null
            property string operationTarget: ""
            property string operationAction: ""
            property var operationAnchor: null
            property string queuedConnect: ""
            property string actionError: ""
            property string lease: "fixture:1"
            property string adapterPath: "/adapter/one"
            property int operationRequestId: 0
            property bool ownsLease: true
            property bool backendActionable: true
            property bool pointerInInventory: false
            property var credentialOwner: null
            property string credentialKind: ""
            readonly property bool hasCredential: !!credentialOwner && credentialOwner.credentialShowing
            property var partialEntries: []
            property bool operationMarked: false
            property bool powerChanging: false
            property string powerStatus: ""
            property string runningVerb: "Pairing"
            property string waitingReason: "Waiting: Pairing Sam’s Pixel 9"
            property bool actionable: true
            property bool connectionActionable: true
            property bool powered: true
            property var observedPower: true
            property bool cancelRequested: false
            property var entries: []
            property var calls: []
            property var metadata: ({})
            property var controller: QtObject {
                property bool ready: true
                property bool busy: false
                property bool pending: false
                property string phase: ""
                property string errorCode: ""
                property string errorText: ""
                property bool codeSent: false
                property int requestId: 0
                property var prompt: null
            }
            signal clearSecrets
            function nearbyStatus(entry) {
                return metadata[entry.path] || "";
            }
            function pairingFailure(entry) {
                return operationTarget === entry.path ? actionError : "";
            }
            function recordPointer(anchor, position) {
            }
            function request(action, target, value) {
                calls = calls.concat([
                    {
                        action: action,
                        target: target
                    }
                ]);
            }
        }
    }
    Component {
        id: entryComponent
        WirelessEntry {
            width: 326
            animationsEnabled: false
        }
    }
    Component {
        id: groupComponent
        PopupFocusGroup {}
    }
    Component {
        id: nextComponent
        Controls.Button {
            text: "Next"
            y: 400
        }
    }
    function makeControls() {
        return createTemporaryObject(controlsComponent, suite);
    }
    function makeRow(controls, changes, line = "") {
        const entry = Object.assign({
            path: "/device/phone",
            adapter: "/adapter/one",
            name: "Sam’s Pixel 9",
            named: true,
            address: "4C:87:5D:12:34:56",
            connected: false,
            saved: false,
            trusted: false,
            blocked: false
        }, changes || {});
        controls.entries = controls.entries.concat([entry]);
        const metadata = Object.assign({}, controls.metadata);
        metadata[entry.path] = line;
        controls.metadata = metadata;
        const row = createTemporaryObject(entryComponent, suite, {
            controls: controls,
            entry: entry
        });
        verify(row !== null);
        return row;
    }
    function listRow(row) {
        const result = findChild(row, "wirelessListRow-" + row.entry.path);
        verify(result !== null);
        return result;
    }
    function test_metadata_consumes_control_helper_without_a_second_lane_data() {
        return [
            {
                tag: "type",
                line: "Keyboard",
                named: true,
                name: "MX Keys Mini"
            },
            {
                tag: "unnamed",
                line: "Headphones · E3:1D:44:6A:02:9F",
                named: false,
                name: "E3-1D-44-6A-02-9F"
            },
            {
                tag: "tail",
                line: "Display · …7F:AA",
                named: true,
                name: "[TV] Samsung Q80 Series"
            },
            {
                tag: "full address",
                line: "Display · 4C:87:5D:12:7F:AA",
                named: true,
                name: "[TV] Samsung Q80 Series"
            }
        ];
    }
    function test_metadata_consumes_control_helper_without_a_second_lane(data) {
        const controls = makeControls();
        const row = makeRow(controls, {
            name: data.name,
            named: data.named,
            battery: 80
        }, data.line);
        const view = listRow(row);
        compare(view.variant, "action");
        compare(view.lane, "command");
        compare(view.laneWidth, 0);
        compare(view.statusLabel.text, data.line);
        compare(view.nameLabel.text, data.named ? data.name : "Unnamed device");
        compare(view.command.text, "Pair");
        compare(view.command.width, controls.pillWidth);
        compare(view.command.x + view.command.width, row.width);
        verify(!view.menu.visible);
        verify(!findChild(row, "bluetoothBattery-" + row.entry.path).visible);
        compare(row.Accessible.name, "Pair " + view.nameLabel.text);
        verify(row.Accessible.description.includes(data.line));
    }
    function test_failure_replaces_metadata_on_one_line_without_moving_the_lane_data() {
        return [
            {
                tag: "with metadata",
                line: "Phone"
            },
            {
                tag: "without metadata",
                line: ""
            }
        ];
    }
    function test_observed_metadata_updates_the_rest_geometry_but_a_failure_does_not() {
        const controls = makeControls();
        const row = makeRow(controls, {}, "");
        const view = listRow(row);
        compare(view.statusAtRest, false);
        controls.metadata = {
            "/device/phone": "Phone"
        };
        compare(view.statusAtRest, true);
        compare(view.statusText, "Phone");
        compare(view.statusLabel.y, view.nameArea.y + view.nameArea.height + Style.spaceAttached);
        compare(view.command.y, (row.nearbyBaseHeight - view.command.height) / 2);
        controls.metadata = {};
        compare(view.statusAtRest, false);
        compare(view.statusText, "");
    }
    function test_long_name_has_full_accessible_name_and_the_shared_name_tooltip() {
        const controls = makeControls();
        const name = "[TV] Samsung Q80 Series in the living room";
        const row = makeRow(controls, {
            name: name
        }, "Display · …7F:AA");
        const view = listRow(row);
        verify(view.nameLabel.truncated);
        compare(view.nameLabel.wrapMode, Text.NoWrap);
        compare(view.tooltip.text, name);
        compare(view.tooltip.textElided, true);
        compare(row.Accessible.name, "Pair " + name);
    }
    function test_failure_replaces_metadata_on_one_line_without_moving_the_lane(data) {
        const controls = makeControls();
        const row = makeRow(controls, {}, data.line);
        const view = listRow(row);
        const nameY = view.nameArea.y;
        const pillY = view.command.y;
        const initialHeight = row.implicitHeight;
        controls.operationTarget = row.entry.path;
        controls.operationAction = "pair";
        controls.actionError = "Could not pair. Try again.";
        compare(view.statusText, controls.actionError);
        compare(view.statusLabel.color, PopupStyle.error);
        compare(view.statusLabel.wrapMode, Text.NoWrap);
        compare(view.errorText, "");
        verify(!view.errorLabel.visible);
        compare(view.nameArea.y, nameY);
        compare(view.command.y, pillY);
        compare(view.command.x + view.command.width, row.width);
        tryCompare(row, "implicitHeight", initialHeight + (data.line ? 0 : view.statusLabel.implicitHeight));
        controls.actionError = "";
        compare(view.statusText, data.line);
        compare(view.statusLabel.color, PopupStyle.secondary);
        tryCompare(row, "implicitHeight", initialHeight);
    }
    function test_blocked_device_keeps_full_line_and_focus_but_no_action() {
        const controls = makeControls();
        const row = makeRow(controls, {
            name: "Office Printer M479",
            blocked: true
        }, "Printer");
        const view = listRow(row);
        compare(view.lane, "none");
        compare(view.nameWidth, row.width);
        compare(view.statusLabel.width, row.width);
        compare(view.statusLabel.text, "Blocked · Unblock with bluetoothctl");
        verify(!view.statusLabel.truncated);
        verify(!view.command.visible);
        verify(!view.menu.visible);
        verify(row.enabled);
        row.forceActiveFocus(Qt.TabFocusReason);
        verify(row.activeFocus);
        verify(row.Accessible.description.includes(view.statusLabel.text));
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Space);
        compare(controls.calls.length, 0);
    }
    function test_row_keys_invoke_pair_and_the_pill_never_takes_tab() {
        const controls = makeControls();
        const row = makeRow(controls, {}, "Phone");
        const view = listRow(row);
        const next = createTemporaryObject(nextComponent, suite);
        row.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Space);
        compare(controls.calls.length, 2);
        compare(controls.calls[0].action, "pair");
        compare(controls.calls[0].target, row.entry.path);
        compare(view.command.focusPolicy, Qt.NoFocus);
        verify(!view.command.activeFocusOnTab);
        keyClick(Qt.Key_Tab);
        verify(next.activeFocus);
    }
    function test_pending_and_blocked_peers_refuse_activation_without_losing_focus() {
        const controls = makeControls();
        const row = makeRow(controls, {}, "Phone");
        const view = listRow(row);
        controls.controller.pending = true;
        controls.actionable = false;
        controls.operationTarget = "/device/other";
        controls.operationMarked = true;
        row.forceActiveFocus(Qt.TabFocusReason);
        verify(row.activeFocus);
        verify(view.blocked);
        compare(view.nameLabel.color, PopupStyle.disabledText);
        verify(row.Accessible.description.includes(controls.waitingReason));
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Space);
        compare(controls.calls.length, 0);
        controls.operationTarget = row.entry.path;
        verify(!view.blocked);
        verify(row.activeFocus);
        keyClick(Qt.Key_Return);
        compare(controls.calls.length, 0);
    }
    function test_group_moves_between_row_roots_without_wrapping_or_pill_stops() {
        const controls = makeControls();
        const first = makeRow(controls, {
            path: "/device/first"
        }, "Phone");
        const blocked = makeRow(controls, {
            path: "/device/blocked",
            blocked: true
        }, "Printer");
        const last = makeRow(controls, {
            path: "/device/last"
        }, "Keyboard");
        blocked.y = first.height;
        last.y = blocked.y + blocked.height;
        const group = createTemporaryObject(groupComponent, suite, {
            members: [first, blocked, last]
        });
        group.focusMember(0, Qt.TabFocusReason);
        keyClick(Qt.Key_Up);
        verify(first.activeFocus);
        keyClick(Qt.Key_Down);
        verify(blocked.activeFocus);
        keyClick(Qt.Key_Down);
        verify(last.activeFocus);
        keyClick(Qt.Key_Down);
        verify(last.activeFocus);
        keyClick(Qt.Key_Home);
        verify(first.activeFocus);
        keyClick(Qt.Key_End);
        verify(last.activeFocus);
        verify(!first.activeFocusOnTab);
        verify(!blocked.activeFocusOnTab);
        verify(last.activeFocusOnTab);
        group.members = [];
    }
    function test_focus_ring_is_inset_on_the_row_and_not_the_pill() {
        const controls = makeControls();
        const row = makeRow(controls, {}, "Phone");
        const view = listRow(row);
        const next = createTemporaryObject(nextComponent, suite);
        row.forceActiveFocus(Qt.MouseFocusReason);
        const ring = view.children.find(child => child.objectName === "popupFocusRing");
        verify(ring !== undefined);
        verify(!ring.visible);
        next.forceActiveFocus(Qt.MouseFocusReason);
        keyClick(Qt.Key_Backtab);
        verify(row.activeFocus);
        tryVerify(() => ring.visible);
        compare(ring.border.width, Style.focusRingWidth);
        compare(ring.x, Style.focusRingInset);
        compare(ring.y, Style.focusRingInset);
        compare(ring.width, view.width - 2 * Style.focusRingInset);
        compare(ring.height, view.height - 2 * Style.focusRingInset);
        verify(!findChild(view, "loneCommandFocusRing").visible);
    }
}
