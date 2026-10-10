import QtQuick
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style

TestCase {
    id: testCase
    name: "ContentEntrance"
    when: windowShown
    visible: true
    width: 400
    height: 300

    Component {
        id: taskFactory
        Item {
            id: task
            width: 200
            height: 100
            property string taskKey: "overview"
            property string status: "Ready"
            property alias motion: entrance
            property alias content: content
            Shared.ContentEntrance {
                id: entrance
                active: task.visible && task.enabled
                revision: task.taskKey
            }
            Text {
                id: content
                text: task.taskKey + ": " + task.status
                opacity: entrance.amount
            }
        }
    }
    Component {
        id: frameFactory
        Shared.PanelPopupFrame {
            width: 328
            height: 200
            contentComponent: Component {
                Item {
                    implicitHeight: 100
                    property string contentTransitionDirection: "replace"
                    property string contentTransitionKey: "overview"
                }
            }
        }
    }
    function test_frame_reads_direction_before_revision_and_translates_loader() {
        const frame = createTemporaryObject(frameFactory, testCase);
        verify(waitForRendering(frame));
        const motion = findChild(frame, "taskEntrance");
        frame.menu.contentTransitionDirection = "deeper";
        frame.menu.contentTransitionKey = "details";
        compare(motion.offsetX, 4);
        compare(frame.loadedContent.parent.transform[0].x, 4);
        const layout = frame.loadedContent.parent.x;
        tryCompare(motion, "amount", 1);
        compare(frame.loadedContent.parent.transform[0].x, 0);
        compare(frame.loadedContent.parent.x, layout);
        frame.menu.contentTransitionDirection = "back";
        frame.menu.contentTransitionKey = "overview";
        compare(motion.offsetX, -4);
    }

    function test_replacement_is_immediate_with_separate_120ms_incoming_paint() {
        const task = createTemporaryObject(taskFactory, testCase);
        verify(waitForRendering(task));
        compare(task.motion.amount, 1);
        compare(Style.contentMotionDuration, 120);
        compare(Style.popupMotionDuration, 100);
        compare(task.motion.offsetX, 0);
        const geometry = [task.width, task.height, task.content.x, task.content.y];
        task.taskKey = "confirmation";
        compare(task.content.text, "confirmation: Ready");
        compare(task.content.opacity, 0);
        wait(30);
        compare(task.motion.offsetX, 0);
        // OutCubic at one quarter is 0.578125; tolerate one scheduled frame.
        verify(task.motion.amount > 0.2 && task.motion.amount < 0.85);
        task.taskKey = "credentials";
        compare(task.content.text, "credentials: Ready");
        compare(task.content.opacity, 0);
        tryCompare(task.motion, "amount", 1);
        verify(!task.motion.running);
        compare([task.width, task.height, task.content.x, task.content.y], geometry);
        task.status = "Observed update";
        compare(task.content.text, "credentials: Observed update");
        compare(task.motion.amount, 1);
        verify(!task.motion.running);
    }

    function test_depth_direction_snapshot_mirror_settle_and_reduced_motion_data() {
        return [
            {
                tag: "deeper",
                direction: "deeper",
                mirrored: false,
                offset: 4
            },
            {
                tag: "back",
                direction: "back",
                mirrored: false,
                offset: -4
            },
            {
                tag: "deeper-rtl",
                direction: "deeper",
                mirrored: true,
                offset: -4
            },
            {
                tag: "back-rtl",
                direction: "back",
                mirrored: true,
                offset: 4
            }
        ];
    }
    function test_depth_direction_snapshot_mirror_settle_and_reduced_motion(data) {
        const task = createTemporaryObject(taskFactory, testCase);
        verify(waitForRendering(task));
        task.motion.LayoutMirroring.enabled = data.mirrored;
        task.motion.direction = data.direction;
        task.taskKey = "details";
        compare(task.motion.amount, 0);
        compare(task.motion.offsetX, data.offset);
        task.motion.direction = "replace";
        compare(task.motion.offsetX, data.offset);
        wait(30);
        verify(task.motion.amount > 0 && task.motion.amount < 1);
        verify(Math.abs(task.motion.offsetX) > 0 && Math.abs(task.motion.offsetX) < 4);
        tryCompare(task.motion, "amount", 1, 150);
        compare(task.motion.offsetX, 0);
        task.motion.direction = data.direction;
        task.taskKey = "more";
        compare(task.motion.offsetX, data.offset);
        task.motion.animationsEnabled = false;
        compare(task.motion.offsetX, 0);
        compare(task.motion.amount, 1);
        task.taskKey = "overview";
        compare(task.motion.offsetX, 0);
        task.motion.animationsEnabled = true;
        task.taskKey = "another";
        compare(task.motion.offsetX, data.offset);
        task.motion.settle();
        compare(task.motion.offsetX, 0);
    }

    function test_inactive_disabled_and_optout_cancel_without_delayed_revival_data() {
        return [
            {
                tag: "hidden",
                property: "visible"
            },
            {
                tag: "disabled",
                property: "enabled"
            },
            {
                tag: "optout",
                property: "animationsEnabled"
            }
        ];
    }
    function test_inactive_disabled_and_optout_cancel_without_delayed_revival(data) {
        const task = createTemporaryObject(taskFactory, testCase);
        const target = data.property === "animationsEnabled" ? task.motion : task;
        task.taskKey = "confirmation";
        tryVerify(() => task.motion.amount > 0 && task.motion.amount < 1);
        target[data.property] = false;
        compare(task.motion.amount, 1);
        verify(!task.motion.running);
        task.taskKey = "overview";
        compare(task.motion.amount, 1);
        target[data.property] = true;
        wait(150);
        compare(task.motion.amount, 1);
        verify(!task.motion.running);
        task.taskKey = "new task";
        compare(task.motion.amount, 0);
        task.motion.settle();
        compare(task.motion.amount, 1);
        verify(!task.motion.running);
    }
}
