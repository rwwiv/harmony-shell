pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../PanelStyle.js" as Style

Item {
    id: fixture
    width: 400
    height: 600
    TextInput {
        id: outside
        y: 500
        width: 200
        height: 30
    }
    Component {
        id: promptComponent
        PopupCredentialPrompt {
            width: 328
            animationsEnabled: false
            returnFocus: outside
        }
    }
    Component {
        id: spyComponent
        SignalSpy {
            signalName: "responseRequested"
        }
    }
    Component {
        id: scrollComponent
        Flickable {
            id: cappedView
            width: 328
            height: 240
            contentHeight: column.height + scrollPrompt.validationRoom
            clip: true
            property alias prompt: scrollPrompt
            property PopupEdgeFade edgeFade: PopupEdgeFade {
                view: cappedView
            }
            Column {
                id: column
                width: parent.width
                Item {
                    width: 1
                    height: 200
                }
                PopupCredentialPrompt {
                    id: scrollPrompt
                    width: 328
                    animationsEnabled: false
                    onRevealRequested: bottom => cappedView.contentY = Math.max(0, y + bottom - cappedView.height)
                }
            }
        }
    }
    Component {
        id: departureComponent
        Column {
            width: 328
            property alias prompt: gapPrompt
            property alias peer: peer
            PopupCredentialPrompt {
                id: gapPrompt
                width: 328
                pointerInFreezeZone: true
                animationsEnabled: false
            }
            MouseArea {
                id: peer
                property int presses: 0
                width: 328
                height: 180
                onClicked: presses++
            }
        }
    }
    TestCase {
        name: "PopupCredentialPrompt"
        when: windowShown
        function make(properties) {
            return createTemporaryObject(promptComponent, fixture, properties || {});
        }
        function spy(prompt) {
            return createTemporaryObject(spyComponent, fixture, {
                target: prompt
            });
        }
        function test_first_frame_field_roles_and_reserved_verb_width() {
            const p = make();
            verify(p.field.activeFocus);
            compare(p.field.height, 44);
            compare(p.field.leftPadding, 12);
            compare(p.field.font.pixelSize, Style.contentSize);
            compare(p.field.echoMode, TextInput.Password);
            verify(p.field.inputMethodHints & Qt.ImhSensitiveData);
            compare(p.field.placeholderText, "");
            verify(p.commitCommand.enabled);
            const width = p.commitCommand.width;
            p.field.text = "abcdefgh";
            verify(p.submit());
            compare(p.commitCommand.width, width);
            verify(p.field.readOnly);
            compare(p.field.opacity, 1);
            compare(p.departureHeight, 0);
            verify(!p.cancel());
        }
        function test_validation_only_on_commit_data() {
            return [
                {
                    tag: "empty",
                    value: "",
                    error: "Enter the password."
                },
                {
                    tag: "seven",
                    value: "1234567",
                    error: "Use 8 to 63 characters."
                },
                {
                    tag: "sixty-four",
                    value: "x".repeat(64),
                    error: "Use 8 to 63 characters."
                },
                {
                    tag: "utf8",
                    value: "界".repeat(5),
                    error: ""
                }
            ];
        }
        function test_validation_only_on_commit(data) {
            const p = make();
            const s = spy(p);
            p.field.text = data.value;
            compare(p.errorText, "");
            verify(p.commitCommand.enabled);
            p.submit();
            compare(p.errorText, data.error);
            compare(s.count, data.error ? 0 : 1);
            if (data.error)
                verify(p.field.activeFocus);
        }
        function test_fresh_commit_once_failure_selects_and_retry_sends_only_on_press() {
            const p = make();
            const s = spy(p);
            p.field.text = "private-fixture-value";
            p.handleFieldKey({
                key: Qt.Key_Return,
                isAutoRepeat: true
            });
            compare(s.count, 0);
            keyClick(Qt.Key_Return);
            keyClick(Qt.Key_Return);
            compare(s.count, 1);
            p.failed("Could not join.");
            verify(p.field.activeFocus);
            compare(p.field.selectedText, p.field.text);
            compare(s.count, 1);
            keyClick(Qt.Key_Return);
            compare(s.count, 2);
            verify(s.signalArguments[1][1]);
            outside.forceActiveFocus();
            p.failed("Try again.");
            verify(outside.activeFocus);
            compare(p.field.selectedText, p.field.text);
        }
        function test_lifetime_clears_data() {
            return ["success", "cancel", "escape", "back", "closed", "lease", "requestId", "target", "promptId", "controllerReady", "contextCurrent", "withdraw"].map(action => ({
                        tag: action,
                        action: action
                    }));
        }
        function test_lifetime_clears(data) {
            const p = make();
            p.field.text = "private-fixture-value";
            if (["lease", "target", "promptId"].includes(data.action))
                p[data.action] = "changed";
            else if (data.action === "requestId")
                p.requestId = 2;
            else if (["controllerReady", "contextCurrent"].includes(data.action))
                p[data.action] = false;
            else if (data.action === "escape")
                keyClick(Qt.Key_Escape);
            else
                p[data.action]();
            compare(p.field.text, "");
            verify(!p.active);
            if (data.action === "withdraw")
                verify(outside.activeFocus);
        }
        function test_variants_initial_focus_and_masking_data() {
            return ["pin", "passkey", "confirm-code", "display"].map(variant => ({
                        tag: variant,
                        variant: variant
                    }));
        }
        function test_variants_initial_focus_and_masking(data) {
            const p = make({
                variant: data.variant,
                code: "12"
            });
            compare(p.commitCommand.text, "Pair");
            if (p.hasField) {
                verify(p.field.activeFocus);
                compare(p.field.echoMode, TextInput.Password);
                verify(p.field.inputMethodHints & Qt.ImhSensitiveData);
            } else {
                verify(p.cancelCommand.activeFocus);
            }
            if (data.variant === "display") {
                verify(!p.commitCommand.visible);
                compare(p.focusGroup.members.length, 1);
            }
            if (data.variant === "confirm-code") {
                compare(p.shownCode, "000012");
                const s = spy(p);
                verify(p.submit());
                compare(s.signalArguments[0][0], true);
            }
        }
        function test_pin_and_passkey_reject_input_beyond_backend_contract() {
            const pin = make({
                variant: "pin"
            });
            for (let i = 0; i < 17; i++)
                keyClick(Qt.Key_A);
            compare(pin.field.text.length, 16);
            pin.field.cursorPosition = 0;
            keyClick(Qt.Key_B);
            compare(pin.field.text, "a".repeat(16));
            pin.field.insert(0, "overflow");
            compare(pin.field.text, "a".repeat(16));
            verify(pin.submit());
            verify(pin.active && pin.field.readOnly);
            verify(pin.cancel());
            const key = make({
                variant: "passkey",
                pointerInFreezeZone: true
            });
            keyClick(Qt.Key_A);
            compare(key.field.text, "");
            for (let i = 0; i < 7; i++)
                keyClick(Qt.Key_1);
            compare(key.field.text, "111111");
            const height = key.height;
            const s = spy(key);
            verify(key.submit());
            compare(s.signalArguments[0][0], 111111);
            compare(key.field.text, "");
            compare(key.height, height);
            verify(!key.contentItem.visible && !key.contentItem.enabled);
            key.pointerInFreezeZone = false;
            compare(key.height, 0);
        }
        function test_cancel_departure_keeps_validation_height_and_double_click_hits_nothing() {
            const p = make({
                pointerInFreezeZone: true
            });
            p.field.text = "short";
            p.submit();
            const height = p.height;
            const s = spy(p);
            const x = p.cancelCommand.mapToItem(fixture, 5, 5).x;
            const y = p.cancelCommand.mapToItem(fixture, 5, 5).y;
            mouseClick(fixture, x, y);
            compare(p.height, height);
            compare(p.field.text, "");
            mouseClick(fixture, x, y);
            compare(s.count, 0);
            verify(!p.active && !p.contentItem.enabled);
            p.pointerInFreezeZone = false;
            compare(p.height, 0);
        }
        function test_validation_room_keeps_caret_and_pair_inside_capped_region() {
            const view = createTemporaryObject(scrollComponent, fixture);
            const p = view.prompt;
            tryVerify(() => view.contentY > 0);
            const y = p.field.mapToItem(view, 0, 0).y;
            const scroll = view.contentY;
            p.submit();
            compare(p.field.mapToItem(view, 0, 0).y, y);
            compare(view.contentY, scroll);
            verify(p.commitCommand.mapToItem(view, 0, p.commitCommand.height).y <= view.height);
        }
        function test_departure_does_not_move_real_peer_under_second_click() {
            const group = createTemporaryObject(departureComponent, fixture);
            const p = group.prompt;
            p.submit();
            group.forceLayout();
            const peerY = group.peer.y;
            const point = p.cancelCommand.mapToItem(fixture, 5, 5);
            mouseClick(fixture, point.x, point.y);
            group.forceLayout();
            compare(group.peer.y, peerY);
            mouseClick(fixture, point.x, point.y);
            compare(group.peer.presses, 0);
            p.pointerInFreezeZone = false;
            group.forceLayout();
            compare(group.peer.y, 0);
        }
        function test_pair_arrows_enter_on_verb_and_draft_clears_on_destruction() {
            const p = make();
            p.field.text = "private-fixture-value";
            keyClick(Qt.Key_Tab);
            verify(p.commitCommand.activeFocus);
            keyClick(Qt.Key_Left);
            verify(p.cancelCommand.activeFocus);
            keyClick(Qt.Key_Right);
            verify(p.commitCommand.activeFocus);
            let cleared = false;
            p.cleared.connect(() => cleared = p.field.text === "");
            p.destroy();
            wait(0);
            verify(cleared);
        }
        function test_reopen_resets_pair_entry_and_nul_never_dispatches() {
            const p = make();
            p.cancelCommand.forceActiveFocus(Qt.TabFocusReason);
            p.cancel();
            p.open();
            verify(p.field.activeFocus, "Reopened field must own focus: " + [p.active, p.showing, p.contentItem.visible, p.field.visible, p.field.enabled, p.field.focus].join(","));
            compare(p.focusGroup.currentIndex, 1);
            verify(p.commitCommand.activeFocusOnTab);
            verify(!p.cancelCommand.activeFocusOnTab);
            keyClick(Qt.Key_Tab);
            verify(p.commitCommand.activeFocus);
            const s = spy(p);
            p.field.text = "abcdefgh\u0000";
            verify(!p.submit());
            compare(s.count, 0);
            const pin = make({
                variant: "pin"
            });
            pin.field.text = "😀".repeat(16);
            verify(pin.field.acceptableInput);
            pin.field.insert(0, "a");
            compare(pin.field.text, "😀".repeat(16));
            verify(pin.submit());
            pin.failed("Try again.");
            pin.field.text = "a\u0000";
            verify(!pin.submit());
        }
        function test_progressive_verb_waits_and_never_dims() {
            const p = make();
            p.field.text = "private-fixture-value";
            const width = p.commitCommand.width;
            p.submit();
            compare(p.commitCommand.label.text, "Join");
            wait(150);
            compare(p.commitCommand.label.text, "Join");
            tryCompare(p.commitCommand.label, "text", "Joining…");
            compare(p.commitCommand.width, width);
            compare(p.commitCommand.label.color, p.commitCommand.textColor);
            compare(p.commitCommand.opacity, 1);
        }
    }
}
