import QtQuick
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style

TestCase {
    name: "PopupPending"

    Component {
        id: pendingComponent

        Shared.PopupPending {}
    }

    SignalSpy {
        id: markSpy

        signalName: "markedChanged"
    }

    function makePending(properties) {
        const helper = createTemporaryObject(pendingComponent, null, properties || {});
        verify(helper !== null);
        markSpy.target = helper;
        markSpy.clear();
        return helper;
    }

    function test_short_request_never_marks() {
        const helper = makePending();
        helper.pending = true;
        wait(80);
        helper.pending = false;
        wait(Style.pendingDelay);
        verify(!helper.marked);
        compare(markSpy.count, 0);
    }

    function test_long_request_marks_once_and_settles_on_frame_data() {
        return [
            {
                tag: "motion",
                animationsEnabled: true
            },
            {
                tag: "static",
                animationsEnabled: false
            }
        ];
    }

    function test_long_request_marks_once_and_settles_on_frame(data) {
        const helper = makePending({
            animationsEnabled: data.animationsEnabled
        });
        compare(Style.pendingDelay, 200);
        helper.pending = true;
        wait(150);
        verify(!helper.marked);
        tryCompare(helper, "marked", true, 100);
        wait(400);
        compare(markSpy.count, 1);
        helper.pending = false;
        verify(!helper.marked);
        compare(markSpy.count, 2);
    }

    function test_queued_request_counts_from_dispatch() {
        const helper = makePending({
            inFlight: false
        });
        helper.pending = true;
        wait(300);
        verify(!helper.marked);
        helper.inFlight = true;
        wait(150);
        verify(!helper.marked);
        tryCompare(helper, "marked", true, 100);
        helper.pending = false;
        verify(!helper.marked);
    }

    function test_new_dispatch_restarts_delay() {
        const helper = makePending({
            inFlight: false
        });
        helper.pending = true;
        helper.inFlight = true;
        wait(100);
        helper.inFlight = false;
        wait(150);
        helper.inFlight = true;
        wait(150);
        verify(!helper.marked);
        tryCompare(helper, "marked", true, 100);
    }
}
