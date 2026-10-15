"""Private-fake class B controller/IPC checks; the surface case is owner-only class C."""

from contextlib import contextmanager
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest

PANEL = Path(__file__).parents[1]


class SessionNativeTests(unittest.TestCase):
    def test_centered_surface_stays_unmapped_in_fixture(self):
        runtime = os.environ.get("XDG_RUNTIME_DIR")
        display = os.environ.get("WAYLAND_DISPLAY")
        if not runtime or not display:
            self.skipTest("Requires Wayland for hidden PanelWindow backend")
        with tempfile.TemporaryDirectory(prefix="session-surface-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            env = self.prepare(root)
            env |= {"QT_QPA_PLATFORM": "wayland", "WAYLAND_DISPLAY": str(Path(runtime) / display)}
            (root / "runtime" / "hypr").symlink_to(Path(runtime) / "hypr")
            for name in ["SessionSurface.qml", "SessionFrame.qml", "SessionMenu.qml", "SessionActionRow.qml", "CustomIcon.qml"]:
                (root / name).symlink_to(PANEL / name)
            (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import "." as Panel
Scope {
    id: root
    Panel.PopupCoordinator { id: coordinator }
    QtObject {
        id: fake
        property bool busy: false
        property bool surfaceOpen: false
        property string errorText: ""
        property var rows: [
            {id: "session.restart", text: "Restart", available: true, confirmation: "Restart?"},
            {id: "session.lock", text: "Lock", available: true, confirmation: ""}
        ]
        property int refreshes: 0
        property int calls: 0
        property bool accept: true
        signal actionFinished(bool success)
        function refresh() { refreshes++; errorText = ""; }
        function dismiss() { errorText = ""; }
        function activate() {
            calls++;
            if (!accept) {
                errorText = "Restart could not be completed.";
                return false;
            }
            busy = true;
            return true;
        }
    }
    Panel.SessionSurface { id: surface; controller: fake; coordinator: coordinator; presentationEnabled: false }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children || []) {
            const found = find(child, name);
            if (found) return found;
        }
        return null;
    }
    Timer {
        interval: 100; running: true
        onTriggered: {
            surface.open(Quickshell.screens[0]);
            if (!surface.shown || surface.window.visible || fake.refreshes !== 1)
                throw new Error("Surface readiness or hidden gate failed");
            const frame = surface.window.contentItem.children.find(item => item.objectName === "sessionFrame");
            if (Math.abs(frame.x + frame.width / 2 - surface.window.width / 2) > 1 ||
                Math.abs(frame.y + frame.height / 2 - surface.window.height / 2) > 1)
                throw new Error("Session frame not centered");
            surface.close();
            if (surface.shown) throw new Error("Close failed");
            const menu = frame.menu;
            surface.open(Quickshell.screens[0]);
            menu.choose(fake.rows[0]);
            root.find(menu, "sessionCancel").clicked();
            if (!surface.shown || menu.pendingId || fake.calls !== 0)
                throw new Error("Cancel must retain host without activation");
            menu.choose(fake.rows[0]);
            fake.accept = false;
            root.find(menu, "sessionConfirm").clicked();
            if (!surface.shown || menu.pendingId || fake.calls !== 1 ||
                fake.errorText !== "Restart could not be completed.")
                throw new Error("Rejected confirmation must retain host and error");
            fake.accept = true;
            menu.choose(fake.rows[0]);
            root.find(menu, "sessionConfirm").clicked();
            if (surface.shown || surface.window.visible || !fake.busy || fake.calls !== 2)
                throw new Error("Accepted confirmation must close before completion");
            fake.busy = false;
            surface.open(Quickshell.screens[0]);
            menu.choose(fake.rows[1]);
            if (!surface.shown || !fake.busy || fake.calls !== 3)
                throw new Error("Direct action must wait for completion");
            fake.actionFinished(false);
            if (!surface.shown) throw new Error("Failed direct action must retain host");
            fake.actionFinished(true);
            if (surface.shown || surface.window.visible) throw new Error("Successful direct action must close host");
            console.log("SESSION_SURFACE_OK"); Qt.quit();
        }
    }
}
''')
            try:
                result = subprocess.run(["quickshell", "--path", directory], env=env, capture_output=True, text=True, timeout=5)
            except subprocess.TimeoutExpired as exc:
                self.fail(str(exc.stdout) + str(exc.stderr))
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("SESSION_SURFACE_OK", result.stdout + result.stderr)
            self.assertNotIn("TypeError", result.stdout + result.stderr)

    def prepare(self, root):
        for name in ["SessionState.qml", "Session.js", "SessionRouting.qml", "PopupCoordinator.qml", "BarVisibility.qml", "components"]:
            (root / name).symlink_to(PANEL / name)
        runtime = root / "runtime"
        runtime.mkdir(mode=0o700)
        bin_dir = root / "bin"
        bin_dir.mkdir()
        notify = bin_dir / "notify-send"
        notify.write_text('#!/bin/sh\nprintf "%s\\n" "$@" > "' + str(root / "notice") + '"\n')
        notify.chmod(0o755)
        return os.environ | {"QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(runtime),
                             "PATH": str(bin_dir) + os.pathsep + os.environ["PATH"],
                             "XDG_CACHE_HOME": str(root / "cache"), "XDG_STATE_HOME": str(root / "state")}

    def test_controller_rejects_unconfirmed_and_serializes_fake_actions(self):
        with tempfile.TemporaryDirectory(prefix="session-native-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            env = self.prepare(root)
            (root / "session_menu.py").write_text('''import json,pathlib,sys,time
