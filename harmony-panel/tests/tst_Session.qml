pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"
import "../components/PanelStyle.js" as Style
import "../components/ActionCatalogue.js" as Catalogue

TestCase {
    id: testCase
    name: "Session"
    visible: true
    when: windowShown
    width: 400
    height: 600
    property int escapes: 0
    Keys.onEscapePressed: escapes++
    QtObject {
        id: fake
        property bool busy: false
        property bool checking: false
        property string errorText: ""
        property var calls: []
        property int refreshes: 0
        property var context: ({
                commands: {
                    "system-lock": true,
                    "systemctl": true,
                    "system-logout": true,
                    "system-reboot": true,
                    "system-shutdown": true
                },
                features: {
                    suspend: true
                }
            })
        readonly property var rows: Catalogue.all().filter(row => row.category === "Session").map(row => Catalogue.describe(row.id, context))
        function refresh() {
            refreshes++;
        }
        function activate(id, confirmed) {
            const plan = Catalogue.prepare(id, context, confirmed);
            if (!plan.ok)
                return false;
            calls = calls.concat([
                {
                    id: id,
                    confirmed: confirmed
                }
            ]);
            return true;
        }
    }
    Component {
        id: menuComponent
        SessionMenu {
            controller: fake
        }
    }
    function init() {
        fake.calls = [];
        fake.busy = false;
        fake.checking = false;
        escapes = 0;
    }
    function test_open_cancel_and_reopen_never_execute() {
        const menu = createTemporaryObject(menuComponent, testCase);
        menu.reset();
        mouseClick(findChild(menu, "session.logout"));
        compare(menu.pendingId, "session.logout");
        verify(findChild(menu, "sessionCancel").activeFocus);
        keyClick(Qt.Key_Return);
        compare(menu.pendingId, "");
        mouseClick(findChild(menu, "session.restart"));
        keyClick(Qt.Key_Escape);
        compare(menu.pendingId, "");
        verify(findChild(menu, "session.restart").visualFocus);
        mouseClick(findChild(menu, "session.shutdown"));
        menu.reset();
        compare(menu.pendingId, "");
        compare(fake.calls.length, 0);
    }
    function test_confirmation_motion_never_delays_focus_cancel_or_dispatch() {
        const menu = createTemporaryObject(menuComponent, testCase);
        menu.reset();
        const motion = findChild(menu, "sessionTaskEntrance");
        compare(motion.amount, 1);
        menu.choose(fake.rows.find(row => row.id === "session.logout"), Qt.TabFocusReason);
        compare(motion.amount, 0);
        verify(findChild(menu, "sessionCancel").activeFocus);
        compare(fake.calls.length, 0);
        tryVerify(() => motion.amount > 0 && motion.amount < 1);
        menu.cancel(Qt.TabFocusReason);
        compare(menu.pendingId, "");
        verify(findChild(menu, "session.logout").activeFocus);
        compare(motion.amount, 0);
        tryCompare(motion, "amount", 1);
        menu.choose(fake.rows.find(row => row.id === "session.shutdown"));
        findChild(menu, "sessionConfirm").clicked();
        compare(fake.calls.length, 1);
        compare(fake.calls[0].id, "session.shutdown");
        menu.animationsEnabled = false;
        compare(motion.amount, 1);
        menu.choose(fake.rows.find(row => row.id === "session.logout"));
        compare(motion.amount, 1);
    }
    function test_command_layout_and_confirmation_buttons() {
        const menu = createTemporaryObject(menuComponent, testCase, {
            width: Style.popupWidth - 2 * Style.sessionOuterInset
        });
        mouseMove(testCase, 399, 599);
        const first = findChild(menu, "session.lock");
        const header = findChild(menu, "sessionHeader");
        verify(!header.visible);
        compare(first.mapToItem(menu, 0, 0).y, 0);
        const ids = ["lock", "logout", "suspend", "restart", "shutdown"];
        compare(fake.rows.map(row => row.id), ids.map(id => "session." + id));
        compare(fake.rows.map(row => row.text), ["Lock", "Log out", "Sleep", "Restart", "Shut down"]);
        compare(findChild(menu, "session.screensaver"), null);
        for (const id of ids) {
            const row = findChild(menu, "session." + id);
            verify(!row.grouped);
            verify(row.background.color.a > 0);
            compare(row.background.border.width, 0);
            compare(row.parent.parent.color, undefined);
            const upper = id === "lock" || id === "suspend";
            fuzzyCompare(row.width, (menu.width - (upper ? 8 : 16)) / (upper ? 2 : 3), 0.01);
            compare(row.height, upper ? 56 : 60);
            compare(row.label.font.pixelSize, Style.primarySize);
            verify(!row.label.font.bold);
            compare(row.label.horizontalAlignment, Text.AlignHCenter);
            compare(row.background.radius, 6 * PopupStyle.cornerScale);
            compare(row.background.width, row.width);
            compare(row.Accessible.name, row.text);
        }
        const logout = findChild(menu, "session.logout");
        const sleep = findChild(menu, "session.suspend");
        const shutdown = findChild(menu, "session.shutdown");
        const separator = findChild(menu, "sessionGroupSeparator");
        verify(separator.visible);
        compare(separator.height, 1);
        compare(separator.mapToItem(menu, 0, 0).x - first.mapToItem(menu, 0, 0).x, 12);
        compare(separator.width, menu.width - 24);
        compare(separator.mapToItem(menu, 0, separator.height / 2).y, (first.mapToItem(menu, 0, first.height).y + logout.mapToItem(menu, 0, 0).y) / 2);
        compare(separator.color, PopupStyle.popupEdge);
        fuzzyCompare(separator.color.a, 0.1, 0.005);
        compare(sleep.mapToItem(menu, 0, 0).y, first.mapToItem(menu, 0, 0).y);
        compare(logout.mapToItem(menu, 0, 0).y, shutdown.mapToItem(menu, 0, 0).y);
        compare(separator.mapToItem(menu, 0, 0).y - first.mapToItem(menu, 0, first.height).y, 16);
        compare(logout.mapToItem(menu, 0, 0).y - separator.mapToItem(menu, 0, separator.height).y, 16);
        compare(shutdown.mapToItem(menu, 0, shutdown.height).y - first.mapToItem(menu, 0, 0).y, 149);
        mouseMove(first, first.width / 2, first.height / 2);
        tryCompare(first, "hovered", true);
        verify(first.background.color.a > 0);
        compare(first.background.border.width, 0);
        verify(findChild(menu, "session.logout").background.color.a > 0);
        verify(!findChild(menu, "session.logout").hovered);
        const listHeight = menu.implicitHeight;
        compare(listHeight, 149);
        mouseClick(findChild(menu, "session.logout"));
        tryVerify(() => menu.implicitHeight < listHeight);
        verify(!separator.visible);
        for (const name of ["sessionCancel", "sessionConfirm"]) {
            const button = findChild(menu, name);
            verify(!button.grouped);
            verify(button.background.color.a > 0);
            compare(button.background.border.width, 0);
        }
        keyClick(Qt.Key_Escape);
        tryCompare(menu, "implicitHeight", listHeight);
        verify(separator.visible);
    }
    function test_tab_order_and_checking_block_activation() {
        const menu = createTemporaryObject(menuComponent, testCase);
        const first = findChild(menu, "session.lock");
        first.forceActiveFocus(Qt.TabFocusReason);
        verify(first.visualFocus);
        compare(first.background.border.width, 0);
        for (const id of ["suspend", "logout", "restart", "shutdown"]) {
            keyClick(Qt.Key_Tab);
            verify(findChild(menu, "session." + id).activeFocus, id);
        }
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(findChild(menu, "session.restart").activeFocus);
        keyClick(Qt.Key_Return);
        compare(menu.pendingId, "session.restart");
        keyClick(Qt.Key_Escape);
        fake.checking = true;
        for (const row of fake.rows) {
            const button = findChild(menu, row.id);
            verify(button.visible);
            verify(!button.enabled);
            button.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Return);
            mouseClick(button);
        }
        compare(menu.pendingId, "");
        compare(fake.calls.length, 0);
    }
    function test_navigation_from_root_wraps_and_skips_disabled() {
        const menu = createTemporaryObject(menuComponent, testCase);
        menu.reset();
        keyClick(Qt.Key_Down);
        verify(findChild(menu, "session.lock").visualFocus);
        keyClick(Qt.Key_Up);
        verify(findChild(menu, "session.shutdown").visualFocus);
        keyClick(Qt.Key_Tab);
        verify(findChild(menu, "session.lock").visualFocus);
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(findChild(menu, "session.shutdown").visualFocus);
        keyClick(Qt.Key_Home);
        verify(findChild(menu, "session.lock").visualFocus);
        findChild(menu, "session.logout").enabled = false;
        keyClick(Qt.Key_Down);
        verify(findChild(menu, "session.suspend").visualFocus);
        keyClick(Qt.Key_End);
        verify(findChild(menu, "session.shutdown").visualFocus);
        compare(fake.calls.length, 0);
        menu.reset();
        keyClick(Qt.Key_Tab);
        verify(findChild(menu, "session.lock").visualFocus);
        menu.reset();
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(findChild(menu, "session.shutdown").visualFocus);
    }
    function test_confirmation_escape_and_busy_navigation() {
        const menu = createTemporaryObject(menuComponent, testCase);
        mouseClick(findChild(menu, "session.restart"));
        fake.busy = true;
        keyClick(Qt.Key_Tab);
        verify(findChild(menu, "sessionCancel").activeFocus);
        keyClick(Qt.Key_Return);
        compare(menu.pendingId, "");
        compare(fake.calls.length, 0);
        fake.busy = false;
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        compare(menu.pendingId, "session.restart");
        keyClick(Qt.Key_Escape);
        compare(escapes, 0);
        verify(findChild(menu, "session.restart").visualFocus);
        keyClick(Qt.Key_Escape);
        compare(escapes, 1);
    }
    function test_confirmation_preserves_input_modality_and_safe_default_data() {
        return [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].map(key => ({
                    tag: String(key),
                    key: key
                }));
    }
    function test_confirmation_preserves_input_modality_and_safe_default(data) {
        const menu = createTemporaryObject(menuComponent, testCase);
        const restart = findChild(menu, "session.restart");
        const cancel = findChild(menu, "sessionCancel");
        const confirm = findChild(menu, "sessionConfirm");
        mouseClick(restart);
        verify(cancel.activeFocus);
        verify(!cancel.visualFocus, "Mouse opening must not manufacture keyboard focus chrome");
        verify(waitForRendering(menu));
        mouseClick(cancel);
        verify(restart.activeFocus);
        verify(!restart.visualFocus);
        // Keyboard activation after pointer navigation changes modality on the same row.
        keyClick(data.key);
        compare(menu.pendingId, "session.restart");
        verify(cancel.visualFocus);
        keyClick(Qt.Key_Up);
        verify(confirm.visualFocus);
        keyClick(Qt.Key_Down);
        verify(cancel.visualFocus);
        keyClick(Qt.Key_End);
        verify(confirm.visualFocus);
        keyClick(Qt.Key_Tab);
        verify(cancel.visualFocus);
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(confirm.visualFocus);
        keyClick(Qt.Key_Home);
        verify(cancel.visualFocus);
        keyClick(Qt.Key_Space);
        compare(menu.pendingId, "");
        verify(restart.visualFocus);
        compare(fake.calls.length, 0);
        keyClick(Qt.Key_Enter);
        verify(cancel.visualFocus);
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Space);
        compare(fake.calls.length, 1);
        compare(fake.calls[0].id, "session.restart");
        verify(fake.calls[0].confirmed);
    }
    function test_destructive_confirm_data() {
        return ["logout", "restart", "shutdown"].map(id => ({
                    tag: id,
                    id: "session." + id
                }));
    }
    function test_held_and_repeated_activation_never_transfers_to_confirmation() {
        const menu = createTemporaryObject(menuComponent, testCase);
        const restart = findChild(menu, "session.restart");
        for (const key of [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space]) {
            restart.forceActiveFocus(Qt.TabFocusReason);
            keyClick(key);
            compare(menu.pendingId, "session.restart");
            verify(findChild(menu, "sessionCancel").activeFocus);
            findChild(menu, "sessionConfirm").forceActiveFocus(Qt.TabFocusReason);
            const repeat = {
                key: key,
                isAutoRepeat: true,
                accepted: false
            };
            menu.buttonKey(repeat);
            verify(repeat.accepted);
            compare(fake.calls.length, 0);
            keyClick(Qt.Key_Escape);
            verify(restart.activeFocus);
        }
        restart.forceActiveFocus(Qt.TabFocusReason);
        keyPress(Qt.Key_Space);
        compare(menu.pendingId, "");
        keyRelease(Qt.Key_Space);
        compare(menu.pendingId, "session.restart");
        verify(findChild(menu, "sessionCancel").activeFocus);
        compare(fake.calls.length, 0);
    }
    function test_confirmation_heading_data() {
        return ["logout", "restart", "shutdown", "long"].map(id => ({
                    tag: id,
                    id: id === "long" ? "session.restart" : "session." + id,
                    long: id === "long"
                }));
    }
    function test_confirmation_heading(data) {
        const menu = createTemporaryObject(menuComponent, testCase, {
            width: Style.popupWidth - 2 * Style.sessionOuterInset
        });
        const header = findChild(menu, "sessionHeader");
        verify(!header.visible);
        const row = fake.rows.find(row => row.id === data.id);
        menu.choose(row, Qt.TabFocusReason);
        if (data.long)
            menu.confirmation = "Close all applications and restart the computer after saving your work in every open application?";
        verify(waitForRendering(menu));
        compare(header.text, menu.confirmation);
        compare(header.Accessible.name, menu.confirmation);
        compare(header.font.pixelSize, Style.popupTitleSize);
        verify(header.font.bold);
        compare(header.wrapMode, Text.Wrap);
        if (data.long)
            verify(header.lineCount > 1);
        else
            compare(header.lineCount, 1);
        const cancel = findChild(menu, "sessionCancel");
        const confirm = findChild(menu, "sessionConfirm");
        verify(cancel.visualFocus);
        compare(cancel.mapToItem(menu, 0, 0).y - header.mapToItem(menu, 0, header.height).y, 8);
        compare(cancel.y, 0, "No separate prompt above Cancel");
        compare(cancel.width, 156);
        compare(confirm.width, 156);
        compare(cancel.height, 44);
        compare(confirm.height, 44);
        compare(confirm.x - cancel.x - cancel.width, 8);
        compare(confirm.text, row.text);
        keyClick(Qt.Key_Escape);
        verify(!header.visible);
        verify(findChild(menu, data.id).visualFocus);
        compare(fake.calls.length, 0);
    }
    function test_destructive_confirm(data) {
        const menu = createTemporaryObject(menuComponent, testCase);
        mouseClick(findChild(menu, data.id));
        compare(fake.calls.length, 0);
        const confirm = findChild(menu, "sessionConfirm");
        confirm.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(fake.calls.length, 1);
        compare(fake.calls[0].id, data.id);
        verify(fake.calls[0].confirmed);
    }
    function test_direct_actions_keyboard_and_busy() {
        const menu = createTemporaryObject(menuComponent, testCase);
        menu.reset();
        keyClick(Qt.Key_Return);
        compare(fake.calls.length, 0);
        for (const id of ["lock", "suspend"]) {
            const row = findChild(menu, "session." + id);
            row.forceActiveFocus(Qt.TabFocusReason);
            for (const key of [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter])
                keyClick(key);
        }
        compare(fake.calls.map(call => call.id), ["session.lock", "session.lock", "session.lock", "session.suspend", "session.suspend", "session.suspend"]);
        compare(Catalogue.prepare("session.suspend", fake.context, false).execution.argv, ["systemctl", "suspend"]);
        fake.busy = true;
        mouseClick(findChild(menu, "session.lock"));
        compare(fake.calls.length, 6);
    }
    function test_availability_rechecked_at_confirmation() {
        const menu = createTemporaryObject(menuComponent, testCase);
        mouseClick(findChild(menu, "session.shutdown"));
        const previous = fake.context;
        fake.context = {};
        mouseClick(findChild(menu, "sessionConfirm"));
        compare(fake.calls.length, 0);
        verify(!findChild(menu, "session.lock").enabled);
        fake.context = previous;
    }
}
