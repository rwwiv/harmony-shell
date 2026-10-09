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

    function test_replacement_is_immediate_with_separate_120ms_incoming_paint() {
        const task = createTemporaryObject(taskFactory, testCase);
        verify(waitForRendering(task));
        compare(task.motion.amount, 1);
        compare(Style.contentMotionDuration, 120);
        compare(Style.popupMotionDuration, 100);
        const geometry = [task.width, task.height, task.content.x, task.content.y];
        task.taskKey = "confirmation";
        compare(task.content.text, "confirmation: Ready");
        compare(task.content.opacity, 0);
        wait(30);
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
