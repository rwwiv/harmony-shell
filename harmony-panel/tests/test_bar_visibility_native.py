"""Exercise production IPC against hidden hosts, never mapping or grabbing input."""

import json
import os
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

SOURCE = """
import QtQuick
import Quickshell
import Quickshell.Io
import "." as Panel
import "components/PanelStyle.js" as Style
Scope {
    id: root
    readonly property var popupCoordinator: coordinator
    property string identity: String(Date.now()) + Math.random()
    property int closes: 0
    property bool closedBeforeHide: false
    Panel.PopupCoordinator { id: coordinator }
    Panel.BarVisibility { id: visibility; coordinator: root.popupCoordinator }
    QtObject {
        id: fakeServices
        property bool primaryPanel: true
        readonly property var settings: ({snapshot: {panel: {studyLayout: true, edgeInset: 12, launcherButton: false}}})
    }
    Component { id: empty; Item { width: 100; height: 28 } }
    Variants {
        model: [0, 1]
        delegate: Panel.PanelInstance {
            required property var modelData
            services: fakeServices
            coordinator: root.popupCoordinator
            screen: Quickshell.screens[0]
            presentationVisible: visibility.shown
            // Independent safety gate: even IPC show cannot map this fixture.
            bar.visible: false
            contentComponent: empty
            leftContentComponent: empty
        }
    }
    QtObject {
        id: fakePopup
        property bool visible: false
        readonly property bool opened: visible
        function cancelMapping() { visible = false; }
        function open() { visible = true; }
        function close() {
            root.closedBeforeHide = visibility.shown && coordinator.owner === null;
            root.closes++;
            visible = false;
        }
    }
    QtObject {
        id: fakeHost
        property var popup: fakePopup
        property var selectedControl: null
    }
    QtObject { id: control }
    IpcHandler {
        target: "fixture"
        function open(): void { coordinator.toggle(fakeHost, control, "tray-context"); }
        function ready(): bool { return coordinator.hosts.length === 2; }
        function snapshot(): string {
            return JSON.stringify({
                identity: root.identity, shown: visibility.shown,
                ownerCleared: coordinator.owner === null,
                popupVisible: fakePopup.visible, closes: root.closes,
                closedBeforeHide: root.closedBeforeHide,
                expectedZone: Style.barIconCenterPitch,
                hosts: coordinator.hosts.map(host => ({
                    requested: host.presentationVisible,
                    hidden: !host.bar.visible && !host.popup.visible,
                    ownsPopup: host.ownsPopup, zone: host.bar.exclusiveZone
                }))
            });
        }
    }
}
"""


def ipc_returns(result, value):
    # The CLI can report a socket error on stdout while still exiting zero.
    return result.returncode == 0 and result.stdout.strip() == value


def stage_fixture(config, panel):
    for path in panel.iterdir():
        if path.name != "shell.qml" and (
            path.suffix in (".qml", ".js") or path.name in ("components", "assets")
        ):
            (config / path.name).symlink_to(path)


class BarVisibilityNativeTests(unittest.TestCase):
    def test_ipc_hides_all_hosts_after_dismissing_popup_without_restarting(self):
        runtime = os.environ.get("XDG_RUNTIME_DIR")
        display = os.environ.get("WAYLAND_DISPLAY")
        if not runtime or not display:
            self.skipTest("Requires an existing Wayland connection")
        with tempfile.TemporaryDirectory(
            prefix="b", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            config = root / "qml"
            config.mkdir()
            stage_fixture(config, Path(__file__).resolve().parents[1])
            (config / "shell.qml").write_text(SOURCE)
            (root / "hypr").symlink_to(Path(runtime) / "hypr")
            env = os.environ | {
                "WAYLAND_DISPLAY": str(Path(runtime) / display),
                "XDG_RUNTIME_DIR": str(root),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
                "QT_QPA_PLATFORM": "wayland",
                "QT_QUICK_BACKEND": "software",
                "HARMONY_NATIVE_WIRELESS_CONTROLS": "1",
                "HARMONY_PANEL_PRIMARY": "0",
                "HARMONY_CALENDAR_EVENTS": "1",
                "HARMONY_RESIZE_PROBE_HIDDEN": "0",
            }

            def call(target, method, check=True):
                return subprocess.run(
                    [
                        "quickshell",
                        "ipc",
                        "--path",
                        str(config),
                        "call",
                        "--",
                        target,
                        method,
                    ],
                    env=env,
                    capture_output=True,
                    text=True,
                    timeout=3,
                    check=check,
                )

            with (root / "process.log").open("w+") as log:
                process = subprocess.Popen(
                    ["quickshell", "--path", str(config)],
                    env=env,
                    stdout=log,
                    stderr=subprocess.STDOUT,
                )
                try:
                    deadline = time.monotonic() + 8
                    ready = False
                    readiness = None
                    while time.monotonic() < deadline:
                        result = call("bar", "visible", check=False)
                        if process.poll() is not None:
                            break
                        if ipc_returns(result, "true"):
                            readiness = call("fixture", "ready", check=False)
                            if ipc_returns(readiness, "true"):
                                ready = True
                                break
                        time.sleep(0.05)
                    log.seek(0)
                    logs = log.read() + result.stdout + result.stderr
                    if readiness is not None:
                        logs += readiness.stdout + readiness.stderr
                    self.assertIsNone(process.poll(), logs)
                    self.assertTrue(ready, "Fixture IPC did not become ready\n" + logs)
                    self.assertEqual(result.returncode, 0, logs)
                    self.assertEqual(result.stdout.strip(), "true", logs)
                    identity = json.loads(call("fixture", "snapshot").stdout)[
                        "identity"
                    ]

                    def expect(shown, closes):
                        state = json.loads(call("fixture", "snapshot").stdout)
                        self.assertEqual(state["identity"], identity)
                        self.assertEqual(state["shown"], shown)
                        self.assertEqual(state["closes"], closes)
                        self.assertTrue(state["ownerCleared"])
                        self.assertFalse(state["popupVisible"])
                        self.assertEqual(len(state["hosts"]), 2)
                        for host in state["hosts"]:
                            self.assertEqual(
                                host,
                                {
                                    "requested": shown,
                                    "hidden": True,
                                    "ownsPopup": False,
                                    "zone": state["expectedZone"],
                                },
                            )
                        self.assertEqual(
                            call("bar", "visible").stdout.strip(), str(shown).lower()
                        )
                        return state

                    expect(True, 0)
                    call("fixture", "open")
                    call("bar", "hide")
                    self.assertTrue(expect(False, 1)["closedBeforeHide"])
                    call("bar", "hide")
                    expect(False, 1)
                    self.assertEqual(call("bar", "show").stdout.strip(), "")
                    self.assertEqual(call("bar", "show").stdout.strip(), "")
                    expect(True, 1)
                    call("bar", "toggle")
                    expect(False, 1)
                    call("bar", "toggle")
                    expect(True, 1)
                    missing = call("missing", "toggle", check=False)
                    self.assertIn("Target not found", missing.stdout + missing.stderr)
                    expect(True, 1)
                    self.assertIsNone(process.poll())
                finally:
                    process.terminate()
                    try:
                        process.wait(timeout=3)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait(timeout=3)
                    log.seek(0)
                    logs = log.read()
                self.assertNotIn("ERROR", logs)
                self.assertNotIn("ReferenceError", logs)
                self.assertNotIn("TypeError", logs)
