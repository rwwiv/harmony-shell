"""Production controller and IPC with fake helpers/hosts, offscreen only."""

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
            for name in ["SessionSurface.qml", "SessionFrame.qml", "SessionMenu.qml", "SessionIcon.qml", "SessionActionRow.qml"]:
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
        property bool checking: false
        property string errorText: ""
        property var rows: [
            {id: "session.restart", text: "Restart", available: true, confirmation: "Restart?"},
            {id: "session.lock", text: "Lock", available: true, confirmation: ""}
        ]
        property int refreshes: 0
        property int calls: 0
        property bool accept: true
        signal actionFinished(bool success)
        function refresh() { refreshes++; }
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
            const frame = surface.window.contentItem.children[0];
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
        for name in ["SessionState.qml", "SessionRouting.qml", "PopupCoordinator.qml", "BarVisibility.qml", "components"]:
            (root / name).symlink_to(PANEL / name)
        runtime = root / "runtime"
        runtime.mkdir(mode=0o700)
        return os.environ | {"QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(runtime),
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
    Panel.SessionState { id: state }
    Component.onCompleted: state.refresh()
    Timer {
        interval: 20; repeat: true; running: true
        onTriggered: {
            if (root.step === 0 && !state.checking && state.rows.every(row => row.available)) {
                if (state.rows.length !== 5) throw new Error("Expected five session actions");
                if (state.context.commands["launch-screensaver"] !== undefined) throw new Error("Unused screensaver capability");
                if (state.activate("session.screensaver", false)) throw new Error("Removed action allowed");
                if (state.activate("session.logout", false)) throw new Error("No confirmation gate");
                if (state.activate("help.about", true)) throw new Error("Non-session action allowed");
                if (!state.activate("session.logout", true)) throw new Error("Confirmed action rejected");
                if (state.activate("session.lock", false)) throw new Error("Duplicate action allowed");
                root.step = 1;
            } else if (root.step === 1 && !state.busy) {
                if (state.errorText !== "Log out could not be completed.") throw new Error("Missing contextual failure");
                state.refresh();
                root.step = 2;
            } else if (root.step === 2 && !state.checking) {
                if (state.errorText !== "Log out could not be completed.") throw new Error("Error lost on reopen");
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
