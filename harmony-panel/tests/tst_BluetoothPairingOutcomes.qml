pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"
import "../components/PanelStyle.js" as Style

TestCase {
    id: suite
    name: "BluetoothPairingOutcomes"
    when: windowShown
    visible: true
    width: 760
    height: 1000
    property var fixture
    property var panel
    property var backend
    property var actions
    Component {
        id: fixtureComponent
        BluetoothPanelFixture {}
    }
    function init() {
        fixture = createTemporaryObject(fixtureComponent, suite);
        panel = fixture.panel;
        backend = fixture.backend;
        actions = panel.actions;
        panel.reset();
        mouseMove(suite, width - 1, height - 1);
        actions.showAvailable = true;
        backend.ack();
        actions.request("pair", "/device/nearby", null);
    }
    function cleanup() {
        panel.closed();
    }
    function nearby() {
        return backend.snapshot.entries.find(item => item.path === "/device/nearby");
    }
    function test_failure_codes_have_exact_subject_owned_copy_data() {
        const words = {
            AuthenticationRejected: "Pairing rejected. Try again.",
            AuthenticationCanceled: "Pairing cancelled. Try again.",
            AuthenticationTimeout: "Pairing timed out. Try again.",
            Deadline: "Pairing timed out. Try again.",
            ConnectionAttemptFailed: "Could not reach it. Try again.",
            InProgress: "Bluetooth is busy. Try again.",
            Busy: "Bluetooth is busy. Try again.",
            NotReady: "Bluetooth isn't ready. Try again.",
            UnknownObject: "Device not found. Try again.",
            Gone: "Device not found. Try again.",
            NoAgent: "Could not ask for the code.",
            AgentUnavailable: "Could not ask for the code.",
            NotAuthorized: "Not allowed by the service.",
            AccessDenied: "Not allowed by the service.",
            Unconfirmed: "Not confirmed. It may still pair.",
            Timeout: "Not confirmed. It may still pair.",
            NoReply: "Not confirmed. It may still pair.",
            ServiceRestarted: "Service restarted. Try again.",
            Cancelled: "",
            UnrecognizedError: "Could not pair. Try again."
        };
        const result = Object.keys(words).map(code => ({
                    tag: code,
                    code: code,
                    text: words[code]
                }));
        result.push({
            tag: "auth-without-code",
            code: "AuthenticationFailed",
            text: "Could not pair. Try again."
        }, {
            tag: "auth-after-pin",
            code: "AuthenticationFailed",
            kind: "pin",
            text: "Could not pair. Check the PIN."
        }, {
            tag: "auth-after-passkey",
            code: "AuthenticationFailed",
            kind: "passkey",
            text: "Could not pair. Check the code."
        }, {
            tag: "connect-phase",
            code: "AuthenticationFailed",
            phase: "connecting",
            text: "Paired. Could not connect."
        });
        return result;
    }
    function test_failure_codes_have_exact_subject_owned_copy(data) {
        backend.errorCode = data.code;
        backend.codeSent = !!data.kind;
        actions.credentialKind = data.kind || "";
        backend.phase = data.phase || "pairing";
        backend.errorText = "Backend prose must not select the displayed sentence";
        backend.ack();
        compare(actions.pairingFailure(nearby()), data.text);
        const line = findChild(panel, "wirelessMetadata-/device/nearby");
        compare(line.text, data.text);
        compare(line.wrapMode, Text.NoWrap);
        if (data.text) {
            compare(line.color, PopupStyle.error);
            verify(!line.truncated, data.text);
        }
        compare(actions.pairingFailure(backend.snapshot.entries[0]), "");
        backend.replyRequestId = backend.requestId - 1;
        compare(actions.pairingFailure(nearby()), "");
        backend.replyRequestId = backend.requestId;
        actions.request("pair", "/device/nearby", null);
        compare(actions.pairingFailure(nearby()), "");
        compare(backend.codeSent, false);
    }
    function test_phase_changes_the_progressive_verb_before_settlement() {
        compare(actions.runningVerb, "Pairing");
        backend.codeSent = true;
        backend.phase = "connecting";
        compare(actions.runningVerb, "Connecting");
        compare(actions.waitingReason, "Waiting: Connecting Travel keyboard");
        compare(backend.busy, true);
    }
    function test_display_instructions_follow_the_method_and_keyboard_type_data() {
        return [
            {
                tag: "pin-without-icon",
                kind: "DisplayPinCode",
                icon: "",
                text: "Type this code on the keyboard, then press Enter."
            },
            {
                tag: "passkey-keyboard",
                kind: "DisplayPasskey",
                icon: "input-keyboard",
                text: "Type this code on the keyboard, then press Enter."
            },
            {
                tag: "passkey-other",
                kind: "DisplayPasskey",
                icon: "phone",
                text: "Enter this code on the device."
            }
        ];
    }
    function test_display_instructions_follow_the_method_and_keyboard_type(data) {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(item => Object.assign({}, item, {
                    icon: data.icon
                }))
        });
        backend.prompt = Object.assign({}, backend.promptFor(data.kind), {
            display: true,
            code: "004219"
        });
        const row = findChild(panel, "wirelessCard-/device/nearby");
        tryVerify(() => row.credentialShowing);
        compare(row.credentialPrompt.displayText, data.text);
        compare(row.credentialPrompt.commitCommand.visible, false);
        compare(findChild(row.credentialPrompt, "credentialCode").Accessible.name, "Code: 0 0 4 2 1 9");
    }
    function test_valid_passkey_departure_at_list_end_keeps_scroll_and_drawn_gap_under_pointer() {
        panel.closed();
        const target = Object.assign({}, nearby(), {
            name: "Zulu keyboard"
        });
        const entries = [];
        for (let i = 0; i < 12; ++i)
            entries.push(Object.assign({}, target, {
                path: "/device/extra-" + i,
                name: "Alpha " + i
            }));
        entries.push(target);
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: entries
        });
        panel.reset();
        actions.showAvailable = true;
        backend.ack();
        actions.request("pair", target.path, null);
        backend.prompt = backend.promptFor("RequestPasskey");
        const row = findChild(panel, "wirelessCard-" + target.path);
        tryVerify(() => row.credentialShowing);
        const prompt = row.credentialPrompt;
        const inventory = findChild(panel, "bluetoothInventory");
        wait(20);
        verify(prompt.validationRoom > 0);
        mouseMove(inventory, inventory.width / 2, inventory.height - 10);
        tryVerify(() => actions.pointerInInventory);
        const offset = inventory.contentY;
        const top = row.mapToItem(inventory, 0, 0).y;
        const height = prompt.height;
        prompt.field.text = "123456";
        verify(prompt.submit());
        wait(20);
        verify(!prompt.showing);
        compare(prompt.departureHeight, height);
        compare(inventory.contentY, offset);
        compare(row.mapToItem(inventory, 0, 0).y, top);
        mouseMove(suite, width - 1, height - 1);
        tryCompare(prompt, "departureHeight", 0);
    }
    function test_restart_outcome_stays_unknown_until_current_then_uses_row_or_heading_data() {
        return [
            {
                tag: "row",
                present: true
            },
            {
                tag: "heading",
                present: false
            }
        ];
    }
    function test_restart_outcome_stays_unknown_until_current_then_uses_row_or_heading(data) {
        const entry = nearby();
        backend.ready = false;
        backend.errorCode = "ServiceRestarted";
        backend.errorText = "Restart outcome";
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: data.present ? [entry] : []
        });
        compare(actions.pairingFailure(entry), "");
        compare(actions.searchStatus, "");
        backend.ready = true;
        if (data.present) {
            compare(actions.pairingFailure(entry), "Service restarted. Try again.");
            compare(actions.searchStatus, "");
        } else
            compare(actions.searchStatus, "Service restarted");
        actions.leaveDiscovery();
        compare(actions.restartTarget, "");
    }
}
