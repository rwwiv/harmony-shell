pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"
import "../components/PanelStyle.js" as Style
import "../components/ActionCatalogue.js" as Catalogue
import "../Session.js" as Session

TestCase {
    id: testCase
    name: "Session"
    visible: true
    when: windowShown
    width: 400
    height: 600
    property int escapes: 0
    readonly property var platformHints: Qt.styleHints
    Keys.onEscapePressed: escapes++
    QtObject {
        id: fake
        property bool busy: false
        property string errorText: ""
        property var calls: []
        property bool omitSleep: false
        property bool unsupportedSleep: false
        property bool holdRequests: false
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
        readonly property var rows: Catalogue.all().filter(row => row.category === "Session" && (!omitSleep || row.id !== "session.suspend")).map(row => Catalogue.describe(row.id, context))
        function refresh() {
            refreshes++;
            errorText = "";
            omitSleep = unsupportedSleep;
        }
        function fail(id, code, detail) {
            unsupportedSleep = Session.learnUnsupported(unsupportedSleep, id, code);
            errorText = Session.failure(id, code, detail);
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
            busy = holdRequests;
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
        fake.errorText = "";
        fake.omitSleep = false;
        fake.unsupportedSleep = false;
        fake.holdRequests = false;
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
            compare(row.tier, "direct");
            verify(row.background.color.a > 0);
            compare(row.background.border.width, 0);
            compare(row.parent.parent.color, undefined);
            compare(row.width, menu.width);
            compare(row.height, Style.popupCommandHeight);
            compare(row.label.font.pixelSize, Style.primarySize);
            verify(!row.label.font.bold);
            compare(row.label.horizontalAlignment, Text.AlignLeft);
            compare(row.label.mapToItem(row, 0, 0).x, Style.innerInset + 24);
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
        compare(separator.mapToItem(menu, 0, 0).x, 0);
        compare(separator.width, menu.width);
        compare(separator.mapToItem(menu, 0, separator.height / 2).y, (sleep.mapToItem(menu, 0, sleep.height).y + logout.mapToItem(menu, 0, 0).y) / 2);
        compare(separator.color, PopupStyle.popupEdge);
        fuzzyCompare(separator.color.a, 0.1, 0.005);
        compare(sleep.mapToItem(menu, 0, 0).y, Style.popupCommandHeight + Style.compactSpacing);
        compare(logout.mapToItem(menu, 0, 0).y, 121);
        compare(findChild(menu, "session.restart").mapToItem(menu, 0, 0).y, 169);
        compare(shutdown.mapToItem(menu, 0, 0).y, 217);
        compare(separator.mapToItem(menu, 0, 0).y - sleep.mapToItem(menu, 0, sleep.height).y, 16);
        compare(logout.mapToItem(menu, 0, 0).y - separator.mapToItem(menu, 0, separator.height).y, 16);
        compare(shutdown.mapToItem(menu, 0, shutdown.height).y - first.mapToItem(menu, 0, 0).y, 257);
        mouseMove(first, first.width / 2, first.height / 2);
        tryCompare(first, "hovered", true);
        verify(first.background.color.a > 0);
        compare(first.background.border.width, 0);
        verify(findChild(menu, "session.logout").background.color.a > 0);
        verify(!findChild(menu, "session.logout").hovered);
        const listHeight = menu.implicitHeight;
        compare(listHeight, 257);
        mouseClick(findChild(menu, "session.logout"));
        tryVerify(() => menu.implicitHeight < listHeight);
        verify(!separator.visible);
        for (const name of ["sessionCancel", "sessionConfirm"]) {
            const button = findChild(menu, name);
            compare(button.tier, "direct");
            verify(button.background.color.a > 0);
            compare(button.background.border.width, 0);
        }
        keyClick(Qt.Key_Escape);
        tryCompare(menu, "implicitHeight", listHeight);
        verify(separator.visible);
    }
    function test_tab_order_and_busy_block_activation() {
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
        fake.busy = true;
        for (const row of fake.rows) {
            const button = findChild(menu, row.id);
            verify(button.visible);
            verify(button.enabled && button.refusesPresses);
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
        compare(fake.calls[0].confirmed, true);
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
            menu.confirmation = "Restart this computer after saving your work?";
        verify(waitForRendering(menu));
        compare(header.text, menu.confirmation);
        compare(header.Accessible.name, menu.confirmation);
        compare(header.font.pixelSize, Style.popupTitleSize);
        verify(header.font.bold);
        compare(header.wrapMode, Text.Wrap);
        if (data.long)
            compare(header.lineCount, 2);
        else
            compare(header.lineCount, 1);
        const cancel = findChild(menu, "sessionCancel");
        const confirm = findChild(menu, "sessionConfirm");
        verify(cancel.visualFocus);
        compare(cancel.mapToItem(menu, 0, 0).y - header.mapToItem(menu, 0, header.height).y, 8);
        compare(cancel.y, 0, "No separate prompt above Cancel");
        compare(cancel.width, 156);
        compare(confirm.width, 156);
        compare(cancel.height, Style.popupCommandHeight);
        compare(confirm.height, Style.popupCommandHeight);
        compare(confirm.x - cancel.x - cancel.width, 8);
        compare(confirm.text, row.text);
        const verb = confirm.mapToItem(null, Qt.rect(0, 0, confirm.width, confirm.height));
        compare(menu.confirmationTriggers.length, 3);
        for (const trigger of menu.confirmationTriggers)
            verify(verb.y + verb.height <= trigger.y, "verb clears each trigger in scene coordinates");
        verify(!menu.confirmationGuarded);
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
        compare(fake.calls[0].confirmed, true);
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
        verify(findChild(menu, "session.lock").blocked);
        fake.context = previous;
    }

    function test_rest_focus_group_keeps_blocked_peers_and_ignores_cross_axis() {
        const menu = createTemporaryObject(menuComponent, testCase);
        const group = findChild(menu, "sessionFocusGroup");
        compare(group.members, menu.actionButtons());
        verify(group.onlyStop && group.wrap);
        compare(group.axis, "vertical");
        const first = findChild(menu, "session.lock");
        first.forceActiveFocus(Qt.TabFocusReason);
        for (const key of [Qt.Key_Left, Qt.Key_Right]) {
            keyClick(key);
            verify(first.activeFocus);
        }
        const previous = fake.context;
        fake.context = {};
        findChild(menu, "session.lock").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Down);
        const sleep = findChild(menu, "session.suspend");
        verify(sleep.activeFocus && sleep.enabled && sleep.blocked);
        for (const key of [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter])
            keyClick(key);
        mouseClick(sleep);
        compare(fake.calls.length, 0);
        fake.context = previous;
    }

    function test_failure_lines_data() {
        return [
            ["lock", "command-missing", "system-lock", "Lock isn't available: system-lock not found."],
            ["lock", "exit", "system-lock exited 1", "Lock didn't start."],
            ["lock", "timeout", "", "Lock timed out."],
            ["suspend", "suspend-unsupported", "no", "Sleep isn't supported on this computer."],
            ["suspend", "suspend-blocked", "inhibited", "Sleep is currently unavailable."],
            ["suspend", "suspend-check-failed", "offline", "Couldn't check whether this computer can sleep."],
            ["suspend", "suspend-inhibited", "Editor: unsaved work", "Sleep blocked by Editor: unsaved work."],
            ["suspend", "suspend-inhibited", "", "Sleep didn't start."],
            ["suspend", "exit", "systemctl exited 1", "Sleep didn't start."],
            ["suspend", "command-missing", "systemctl", "Sleep didn't start."],
            ["suspend", "timeout", "", "Sleep timed out."],
            ["lock", "", "unstructured", "Lock could not be completed."],
            ["suspend", "", "unstructured", "Sleep could not be completed."],
            ["logout", "exit", "system-logout exited 1", "Log out could not be completed."],
            ["restart", "timeout", "system-reboot exited 124", "Restart could not be completed."],
            ["shutdown", "command-missing", "system-shutdown", "Shut down could not be completed."]
        ].map((row, index) => ({tag: String(index), id: "session." + row[0], code: row[1], detail: row[2], expected: row[3]}));
    }
    function test_failure_lines(data) {
        compare(Session.failure(data.id, data.code, data.detail), data.expected);
    }
    function test_notice_argv_data() {
        return [
            {tag: "lock", label: "Lock", code: "timeout", detail: "", body: "Lock timed out."},
            {tag: "sleep", label: "Sleep", code: "suspend-inhibited", detail: "Editor: unsaved work", body: "Sleep blocked by Editor: unsaved work."},
            {tag: "logout", label: "Log out", code: "exit", detail: "system-logout exited 1", body: "system-logout exited 1"},
            {tag: "literal", label: "Restart", code: "exit", detail: "$(false); 'quoted'", body: "$(false); 'quoted'"},
            {tag: "generic", label: "Shut down", code: "", detail: "", body: "Shut down could not be completed."}
        ];
    }
    function test_notice_argv(data) {
        compare(Session.notice(data.label, data.code, data.detail), ["timeout", "2s", "notify-send", "--app-name=Harmony", "--urgency=normal", "--expire-time=0", data.label + " failed", data.body]);
    }
    function test_failure_placement_and_next_open_presence() {
        const menu = createTemporaryObject(menuComponent, testCase, {width: 320, animationsEnabled: false});
        menu.reset();
        const lockY = findChild(menu, "session.lock").mapToItem(menu, 0, 0).y;
        const restHeight = menu.restHeight;
        fake.fail("session.suspend", "suspend-unsupported", "no");
        const error = findChild(menu, "sessionFailure");
        verify(error.visible);
        tryVerify(() => error.mapToItem(menu, 0, 0).y === restHeight + 8);
        compare(findChild(menu, "session.lock").mapToItem(menu, 0, 0).y, lockY);
        verify(findChild(menu, "session.suspend") !== null);
        menu.reset();
        compare(fake.errorText, "");
        compare(findChild(menu, "session.suspend"), null);
        tryVerify(() => menu.restHeight + 2 * Style.sessionOuterInset === 249);
        fake.unsupportedSleep = false;
        menu.reset();
        for (const code of ["suspend-blocked", "suspend-inhibited", "suspend-check-failed", "exit", "timeout"]) {
            fake.fail("session.suspend", code, "Editor: unsaved work");
            menu.reset();
            compare(fake.errorText, "");
            verify(!fake.unsupportedSleep);
            verify(findChild(menu, "session.suspend") !== null);
        }
        verify(!Session.learnUnsupported(false, "session.lock", "suspend-unsupported"));
        verify(Session.learnUnsupported(true, "session.suspend", "suspend-blocked"));
    }

    function test_pending_data() {
        return ["lock", "suspend"].map(id => ({tag: id, id: "session." + id}));
    }
    function test_pending(data) {
        const menu = createTemporaryObject(menuComponent, testCase, {animationsEnabled: false});
        fake.holdRequests = true;
        const initiator = findChild(menu, data.id);
        const peer = findChild(menu, data.id === "session.lock" ? "session.suspend" : "session.lock");
        const normalFill = initiator.background.color;
        const restHeight = menu.restHeight;
        mouseClick(initiator);
        verify(fake.busy);
        compare(initiator.background.color, normalFill);
        compare(initiator.label.text, data.id === "session.lock" ? "Lock" : "Sleep");
        compare(initiator.Accessible.description, "Pending");
        verify(!peer.blocked && peer.refusesPresses);
        mouseClick(peer);
        peer.forceActiveFocus(Qt.TabFocusReason);
        for (const key of [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter])
            keyClick(key);
        compare(fake.calls.length, 1);
        const verb = data.id === "session.lock" ? "Locking…" : "Going to sleep…";
        tryCompare(initiator.label, "text", verb, Style.pendingDelay * 3);
        verify(peer.blocked && peer.enabled);
        compare(peer.label.color, PopupStyle.disabledText);
        compare(peer.background.color, PopupStyle.buttonColor(false, false, false, false, 1));
        compare(peer.Accessible.description, verb);
        compare(initiator.background.color, normalFill);
        compare(initiator.label.color, PopupStyle.foreground);
        compare(menu.restHeight, restHeight);
        menu.reset();
        compare(initiator.label.text, verb, "reopen retains the delayed pending state");
        verify(peer.blocked);
        fake.busy = false;
        compare(peer.blocked, false);
        compare(initiator.label.text, data.id === "session.lock" ? "Lock" : "Sleep");
        mouseClick(initiator);
        peer.forceActiveFocus(Qt.TabFocusReason);
        keyPress(Qt.Key_Space);
        fake.busy = false;
        keyRelease(Qt.Key_Space);
        compare(fake.calls.length, 2, "a pending peer's refused key press cannot run after settlement");
        wait(Style.pendingDelay + 20);
        verify(!peer.blocked);
        compare(initiator.label.text, data.id === "session.lock" ? "Lock" : "Sleep");
        mouseClick(initiator);
        mousePress(peer);
        fake.busy = false;
        mouseRelease(peer);
        compare(fake.calls.length, 3, "a pending peer's refused pointer press cannot run after settlement");
    }

    function test_omitted_sleep_guard_holds_the_entire_gesture_data() {
        const cases = [];
        for (const name of ["sessionCancel", "sessionConfirm"])
            for (const input of ["pointer", "space"])
                cases.push({tag: name + "-" + input, name: name, input: input});
        return cases;
    }
    function test_omitted_sleep_guard_holds_the_entire_gesture(data) {
        fake.omitSleep = true;
        const menu = createTemporaryObject(menuComponent, testCase, {animationsEnabled: false});
        compare(menu.restHeight, 209);
        menu.choose(fake.rows.find(row => row.id === "session.restart"));
        verify(waitForRendering(menu));
        verify(!menu.confirmationGuarded, "one-line question clears the omitted-Sleep layout");
        menu.cancel();
        const longRow = Object.assign({}, fake.rows.find(row => row.id === "session.restart"), {confirmation: "Restart this computer after saving your work?"});
        menu.choose(longRow);
        verify(waitForRendering(menu));
        compare(findChild(menu, "sessionHeader").lineCount, 2);
        verify(menu.confirmationGuarded);
        const target = findChild(menu, data.name);
        target.forceActiveFocus(Qt.TabFocusReason);
        if (data.input === "pointer") {
            mouseDoubleClickSequence(target, target.width / 2, target.height / 2, Qt.LeftButton, Qt.NoModifier, 1);
            compare(fake.calls.length, 0);
            compare(menu.pendingId, "session.restart");
        }
        if (data.input === "pointer")
            mousePress(target);
        else
            keyPress(Qt.Key_Space);
        wait(platformHints.mouseDoubleClickInterval + 30);
        verify(!menu.confirmationGuarded);
        if (data.input === "pointer")
            mouseRelease(target);
        else
            keyRelease(Qt.Key_Space);
        compare(menu.pendingId, "session.restart", "a guarded press cannot complete after expiry");
        compare(fake.calls.length, 0);
        target.clicked();
        compare(menu.pendingId, "");
        compare(fake.calls.length, data.name === "sessionConfirm" ? 1 : 0);
    }
}
