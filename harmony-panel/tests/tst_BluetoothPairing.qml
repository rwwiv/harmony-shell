pragma ComponentBehavior: Bound
import QtQuick
import QtTest

TestCase {
    id: suite
    name: "BluetoothPairing"
    when: windowShown
    visible: true
    width: 760
    height: 1000
    property var fixture
    property var panel
    property var backend
    property var actions
    property var row
    property var prompt
    Component {
        id: fixtureComponent
        BluetoothPanelFixture {}
    }
    function init() {
        fixture = createTemporaryObject(fixtureComponent, suite);
        verify(fixture !== null);
        panel = fixture.panel;
        backend = fixture.backend;
        panel.reset();
        actions = panel.actions;
        actions.showAvailable = true;
        backend.ack();
        wait(20);
        actions.request("pair", "/device/nearby", null);
        row = findChild(panel, "wirelessCard-/device/nearby");
        verify(row !== null);
        prompt = row.credentialPrompt;
    }
    function cleanup() {
        panel.closed();
    }
    function present(kind = "RequestPinCode", id = "first", code = "") {
        backend.prompt = Object.assign({}, backend.promptFor(kind, id), {
            code: code
        });
        row.settleCredential();
        tryVerify(() => prompt.showing);
        wait(20);
    }
    function finish(code, message = "Pair failed") {
        backend.errorCode = code;
        backend.errorText = message;
        backend.prompt = null;
        backend.pending = false;
        backend.busy = false;
        row.settleCredential();
    }
    function submitPin() {
        present();
        prompt.field.text = "private PIN";
        verify(prompt.submit());
        compare(backend.lastResponse, "private PIN");
        compare(backend.responses, 1);
        backend.codeSent = true;
    }
    function rejectPin() {
        submitPin();
        finish("AuthenticationFailed");
        verify(prompt.showing);
        compare(prompt.field.selectedText, "private PIN");
        verify(!prompt.field.readOnly);
    }
    function test_variants_data() {
        return [
            {
                tag: "pin",
                kind: "RequestPinCode",
                variant: "pin",
                field: true
            },
            {
                tag: "passkey",
                kind: "RequestPasskey",
                variant: "passkey",
                field: true
            },
            {
                tag: "confirm",
                kind: "RequestConfirmation",
                variant: "confirm-code",
                field: false
            },
            {
                tag: "display-pin",
                kind: "DisplayPinCode",
                variant: "display",
                field: false
            },
            {
                tag: "display-key",
                kind: "DisplayPasskey",
                variant: "display",
                field: false
            }
        ];
    }
    function test_variants(data) {
        present(data.kind, "first", "42");
        compare(prompt.variant, data.variant);
        compare(prompt.hasField, data.field);
        compare(prompt.field.echoMode, TextInput.Password);
        verify(!row.bluetoothPrimary.visible);
        compare(row.Accessible.name, "Travel keyboard");
        verify(row.Accessible.description.includes("Pairing:"));
        compare(actions.credentialOwner, row);
        verify(actions.hasCredential);
        if (data.field)
            verify(prompt.field.activeFocus);
        else
            verify(prompt.cancelCommand.activeFocus);
        compare(prompt.commitCommand.visible, data.variant !== "display");
        if (data.variant === "confirm-code") {
            compare(prompt.shownCode, "000042");
            compare(findChild(prompt, "credentialCode").Accessible.name, "Code: 0 0 0 0 4 2");
        }
    }
    function test_pin_and_passkey_validate_only_on_commit() {
        present();
        verify(prompt.commitCommand.enabled);
        compare(prompt.validationText, "");
        verify(!prompt.submit());
        compare(prompt.validationText, "Enter the PIN.");
        compare(backend.responses, 0);
        prompt.field.text = "😀".repeat(16);
        verify(prompt.field.acceptableInput);
        prompt.field.insert(0, "a");
        compare(prompt.field.text, "😀".repeat(16));
        verify(prompt.submit());
        compare(backend.lastResponse, "😀".repeat(16));
        verify(prompt.field.readOnly);
    }
    function test_passkey_string_response_clears_and_leaves() {
        present("RequestPasskey");
        verify(!prompt.submit());
        compare(prompt.validationText, "Enter the code.");
        prompt.field.insert(0, "letter");
        compare(prompt.field.text, "");
        prompt.field.text = "000042";
        prompt.field.insert(0, "7");
        compare(prompt.field.text, "000042");
        verify(prompt.submit());
        compare(backend.lastResponse, "42");
        compare(typeof backend.lastResponse, "string");
        compare(prompt.field.text, "");
        verify(!prompt.showing);
        verify(!actions.hasCredential);
        compare(backend.responses, 1);
        verify(!prompt.submit());
        compare(backend.responses, 1);
    }
    function test_pin_remains_read_only_and_refuses_second_commit() {
        submitPin();
        row.settleCredential();
        verify(prompt.showing);
        compare(prompt.field.text, "private PIN");
        verify(prompt.field.readOnly);
        verify(prompt.cancelCommand.enabled);
        verify(!prompt.submit());
        compare(backend.responses, 1);
        verify(actions.inventoryFrozen);
        verify(!row.bluetoothPrimary.visible);
    }
    function test_failure_codes_are_row_owned_data() {
        const copies = {
            AuthenticationFailed: "Could not pair. Try again.",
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
            Other: "Could not pair. Try again.",
            Cancelled: ""
        };
        return Object.keys(copies).map(code => ({
                    tag: code,
                    code: code,
                    copy: copies[code]
                }));
    }
    function test_failure_codes_are_row_owned(data) {
        finish(data.code);
        compare(row.failureText, data.copy);
        const line = findChild(row, "wirelessMetadata-/device/nearby");
        compare(line.text, data.copy);
        compare(backend.responses, 0);
    }
    function test_passkey_failure_uses_code_copy_without_retaining_secret() {
        present("RequestPasskey");
        prompt.field.text = "123456";
        verify(prompt.submit());
        backend.codeSent = true;
        finish("AuthenticationFailed");
        compare(row.failureText, "Could not pair. Check the code.");
        compare(prompt.field.text, "");
        verify(!prompt.showing);
    }
    function test_pair_confirmation_clears_pin_before_connect_and_holds_partial_failure() {
        submitPin();
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(e => e.path === "/device/nearby" ? Object.assign({}, e, {
                    saved: true
                }) : e)
        });
        backend.phase = "connecting";
        row.settleCredential();
        compare(prompt.field.text, "");
        verify(!prompt.showing);
        verify(row.bluetoothPrimary.visible);
        compare(actions.runningVerb, "Connecting");
        finish("ConnectionAttemptFailed");
        compare(row.failureText, "Paired. Could not connect.");
        compare(row.primaryText, "Connect");
        verify(actions.partialEntries.some(e => e.path === "/device/nearby"));
        verify(actions.showAvailable);
        actions.leaveDiscovery();
        compare(actions.partialEntries.length, 0);
    }
    function test_retained_failed_pin_blocks_peer_and_refresh_before_new_press() {
        rejectPin();
        const calls = backend.calls.length;
        actions.request("scan", actions.adapterPath, null);
        actions.request("pair", "/device/keyboard", null);
        compare(backend.calls.length, calls);
        verify(!actions.actionable);
        verify(actions.operationMarked);
        const refresh = findChild(panel, "bluetoothRefresh");
        verify(refresh.Accessible.description.includes("Pairing"));
        refresh.clicked();
        compare(backend.calls.length, calls);
        verify(actions.handleEscape());
        verify(actions.showAvailable);
        verify(actions.handleEscape());
        verify(actions.overview);
    }
    function test_credential_paths_never_log_the_draft() {
        const methods = ["log", "info", "warn", "error", "debug"];
        const originals = methods.map(method => console[method]);
        let leaked = false;
        try {
            for (const method of methods)
                console[method] = function () {
                    leaked = leaked || Array.from(arguments).some(value => String(value).includes("private PIN"));
                };
            rejectPin();
            verify(prompt.submit());
            backend.prompt = backend.promptFor("RequestPinCode", "retry");
            row.settleCredential();
            prompt.cancel();
        } finally {
            for (let i = 0; i < methods.length; ++i)
                console[methods[i]] = originals[i];
        }
        verify(!leaked);
    }
    function test_authentication_failure_retry_answers_only_after_explicit_press() {
        rejectPin();
        const oldRequest = backend.requestId;
        const presentationRequest = prompt.requestId;
        const presentationId = prompt.promptId;
        compare(backend.responses, 1);
        verify(prompt.submit());
        compare(backend.requestId, oldRequest + 1);
        compare(backend.calls[backend.calls.length - 1].action, "pair");
        compare(prompt.requestId, presentationRequest);
        compare(prompt.promptId, presentationId);
        compare(prompt.field.text, "private PIN");
        compare(backend.responses, 1);
        backend.prompt = backend.promptFor("RequestPinCode", "retry");
        row.settleCredential();
        compare(backend.responses, 2);
        compare(backend.lastResponse, "private PIN");
        compare(prompt.field.text, "private PIN");
        verify(prompt.field.readOnly);
        backend.codeSent = true;
        finish("AuthenticationFailed");
        compare(prompt.field.selectedText, "private PIN");
        compare(row.failureText, "Could not pair. Check the PIN.");
        verify(prompt.submit());
        backend.prompt = backend.promptFor("RequestPinCode", "retry-again");
        row.settleCredential();
        compare(backend.responses, 3);
        compare(backend.lastResponse, "private PIN");
    }
    function test_retry_rejects_changed_tuple_data() {
        return ["method", "lease", "request", "target", "adapter"].map(part => ({
                    tag: part,
                    part: part
                }));
    }
    function test_retry_rejects_changed_tuple(data) {
        rejectPin();
        verify(prompt.submit());
        let candidate = backend.promptFor("RequestPinCode", "retry");
        if (data.part === "method")
            candidate.kind = "RequestPasskey";
        else if (data.part === "lease")
            candidate.lease = "foreign";
        else if (data.part === "request")
            candidate.requestId--;
        else if (data.part === "target")
            actions.operationTarget = "/device/keyboard";
        else
            actions.adapterPath = "/adapter/other";
        backend.prompt = candidate;
        row.settleCredential();
        compare(backend.responses, 1);
        compare(prompt.field.text, "");
        verify(!prompt.showing);
    }
    function test_unrelated_identity_change_clears_even_submitted_pin() {
        submitPin();
        backend.prompt = backend.promptFor("RequestPinCode", "unexpected");
        row.settleCredential();
        compare(prompt.field.text, "");
        verify(prompt.showing);
        compare(prompt.promptId, "unexpected");
        compare(backend.responses, 1);
    }
    function test_same_id_display_update_does_not_replay_entrance() {
        present("DisplayPasskey", "display", "123456");
        panel.animationsEnabled = true;
        prompt.entrance.settle();
        backend.prompt = Object.assign({}, backend.prompt, {
            entered: 3,
            code: "123456"
        });
        row.settleCredential();
        compare(prompt.entrance.amount, 1);
        compare(prompt.code, "123456");
        compare(backend.responses, 0);
        verify(!prompt.submit());
    }
    function test_display_keyboard_copy_is_device_specific() {
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.map(e => e.path === "/device/nearby" ? Object.assign({}, e, {
                    icon: "input-keyboard"
                }) : e)
        });
        present("DisplayPinCode", "display", "abcd");
        compare(prompt.displayText, "Type this code on the keyboard, then press Enter.");
        compare(prompt.shownCode, "abcd");
    }
    function test_cancel_and_escape_are_silent_and_keep_controller_ready_data() {
        return ["cancel", "escape", "submitted"].map(mode => ({
                    tag: mode,
                    mode: mode
                }));
    }
    function test_cancel_and_escape_are_silent_and_keep_controller_ready(data) {
        if (data.mode === "submitted")
            submitPin();
        else
            present("RequestConfirmation");
        const before = backend.cancels;
        if (data.mode === "escape")
            verify(actions.handleEscape());
        else
            verify(prompt.cancel());
        compare(backend.cancels, before + 1);
        compare(prompt.field.text, "");
        verify(!prompt.showing);
        verify(backend.ready);
        compare(row.failureText, "");
        tryVerify(() => row.activeFocus);
    }
    function test_lifetime_cleanup_data() {
        return ["back", "close", "lease", "freshness", "controller", "power", "adapter", "request", "success"].map(reason => ({
                    tag: reason,
                    reason: reason
                }));
    }
    function test_lifetime_cleanup(data) {
        submitPin();
        let cleared = false;
        prompt.field.textChanged.connect(() => {
            if (!prompt.field.text.length)
                cleared = true;
        });
        if (data.reason === "back")
            actions.leaveDiscovery();
        else if (data.reason === "close")
            panel.closed();
        else if (data.reason === "lease")
            backend.lease = "foreign";
        else if (data.reason === "freshness")
            backend.ready = false;
        else if (data.reason === "controller")
            panel.controller = null;
        else if (data.reason === "power")
            backend.snapshot = Object.assign({}, backend.snapshot, {
                adapters: backend.snapshot.adapters.map(a => Object.assign({}, a, {
                        powered: false,
                        powerState: "off"
                    }))
            });
        else if (data.reason === "adapter")
            actions.adapterPath = "/adapter/other";
        else if (data.reason === "request") {
            backend.requestId++;
            row.settleCredential();
        } else
            finish("", "");
        tryVerify(() => cleared);
        compare(backend.responses, 1);
        tryVerify(() => !actions.credentialOwner);
    }
    function test_rescan_departure_keeps_request_prompt_and_draft() {
        present();
        prompt.field.text = "kept";
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: backend.snapshot.entries.filter(e => e.path !== "/device/nearby")
        });
        wait(20);
        row.settleCredential();
        verify(prompt.showing);
        compare(prompt.field.text, "kept");
        verify(actions.inventoryFrozen);
        verify(prompt.submit());
        compare(backend.lastResponse, "kept");
    }
    function test_withdrawal_keeps_inert_gap_until_pointer_leaves() {
        present();
        const inventory = findChild(panel, "bluetoothInventory");
        mouseMove(inventory, inventory.width / 2, inventory.height / 2);
        tryVerify(() => actions.pointerInInventory);
        const height = prompt.height;
        backend.prompt = null;
        row.settleCredential();
        verify(!prompt.showing);
        compare(prompt.departureHeight, height);
        compare(prompt.field.text, "");
        verify(!prompt.submit());
        mouseClick(row, row.width / 2, 5);
        compare(prompt.departureHeight, height);
        mouseMove(suite, suite.width - 1, suite.height - 1);
        tryCompare(prompt, "departureHeight", 0);
    }
    function test_agent_withdrawal_after_pin_response_keeps_gap_and_returns_focus() {
        submitPin();
        const inventory = findChild(panel, "bluetoothInventory");
        mouseMove(inventory, inventory.width / 2, inventory.height / 2);
        tryVerify(() => actions.pointerInInventory);
        row.settleCredential();
        verify(prompt.showing, "A response acknowledgement is not a withdrawal");
        compare(prompt.field.text, "private PIN");
        verify(backend.busy);
        const height = prompt.height;
        const cancels = backend.cancels;
        backend.promptWithdrawal++;
        tryVerify(() => !prompt.showing);
        compare(prompt.field.text, "");
        compare(prompt.departureHeight, height);
        compare(backend.responses, 1);
        compare(backend.cancels, cancels);
        verify(row.activeFocus);
        mouseClick(row, row.width / 2, 5);
        compare(prompt.departureHeight, height);
        mouseMove(suite, suite.width - 1, suite.height - 1);
        tryCompare(prompt, "departureHeight", 0);
    }
    function test_passkey_departure_keeps_drawn_validation_gap() {
        present("RequestPasskey");
        verify(!prompt.submit());
        wait(20);
        const inventory = findChild(panel, "bluetoothInventory");
        mouseMove(inventory, inventory.width / 2, inventory.height / 2);
        tryVerify(() => actions.pointerInInventory);
        const height = prompt.height;
        prompt.field.text = "123456";
        verify(prompt.submit());
        compare(prompt.departureHeight, height);
        compare(prompt.field.text, "");
        compare(backend.lastResponse, "123456");
        verify(!prompt.showing);
        mouseClick(row, row.width / 2, 5);
        compare(prompt.departureHeight, height);
        compare(backend.responses, 1);
        mouseMove(suite, suite.width - 1, suite.height - 1);
        tryCompare(prompt, "departureHeight", 0);
    }
    function test_empty_commit_reveal_reserves_validation_room() {
        actions.maximumInventoryHeight = 180;
        present();
        const inventory = findChild(panel, "bluetoothInventory");
        verify(prompt.validationRoom > 0);
        const before = prompt.commitCommand.mapToItem(inventory, 0, prompt.commitCommand.height).y;
        verify(before <= inventory.height + 1);
        verify(!prompt.submit());
        wait(30);
        const bottom = prompt.commitCommand.mapToItem(inventory, 0, prompt.commitCommand.height).y;
        verify(bottom <= inventory.height + 1, "Command bottom " + bottom + ", viewport " + inventory.height + ", scroll " + inventory.contentY + ", content " + inventory.contentHeight);
        compare(backend.responses, 0);
    }
}
