import QtQuick
import QtTest
import ".."
import "../Workspaces.js" as Workspaces
import "../components/PanelStyle.js" as Style

TestCase {
    id: testCase
    name: "Workspaces"
    when: windowShown
    visible: true
    width: 800
    height: 100
    Component { id: stripFactory; WorkspaceStrip { animationsEnabled: false } }
    Component { id: surfaceFactory; Rectangle { width: 120; height: 28; color: "#292725" } }
    Component {
        id: monitorFactory
        QtObject {
            property int id: 0
            property string name: "eDP-1"
            property var activeWorkspace: null
        }
    }
    Component {
        id: workspaceFactory
        QtObject {
            property int id: 1
            property string name: "1"
            property var monitor: null
            property bool urgent: false
            property var toplevels: ({values: []})
            property int calls: 0
            function activate() { calls++; }
        }
    }
    function workspace(id, monitor, name) {
        return createTemporaryObject(workspaceFactory, testCase, {id: id, monitor: monitor, name: name || String(id)});
    }
    function test_labels() {
        const labels = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "〇"];
        for (let id = 1; id <= 30; id++) compare(Workspaces.label(id), labels[(id - 1) % 10]);
        for (const id of [-1337, -1, 0, 31, 40, 100, 1.5]) compare(Workspaces.label(id), "余");
    }
    function fixture(mode) {
        const monitor = createTemporaryObject(monitorFactory, testCase);
        const one = workspace(1, monitor);
        const two = workspace(2, monitor);
        const three = workspace(3, monitor);
        monitor.activeWorkspace = one;
        const strip = createTemporaryObject(stripFactory, testCase, {
            workspaces: [one, two, three], monitors: [monitor], screenName: monitor.name,
            animationsEnabled: true, animationMode: mode
        });
        strip.forceLayout();
        wait(100);
        return {strip: strip, monitor: monitor, one: one, two: two, three: three,
            first: findChild(strip, "workspace-1"), last: findChild(strip, "workspace-3"),
            highlight: findChild(strip, "workspaceHighlight")};
    }
    function test_animation_defaults_and_none() {
        compare(Style.workspaceAnimation, "fade");
        compare(Style.workspaceAnimationDuration, 80);
        const f = fixture("none");
        compare(f.strip.animationDuration, 80);
        f.monitor.activeWorkspace = f.three;
        compare(f.last.background.color, f.last.activeFill);
        compare(findChild(f.last, "workspaceLabel").color, "#4a4a4a");
        verify(!f.highlight.visible);
        f.strip.animationMode = "typo";
        compare(f.strip.effectiveAnimationMode, "none");
        f.monitor.activeWorkspace = f.one;
        compare(f.first.background.color, f.first.activeFill);
    }
    function test_initial_target_has_no_entrance() {
        const monitor = createTemporaryObject(monitorFactory, testCase);
        const one = workspace(1, monitor);
        const two = workspace(2, monitor);
        monitor.activeWorkspace = two;
        for (const mode of ["fade", "slide", "none"]) {
            const strip = createTemporaryObject(stripFactory, testCase, {
                workspaces: [one, two], monitors: [monitor], screenName: monitor.name,
                animationsEnabled: true, animationMode: mode
            });
            const button = findChild(strip, "workspace-2");
            const highlight = findChild(strip, "workspaceHighlight");
            if (mode === "slide") {
                verify(highlight.visible);
                compare(highlight.x, button.x);
                compare(highlight.width, button.width);
            } else compare(button.background.color, button.activeFill);
        }
    }
    function test_slide_fill_renders_above_surface() {
        const f = fixture("slide");
        const surface = createTemporaryObject(surfaceFactory, testCase);
        f.strip.parent = surface;
        waitForRendering(surface);
        let image = grabImage(surface);
        verify(image.red(2, 2) > 100, "initial highlight above bar fill");
        verify(image.red(f.last.x + 2, 2) < 100, "inactive slot has no fill");
        f.monitor.activeWorkspace = f.three;
        wait(32);
        image = grabImage(surface);
        verify(image.red(Math.ceil(f.highlight.x) + 2, 2) > 100, "moving fill remains visible");
        wait(120);
        image = grabImage(surface);
        verify(image.red(f.last.x + 2, 2) > 100, "target fill visible");
        verify(image.red(2, 2) < 100, "old slot clears");
    }
    function test_fade_progress_reversal_and_disable() {
        const f = fixture("fade");
        const label = findChild(f.last, "workspaceLabel");
        const start = label.color.r;
        f.monitor.activeWorkspace = f.three;
        wait(32);
        verify(f.last.background.color.a > 0 && f.last.background.color.a < f.last.activeFill.a);
        verify(label.color.r < start && label.color.r > 74 / 255);
        const middle = f.last.background.color.a;
        f.monitor.activeWorkspace = f.one;
        compare(f.last.background.color.a, middle);
        wait(120);
        compare(f.first.background.color, f.first.activeFill);
        f.monitor.activeWorkspace = f.three;
        wait(32);
        f.strip.animationsEnabled = false;
        compare(f.last.background.color, f.last.activeFill);
        compare(f.first.background.color.a, 0);
        f.strip.animationsEnabled = true;
        f.monitor.activeWorkspace = f.one;
        wait(32);
        verify(f.first.background.color.a > 0 && f.first.background.color.a < f.first.activeFill.a);
        f.strip.animationMode = "slide";
        compare(f.first.background.color.a, 0);
        compare(f.highlight.x, f.first.x);
    }
    function test_slide_progress_reversal_stationary_labels_and_modes() {
        const f = fixture("slide");
        verify(f.highlight.visible);
        compare(f.highlight.x, f.first.x);
        compare(f.highlight.width, f.first.width);
        const firstText = findChild(f.first, "workspaceLabel");
        const lastText = findChild(f.last, "workspaceLabel");
        const bounds = [f.strip.width, f.first.x, f.last.x, firstText.x, lastText.x];
        f.monitor.activeWorkspace = f.three;
        wait(32);
        verify(f.highlight.x > f.first.x && f.highlight.x < f.last.x);
        compare([f.strip.width, f.first.x, f.last.x, firstText.x, lastText.x], bounds);
        compare(f.last.background.color.a, 0);
        const middle = f.highlight.x;
        f.monitor.activeWorkspace = f.one;
        compare(f.highlight.x, middle);
        wait(32);
        verify(f.highlight.x < middle && f.highlight.x > 0);
        f.strip.animationsEnabled = false;
        compare(f.highlight.x, 0);
        verify(!f.highlight.visible);
        compare(f.first.background.color, f.first.activeFill);
        f.strip.animationsEnabled = true;
        compare(f.highlight.x, 0);
        f.monitor.activeWorkspace = f.three;
        wait(32);
        verify(f.highlight.x > 0 && f.highlight.x < f.last.x);
        f.strip.animationMode = "fade";
        verify(!f.highlight.visible);
        compare(f.highlight.x, f.last.x);
        compare(f.last.background.color, f.last.activeFill);
        compare(f.one.calls + f.two.calls + f.three.calls, 0);
    }
    function test_zero_duration_settles_in_flight_data() {
        return [{tag: "fade", mode: "fade"}, {tag: "slide", mode: "slide"}];
    }
    function test_zero_duration_settles_in_flight(data) {
        const f = fixture(data.mode);
        f.strip.animationDuration = 500;
        f.monitor.activeWorkspace = f.three;
        wait(32);
        if (data.mode === "slide")
            verify(f.highlight.x > 0 && f.highlight.x < f.last.x);
        else
            verify(f.last.background.color.a > 0 && f.last.background.color.a < f.last.activeFill.a);
        f.strip.animationDuration = 0;
        compare(f.strip.effectiveAnimationMode, "none");
        verify(!f.highlight.visible);
        compare(f.last.background.color, f.last.activeFill);
        compare(f.first.background.color.a, 0);
        compare(findChild(f.last, "workspaceLabel").color, "#4a4a4a");
        compare(f.one.calls + f.two.calls + f.three.calls, 0);
    }
    function test_slide_model_changes_unknown_and_monitor_independence() {
        const f = fixture("slide");
        const other = fixture("slide");
        other.monitor.id = 7;
        other.monitor.name = "DP-1";
        other.strip.screenName = "DP-1";
        f.monitor.activeWorkspace = f.three;
        wait(32);
        compare(other.highlight.x, findChild(other.strip, "workspace-1").x);
        f.strip.workspaces = [f.one, f.two];
        wait(0);
        verify(!f.highlight.visible);
        f.strip.workspaces = [f.three, f.two, f.one];
        f.strip.forceLayout();
        wait(0);
        compare(f.highlight.x, findChild(f.strip, "workspace-3").x);
        const zero = workspace(0, f.monitor);
        f.strip.workspaces = [f.one, f.two, f.three, zero];
        f.strip.forceLayout();
        wait(120);
        compare(f.highlight.x, findChild(f.strip, "workspace-3").x);
        f.three.monitor = other.monitor;
        wait(0);
        verify(!f.highlight.visible);
        f.monitor.activeWorkspace = null;
        f.strip.workspaces = [f.one];
        wait(0);
        verify(!f.highlight.visible);
        f.monitor.activeWorkspace = f.one;
        wait(0);
        compare(f.highlight.x, 0);
        verify(f.highlight.visible);
        compare(f.one.calls + f.two.calls + f.three.calls, 0);
    }
    function test_monitor_lifecycle_selection_and_explicit_activation() {
        const laptop = createTemporaryObject(monitorFactory, testCase);
        const external = createTemporaryObject(monitorFactory, testCase, {id: 7, name: "DP-1"});
        const one = workspace(1, laptop);
        const thirty = workspace(30, laptop);
        const two = workspace(2, external);
        const special = workspace(-99, laptop, "special:scratchpad");
        laptop.activeWorkspace = thirty;
        external.activeWorkspace = two;
        const strip = createTemporaryObject(stripFactory, testCase, {workspaces: [thirty, two, special, one], monitors: [external, laptop], screenName: "eDP-1"});
        strip.activationRequested.connect(workspace => workspace.activate());
        const otherStrip = createTemporaryObject(stripFactory, testCase, {
            workspaces: [one, two, thirty], monitors: [laptop, external], screenName: "DP-1", y: 40
        });
        verify(findChild(otherStrip, "workspace-2").current);
        tryCompare(strip, "width", 62);
        compare(strip.visibleWorkspaces.map(w => w.id), [1, 30]);
        const first = findChild(strip, "workspace-1");
        const last = findChild(strip, "workspace-30");
        verify(last.current && !first.current);
        verify(first.empty);
        verify(findChild(first, "workspaceShadow").visible);
        verify(!findChild(last, "workspaceShadow").visible);
        const bounds = [strip.width, first.width, last.x];
        laptop.activeWorkspace = one;
        verify(first.current && !last.current);
        verify(findChild(otherStrip, "workspace-2").current);
        compare([strip.width, first.width, last.x], bounds);
        one.toplevels = {values: [{}]};
        verify(!first.empty);
        one.urgent = true;
        verify(first.urgent);
        compare(one.calls + thirty.calls + two.calls, 0);
        mouseClick(first);
        compare(one.calls, 1);
        first.forceActiveFocus();
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Return);
        compare(one.calls, 3);
        strip.screenName = "DP-1";
        compare(strip.visibleWorkspaces.map(w => w.id), [2]);
        verify(findChild(strip, "workspace-2").current);
        // IDs do not imply ownership: moving ID 30 follows the monitor object.
        thirty.monitor = external;
        compare(strip.visibleWorkspaces.map(w => w.id), [2, 30]);
        const created = workspace(31, external);
        strip.workspaces = [one, two, thirty, created];
        compare(strip.visibleWorkspaces.map(w => w.id), [2, 30, 31]);
        compare(findChild(strip, "workspace-31").label, "余");
        strip.workspaces = [one, thirty];
        compare(strip.visibleWorkspaces.map(w => w.id), [30]);
        strip.screenName = "unknown";
        compare(strip.visibleWorkspaces.length, 0);
        strip.screenName = "DP-1";
        strip.monitors = [];
        compare(strip.visibleWorkspaces.length, 0);
        compare(one.calls, 3);
        compare(two.calls + thirty.calls + created.calls, 0);
    }
}
