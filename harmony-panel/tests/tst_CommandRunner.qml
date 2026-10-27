import QtQuick
import QtTest

TestCase {
    id: suite
    name: "CommandRunner"
    property string source
    Component {
        id: finishedSpyComponent
        SignalSpy {
            signalName: "finished"
        }
    }

    function read(path) {
        const request = new XMLHttpRequest();
        request.open("GET", Qt.resolvedUrl(path), false);
        request.send();
        verify(request.responseText.length > 0, path);
        return request.responseText;
    }
    function initTestCase() {
        // Keep the production handlers, substituting only native I/O boundaries.
        source = read("../CommandRunner.qml").replace(/^import Quickshell.*\n/gm, "").replace("Scope {", "Item {").replace("onRunningChanged:", "onRunningObserved:").replace(/console.error\(/g, "logError(").replace("id: root", `id: root
            property alias testProcess: process
            property var diagnostics: []
            function logError(...fields) { diagnostics = diagnostics.concat([{level: "error", fields: fields}]); }
            component SplitParser: QtObject { signal read(string line) }
            component Process: QtObject {
                property var command: []
                property bool running: false
                property QtObject stderr
                property QtObject stdout
                signal started()
                signal exited(int exitCode, int exitStatus)
                signal runningObserved()
            }`);
    }
    function runner() {
        const item = Qt.createQmlObject(source, suite, Qt.resolvedUrl("CommandRunnerFixture.qml"));
        verify(item !== null);
        return item;
    }
    function completionSpy(item) {
        const spy = createTemporaryObject(finishedSpyComponent, suite, {
            target: item
        });
        verify(spy.valid);
        return spy;
    }
    function test_failed_start_has_typed_kind_without_an_exit_and_next_run_clears_it() {
        const item = runner();
        const spy = completionSpy(item);
        const outcomes = [];
        item.finished.connect(success => outcomes.push({
                success: success,
                attempted: item.attempted,
                failure: item.failure,
                errorText: item.errorText,
                diagnostics: item.diagnostics.length
            }));
        item.run(["fixture-command"]);
        compare(spy.count, 0);
        compare(item.testProcess.command, ["timeout", "--kill-after=1s", "10s", "fixture-command"]);
        // N47: drive observations explicitly, not the fake property's notify.
        // [native-v0.3.1: Io/quickshell-io.qmltypes:141-146; src/io/process.cpp:268-297; owner check outstanding]
        item.testProcess.running = false;
        item.testProcess.runningObserved();
        compare(item.failure, "start");
        compare(item.errorText, "Could not start panel action.");
        compare(spy.count, 1);
        compare(spy.signalArguments[0].length, 1);
        compare(spy.signalArguments[0][0], false);
        compare(outcomes, [
            {
                success: false,
                attempted: false,
                failure: "start",
                errorText: "Could not start panel action.",
                diagnostics: 1
            }
        ]);
        item.testProcess.runningObserved();
        compare(spy.count, 1);
        compare(item.diagnostics, [
            {
                level: "error",
                fields: ["harmony-panel: action failed to start:", "panel action"]
            }
        ]);
        item.run(["fixture-next"]);
        compare(item.failure, "");
        compare(item.errorText, "");
        verify(item.attempted);
        item.destroy();
    }
    function test_failed_exit_and_crash_have_exit_kind_and_success_stays_clear_data() {
        return [
            {
                tag: "exit",
                code: 7,
                status: 0
            },
            {
                tag: "crash",
                code: 0,
                status: 1
            }
        ];
    }
    function test_failed_exit_and_crash_have_exit_kind_and_success_stays_clear(data) {
        const item = runner();
        const spy = completionSpy(item);
        const outcomes = [];
        item.finished.connect(success => outcomes.push({
                success: success,
                attempted: item.attempted,
                failure: item.failure,
                errorText: item.errorText,
                diagnostics: item.diagnostics.length
            }));
        item.run(["fixture-command"]);
        item.testProcess.started();
        item.testProcess.runningObserved();
        compare(spy.count, 0, "A started helper has not completed");
        item.testProcess.running = false;
        item.testProcess.exited(data.code, data.status);
        item.testProcess.runningObserved();
        compare(item.failure, "exit");
        compare(item.errorText, "Could not complete panel action.");
        compare(spy.count, 1);
        compare(spy.signalArguments[0].length, 1);
        compare(spy.signalArguments[0][0], false);
        compare(outcomes[0], {
            success: false,
            attempted: false,
            failure: "exit",
            errorText: "Could not complete panel action.",
            diagnostics: 1
        });
        compare(item.diagnostics, [
            {
                level: "error",
                fields: ["harmony-panel: action failed:", "panel action", data.code, data.status]
            }
        ]);
        item.run(["fixture-success"]);
        compare(item.failure, "");
        compare(item.errorText, "");
        item.testProcess.started();
        item.testProcess.runningObserved();
        compare(spy.count, 1);
        item.testProcess.running = false;
        item.testProcess.exited(0, 0);
        item.testProcess.runningObserved();
        compare(item.failure, "");
        compare(item.errorText, "");
        compare(spy.count, 2);
        compare(spy.signalArguments[1].length, 1);
        compare(spy.signalArguments[1][0], true);
        compare(outcomes[1], {
            success: true,
            attempted: false,
            failure: "",
            errorText: "",
            diagnostics: 1
        });
        item.destroy();
    }
    function test_busy_run_refuses_without_replacing_the_running_command() {
        const item = runner();
        const spy = completionSpy(item);
        item.run(["fixture-first"]);
        item.run(["fixture-second"]);
        compare(item.testProcess.command[3], "fixture-first");
        compare(item.errorText, "That action is already running.");
        compare(item.failure, "");
        compare(spy.count, 0, "Refusing a second request must not finish the first");
        item.destroy();
    }
    function test_bluetooth_kind_plumbing_covers_both_existing_routes() {
        const instance = read("../PanelInstance.qml");
        compare((instance.match(/failure: root\.services\.bluetoothActions\.failure/g) || []).length, 2);
        const button = read("../BluetoothButton.qml");
        verify(button.includes('property string failure: ""'));
        verify(button.includes("failure: root.failure"));
    }
}
