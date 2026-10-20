import QtQuick
import QtTest
import ".." as Panel

TestCase {
    id: test
    name: "NotificationShellContext"
    Component {
        id: factory
        Panel.NotificationShellContext {
            leaseMs: 40
        }
    }

    function value(changes = {}) {
        return JSON.stringify(Object.assign({
            epoch: "service",
            token: "shell",
            serial: 1,
            hosts: [
                {
                    screenName: "DP-1",
                    popupVisible: true,
                    reservedHeight: 38,
                    edgeOffset: 12
                }
            ],
            captureActive: true,
            exclusiveActive: true,
            popupOwner: true
        }, changes));
    }
    function test_valid_context_is_atomic_and_older_or_wrong_epoch_cannot_replace_it() {
        const context = createTemporaryObject(factory, test);
        verify(context.update(value(), "service"));
        compare(context.hosts[0].screenName, "DP-1");
        verify(context.captureActive);
        verify(!context.update(value({
            serial: 0,
            captureActive: false
        }), "service"));
        verify(!context.update(value({
            epoch: "old",
            captureActive: false
        }), "service"));
        verify(context.captureActive);
        verify(context.update(value({
            serial: 2,
            captureActive: false
        }), "service"));
        verify(!context.captureActive);
    }
    function test_bad_context_is_rejected_without_partial_mutation() {
        const context = createTemporaryObject(factory, test);
        verify(context.update(value(), "service"));
        for (const text of ["not JSON", "x".repeat(16385), value({
                captureActive: "true"
            }), value({
                hosts: [
                    {
                        screenName: "DP-1",
                        popupVisible: true,
                        reservedHeight: -1,
                        edgeOffset: 12
                    }
                ]
            }), value({
                hosts: Array(65).fill({})
            })])
            verify(!context.update(text, "service"));
        compare(context.hosts.length, 1);
        verify(context.captureActive);
    }
    function test_shell_disappearance_expires_popup_facts_without_releasing_capture() {
        const context = createTemporaryObject(factory, test);
        verify(context.update(value(), "service"));
        tryCompare(context, "token", "", 500);
        verify(context.captureActive);
        compare(context.hosts.length, 0);
        verify(!context.exclusiveActive);
        verify(!context.popupOwner);
        verify(context.update(value({
            captureActive: false
        }), "service"));
        verify(!context.captureActive);
    }
    function test_restart_is_suppressed_until_inactive_capture_is_confirmed() {
        const context = createTemporaryObject(factory, test);
        verify(context.captureActive);
        verify(context.update(value({
            captureActive: false
        }), "service"));
        tryCompare(context, "token", "", 500);
        verify(!context.captureActive);
    }
    function test_delayed_retired_owner_cannot_clear_new_owners_capture_hold() {
        const context = createTemporaryObject(factory, test);
        verify(context.update(value({token: "old", captureActive: false}), "service"));
        verify(context.update(value({token: "new", captureActive: true}), "service"));
        verify(!context.update(value({token: "old", serial: 2, captureActive: false}), "service"));
        verify(context.captureActive);
        compare(context.token, "new");
    }
    function test_expiry_does_not_forget_the_last_owners_serial() {
        const context = createTemporaryObject(factory, test);
        verify(context.update(value({serial: 2}), "service"));
        tryCompare(context, "token", "", 500);
        verify(!context.update(value({serial: 1, captureActive: false}), "service"));
        verify(context.captureActive);
        verify(context.update(value({serial: 3, captureActive: false}), "service"));
        verify(!context.captureActive);
    }
}