if sys.argv[1] == "probe":
    raise RuntimeError("Opening must not probe")
else:
    with pathlib.Path(__file__).with_name("calls").open("a") as file:
        file.write(sys.argv[2]+"\\n")
    time.sleep(.1)
    print("fake launch failure",file=sys.stderr,flush=True)
    sys.exit(7)
''')
            (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import "." as Panel
Scope {
    id: root
    property int step: 0
    Panel.SessionState { id: state; surfaceOpen: true }
    Component.onCompleted: state.refresh()
    Timer {
        interval: 20; repeat: true; running: true
        onTriggered: {
            if (root.step === 0 && state.rows.every(row => row.available)) {
                if (state.rows.length !== 5) throw new Error("Expected five session actions");
                if (state.context.commands["launch-screensaver"] !== undefined) throw new Error("Unused screensaver capability");
                if (state.activate("session.screensaver", false)) throw new Error("Removed action allowed");
                if (state.activate("session.logout", false)) throw new Error("No confirmation gate");
                if (state.activate("session.logout", "true")) throw new Error("String confirmation allowed");
                if (state.activate("session.logout", 1)) throw new Error("Numeric confirmation allowed");
                if (state.activate("help.about", true)) throw new Error("Non-session action allowed");
                if (!state.activate("session.logout", true)) throw new Error("Confirmed action rejected");
                if (state.activate("session.lock", false)) throw new Error("Duplicate action allowed");
                root.step = 1;
            } else if (root.step === 1 && !state.busy) {
                if (state.errorText !== "") throw new Error("Confirmed failure must be news, not inline");
                state.refresh();
                root.step = 2;
            } else if (root.step === 2) {
                if (state.errorText !== "") throw new Error("Stale error on reopen");
                console.log("SESSION_NATIVE_OK"); Qt.quit();
            }
        }
    }
}
''')
            try:
                result = subprocess.run(["quickshell", "--path", directory], env=env, capture_output=True, text=True, timeout=8)
            except subprocess.TimeoutExpired as exc:
                self.fail(str(exc.stdout) + str(exc.stderr))
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("SESSION_NATIVE_OK", result.stdout + result.stderr)
            self.assertIn("fake launch failure", result.stdout + result.stderr)
            self.assertEqual((root / "calls").read_text().splitlines(), ['["system-logout"]'])
            self.assertEqual((root / "notice").read_text().splitlines(), ["--app-name=Harmony", "--urgency=normal", "--expire-time=0", "Log out failed", "Log out could not be completed."])

    @contextmanager
    def private_state(self):
        with tempfile.TemporaryDirectory(prefix="session-wiring-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            env = self.prepare(root)
            (root / "session_menu.py").write_text('''import json,pathlib,sys,time
root = pathlib.Path(__file__).parent
assert sys.argv[1] == "run", "Opening must not probe"
outcome = json.loads((root / "outcome.json").read_text())
with (root / "calls").open("a") as file:
    file.write(json.dumps({"argv": json.loads(sys.argv[2]), "feature": sys.argv[3]}) + "\\n")
deadline = time.monotonic() + 3
while outcome.get("hold") and not (root / "release-action").exists():
    if time.monotonic() >= deadline:
        raise RuntimeError("Fake action release deadline")
    time.sleep(.01)
for line in outcome["lines"]:
    print(line, file=sys.stderr, flush=True)
sys.exit(1)
''')
            notify = root / "bin" / "notify-send"
            notify.write_text('''#!/usr/bin/python3
import json,pathlib,sys,time
root = pathlib.Path(__file__).resolve().parents[1]
def record(event):
    with (root / "notices").open("a") as file:
        file.write(json.dumps({"event": event, "argv": sys.argv[1:]}) + "\\n")
record("start")
deadline = time.monotonic() + 3
while (root / "hold-notice").exists() and not (root / "release-notice").exists():
    if time.monotonic() >= deadline:
        raise RuntimeError("Fake notification release deadline")
    time.sleep(.01)
record("end")
if (root / "fail-notice").exists() and sys.argv[-2] == "Lock failed":
    print("fake notification failure", file=sys.stderr, flush=True)
    sys.exit(7)
''')
            notify.chmod(0o755)
            (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import Quickshell.Io
import "." as Panel
Scope {
    id: root
    property bool shown: false
    property int openings: 0
    property int finished: 0
    Panel.SessionState {
        id: state
        surfaceOpen: root.shown
        onActionFinished: success => root.finished++
    }
    IpcHandler {
        target: "fixture"
        function open(): void { state.refresh(); root.shown = true; root.openings++; }
        function dismiss(): void { root.shown = false; state.dismiss(); }
        function quit(): void { Qt.callLater(Qt.quit); }
        function activate(id: string): bool {
            return state.activate(id, ["session.logout", "session.restart", "session.shutdown"].includes(id));
        }
        function snapshot(): string {
            return JSON.stringify({busy: state.busy, error: state.errorText,
                learned: state.unsupportedSleep, omitted: state.omitSleep,
                rows: state.rows.map(row => row.id), shown: root.shown,
                surfaceOpen: state.surfaceOpen, openings: root.openings,
                finished: root.finished, queued: state.notices.length});
        }
    }
}
''')
            process = subprocess.Popen(["quickshell", "--path", directory], env=env,
                                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            fixture = {"root": root}

            def call(method, *args):
                result = subprocess.run(["quickshell", "ipc", "--path", directory, "call", "--", "fixture", method, *args],
                                        env=env, capture_output=True, text=True, timeout=2)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                return result.stdout.strip()

            def wait_for(predicate):
                deadline = time.monotonic() + 5
                while time.monotonic() < deadline:
                    value = predicate()
                    if value:
                        return value
                    time.sleep(.01)
                self.fail("Private Session fixture deadline")

            def records(name):
                path = root / name
                return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []

            def outcome(code, detail="", hold=False, lines=None):
                (root / "outcome.json").write_text(json.dumps({"hold": hold, "lines": lines if lines is not None else [json.dumps({"code": code, "detail": detail})]}))

            def activate(action, code="exit", detail="", hold=False, lines=None):
                before = json.loads(call("snapshot"))["finished"]
                outcome(code, detail, hold, lines)
                self.assertEqual(call("activate", action), "true")
                if hold:
                    return None
                return wait_for(lambda: (value if (value := json.loads(call("snapshot")))["finished"] == before + 1 and not value["busy"] else None))

            fixture.update(call=call, wait_for=wait_for, records=records, activate=activate,
                           snapshot=lambda: json.loads(call("snapshot")))
            try:
                deadline = time.monotonic() + 5
                while time.monotonic() < deadline:
                    ready = subprocess.run(["quickshell", "ipc", "--path", directory, "call", "--", "fixture", "snapshot"],
                                           env=env, capture_output=True, text=True, timeout=2)
                    if ready.returncode == 0:
                        break
                    time.sleep(.02)
                self.assertEqual(ready.returncode, 0, ready.stdout + ready.stderr)
                yield fixture
            finally:
                try:
                    if process.poll() is None:
                        call("quit")
                    output, _ = process.communicate(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()
                    output, _ = process.communicate(timeout=3)
                finally:
                    if process.poll() is None:
                        process.kill()
                        process.communicate(timeout=3)
                fixture["output"] = output
                self.assertEqual(process.returncode, 0, output)
                for diagnostic in ("ReferenceError", "TypeError", "Binding loop", "notification failed to start"):
                    self.assertNotIn(diagnostic, output)

    def test_structured_reasons_and_unstructured_fallback_reach_real_controller(self):
        with self.private_state() as fixture:
            fixture["call"]("open")
            cases = [
                ("session.lock", "command-missing", "system-lock", "Lock isn't available: system-lock not found."),
                ("session.lock", "timeout", "deadline", "Lock timed out."),
                ("session.suspend", "suspend-check-failed", "offline", "Couldn't check whether this computer can sleep."),
                ("session.suspend", "suspend-inhibited", "Editor: unsaved work", "Sleep blocked by Editor: unsaved work."),
                ("session.suspend", "exit", "systemctl exited 1", "Sleep didn't start."),
            ]
            for action, code, detail, expected in cases:
                with self.subTest(code=code):
                    result = fixture["activate"](action, code, detail)
                    self.assertEqual(result["error"], expected)
                    self.assertTrue(result["shown"])
            for lines in (["plain helper failure"], ['{"code": 3, "detail": "invalid"}'], ['{"code":'], ["null"]):
                with self.subTest(lines=lines):
                    result = fixture["activate"]("session.lock", lines=lines)
                    self.assertEqual(result["error"], "Lock could not be completed.")
            self.assertEqual(fixture["records"]("notices"), [])
            self.assertEqual(fixture["records"]("calls")[0], {"argv": ["system-lock"], "feature": ""})
            self.assertEqual(fixture["records"]("calls")[2], {"argv": ["systemctl", "suspend"], "feature": "suspend"})
            fixture["call"]("dismiss")
            self.assertEqual(fixture["snapshot"]()["error"], "")
            fixture["call"]("open")
            self.assertEqual(fixture["snapshot"]()["error"], "")

    def test_unsupported_is_learned_without_regrouping_until_next_open(self):
        with self.private_state() as fixture:
            fixture["call"]("open")
            result = fixture["activate"]("session.suspend", "suspend-unsupported", "no")
            self.assertTrue(result["learned"])
            self.assertFalse(result["omitted"])
            self.assertIn("session.suspend", result["rows"])
            self.assertEqual(result["error"], "Sleep isn't supported on this computer.")
            fixture["call"]("dismiss")
            result = fixture["snapshot"]()
            self.assertEqual(result["error"], "")
            self.assertFalse(result["omitted"])
            fixture["call"]("open")
            result = fixture["snapshot"]()
            self.assertTrue(result["omitted"])
            self.assertNotIn("session.suspend", result["rows"])
            self.assertEqual(result["error"], "")

    def test_blocked_answers_never_learn_or_omit_sleep_on_reopen(self):
        with self.private_state() as fixture:
            fixture["call"]("open")
            for answer in ("inhibited", "inhibitor-blocked", "challenge-inhibitor-blocked"):
                with self.subTest(answer=answer):
                    result = fixture["activate"]("session.suspend", "suspend-blocked", answer)
                    self.assertEqual(result["error"], "Sleep is currently unavailable.")
                    self.assertFalse(result["learned"])
                    self.assertFalse(result["omitted"])
                    fixture["call"]("dismiss")
                    fixture["call"]("open")
                    result = fixture["snapshot"]()
                    self.assertIn("session.suspend", result["rows"])
                    self.assertEqual(result["error"], "")

    def test_closed_direct_failures_notify_without_inline_error_or_reopening(self):
        with self.private_state() as fixture:
            for action, label, code, body in [("session.lock", "Lock", "timeout", "Lock timed out."),
                                             ("session.suspend", "Sleep", "suspend-blocked", "Sleep is currently unavailable.")]:
                with self.subTest(action=action):
                    fixture["call"]("open")
                    fixture["activate"](action, code, hold=True)
                    fixture["wait_for"](lambda: fixture["snapshot"]()["busy"] and len(fixture["records"]("calls")) == fixture["snapshot"]()["openings"])
                    fixture["call"]("dismiss")
                    (fixture["root"] / "release-action").touch()
                    fixture["wait_for"](lambda: not fixture["snapshot"]()["busy"])
                    expected = ["--app-name=Harmony", "--urgency=normal", "--expire-time=0", label + " failed", body]
                    fixture["wait_for"](lambda: any(record == {"event": "end", "argv": expected} for record in fixture["records"]("notices")))
                    result = fixture["snapshot"]()
                    self.assertFalse(result["surfaceOpen"])
                    self.assertFalse(result["shown"])
                    self.assertEqual(result["error"], "")
                    (fixture["root"] / "release-action").unlink()

    def test_confirmed_late_failure_notifies_even_when_reopened(self):
        with self.private_state() as fixture:
            fixture["call"]("open")
            fixture["activate"]("session.restart", "exit", "system-reboot exited 1", hold=True)
            fixture["wait_for"](lambda: len(fixture["records"]("calls")) == 1)
            fixture["call"]("dismiss")
            fixture["call"]("open")
            (fixture["root"] / "release-action").touch()
            fixture["wait_for"](lambda: not fixture["snapshot"]()["busy"])
            expected = ["--app-name=Harmony", "--urgency=normal", "--expire-time=0", "Restart failed", "system-reboot exited 1"]
            fixture["wait_for"](lambda: {"event": "end", "argv": expected} in fixture["records"]("notices"))
            result = fixture["snapshot"]()
            self.assertTrue(result["shown"])
            self.assertEqual(result["openings"], 2)
            self.assertEqual(result["error"], "")
            self.assertEqual(fixture["records"]("calls"), [{"argv": ["system-reboot"], "feature": ""}])

    def test_queued_notices_drain_once_in_order_after_success_and_error(self):
        for fail_first in (False, True):
            with self.subTest(fail_first=fail_first), self.private_state() as fixture:
                (fixture["root"] / "hold-notice").touch()
                if fail_first:
                    (fixture["root"] / "fail-notice").touch()
                fixture["activate"]("session.lock", "timeout")
                fixture["wait_for"](lambda: len(fixture["records"]("notices")) == 1)
                fixture["activate"]("session.suspend", "suspend-blocked")
                fixture["activate"]("session.shutdown", "exit", "system-shutdown exited 1")
                self.assertEqual(fixture["snapshot"]()["queued"], 2)
                self.assertEqual(len(fixture["records"]("notices")), 1)
                (fixture["root"] / "release-notice").touch()
                fixture["wait_for"](lambda: len(fixture["records"]("notices")) == 6)
                expected = [("Lock failed", "Lock timed out."), ("Sleep failed", "Sleep is currently unavailable."),
                            ("Shut down failed", "system-shutdown exited 1")]
                self.assertEqual(fixture["records"]("notices"), [
                    {"event": event, "argv": ["--app-name=Harmony", "--urgency=normal", "--expire-time=0", title, body]}
                    for title, body in expected for event in ("start", "end")])
                fixture["wait_for"](lambda: fixture["snapshot"]()["queued"] == 0)
                self.assertEqual(len(fixture["records"]("calls")), 3)
                self.assertFalse(fixture["snapshot"]()["shown"])
                self.assertEqual(fixture["snapshot"]()["error"], "")
            if fail_first:
                self.assertIn("fake notification failure", fixture["output"])
                self.assertIn("notification exited 7", fixture["output"])
            else:
                self.assertNotIn("notification exited", fixture["output"])

    def test_ipc_ready_toggle_focus_without_showing_bar(self):
        with tempfile.TemporaryDirectory(prefix="session-ipc-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            env = self.prepare(root)
            (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import Quickshell.Io
import "." as Panel
Scope {
    Panel.PopupCoordinator { id: coordinator }
    Panel.BarVisibility { id: visibility; coordinator: coordinator; shown: false }
    Panel.SessionRouting { id: routing; coordinator: coordinator; surface: surface; screens: [firstScreen, secondScreen]; focusedScreen: "second" }
    QtObject {
        id: surface
        property bool shown: false
        property var screen: null
        function open(target) { screen = target; shown = true; }
        function close() { shown = false; }
    }
    QtObject { id: control }
    QtObject { id: firstScreen; property string name: "first" }
    QtObject { id: secondScreen; property string name: "second" }
    QtObject { id: popup; property bool visible: false; readonly property bool opened: visible; function open() { visible = true; } function close() { visible = false; } function cancelMapping() { close(); } }
    QtObject { id: first; property var bar: null; property var popup: popup; property var screen: firstScreen; property var sessionControl: control; property var selectedControl: null }
    QtObject { id: second; property var bar: null; property var popup: popup; property var screen: secondScreen; property var sessionControl: control; property var selectedControl: null }
    Component.onCompleted: { coordinator.registerHost(first); coordinator.registerHost(second); }
    IpcHandler {
        target: "fixture"
        function snapshot(): string { return JSON.stringify({barShown: visibility.shown, visible: surface.shown, second: surface.screen === secondScreen, popupDismissed: coordinator.owner === null}); }
        function remove(): void { routing.screens = []; }
    }
}
''')
            process = subprocess.Popen(["quickshell", "--path", directory], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            try:
                def call(target, method):
                    return subprocess.run(["quickshell", "ipc", "--path", directory, "call", "--", target, method], env=env, capture_output=True, text=True, timeout=2)
                deadline = time.monotonic() + 5
                while time.monotonic() < deadline:
                    ready = call("session", "ready")
                    if ready.returncode == 0:
                        break
                    time.sleep(.05)
                self.assertEqual(ready.stdout.strip(), "true", ready.stderr)
                self.assertEqual(call("session", "toggle").stdout.strip(), "true")
                import json
                self.assertEqual(json.loads(call("fixture", "snapshot").stdout), {"barShown": False, "visible": True, "second": True, "popupDismissed": True})
                call("session", "toggle")
                self.assertFalse(json.loads(call("fixture", "snapshot").stdout)["visible"])
                call("fixture", "remove")
                self.assertEqual(call("session", "ready").stdout.strip(), "false")
                self.assertEqual(call("session", "toggle").stdout.strip(), "false")
            finally:
                process.terminate()
                try:
                    output, _ = process.communicate(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()
                    output, _ = process.communicate(timeout=3)
                self.assertNotIn("ReferenceError", output)
