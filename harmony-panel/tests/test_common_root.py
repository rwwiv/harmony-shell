"""Private-config harness for the two production Quickshell root entrypoints.

The entrypoints are copied unchanged.  Fixtures may replace implementations
inside the copied module, but never use an absolute ``file:`` import to reach
the checkout.
"""

import errno
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parents[2]
PANEL = ROOT / "harmony-panel"


class RootEntrypointFixture(unittest.TestCase):
    """Stage and run the real root files in a disposable configuration root."""

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="root-entrypoints-", dir="/tmp/opencode")
        self.addCleanup(self.cleanup_directory)
        self.root = Path(self.temp.name)
        self.config = self.root / "config"
        self.runtime = self.root / "runtime"
        self.bin = self.root / "bin"
        for directory in (self.config, self.runtime, self.bin):
            directory.mkdir(mode=0o700)
        self.children = []
        self.entrypoints = {}
        self.addCleanup(self.cleanup)
        self.env = {key: value for key, value in os.environ.items()
                    if not key.startswith("HARMONY_") and key not in
                    {"WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "DISPLAY",
                     "DBUS_SESSION_BUS_ADDRESS", "LD_LIBRARY_PATH", "LD_PRELOAD"}}
        self.env.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                        XDG_RUNTIME_DIR=str(self.runtime), XDG_CONFIG_HOME=str(self.config),
                        XDG_CACHE_HOME=str(self.root / "cache"), XDG_STATE_HOME=str(self.root / "state"),
                        PATH=str(self.bin) + ":" + os.environ["PATH"])
        (self.bin / "python3").symlink_to("/usr/bin/python3")
        bus = subprocess.Popen(["dbus-daemon", "--session", "--nofork", "--print-address=1",
                                "--address=unix:path=" + str(self.root / "bus")],
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=self.env)
        self.children.append(bus)
        self.env["DBUS_SESSION_BUS_ADDRESS"] = bus.stdout.readline().strip()
        self.assertTrue(self.env["DBUS_SESSION_BUS_ADDRESS"].startswith("unix:path=" + str(self.root)))
        self.stage()

    def cleanup_directory(self):
        # The fake pw-metadata can finish its final append just after its owning
        # QS process exits. Retry only that ENOTEMPTY teardown race, boundedly;
        # children have already been stopped by the later-registered cleanup.
        for attempt in range(20):
            try:
                self.temp.cleanup()
                return
            except OSError as error:
                if error.errno != errno.ENOTEMPTY or attempt == 19:
                    raise
                time.sleep(.01)

    def cleanup(self):
        for process in reversed(self.children):
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait(timeout=3)
            for stream in (process.stdout, process.stderr):
                if stream:
                    stream.close()

    def stage(self):
        # Copy, rather than link, so any successful import has to resolve from
        # this configuration root.  The production entrypoint source stays byte-for-byte.
        shutil.copy2(ROOT / "notifications.qml", self.config / "notifications.qml")
        shutil.copy2(ROOT / "panel.qml", self.config / "panel.qml")
        shutil.copytree(PANEL, self.config / "harmony-panel", ignore=shutil.ignore_patterns(
            "__pycache__", ".ruff_cache", "out.txt"))
        self.panel = self.config / "harmony-panel"
        self.assertEqual((self.config / "notifications.qml").read_bytes(),
                         (ROOT / "notifications.qml").read_bytes())
        self.assertEqual((self.config / "panel.qml").read_bytes(),
                         (ROOT / "panel.qml").read_bytes())
        self.write_metadata_fake()
        # The helper is deliberately the production helper, not a test stub.
        self.assertEqual((self.panel / "toggle_monitor.py").read_bytes(),
                         (PANEL / "toggle_monitor.py").read_bytes())

    def write_metadata_fake(self):
        fake = self.bin / "pw-metadata"
        fake.write_text("""#!/usr/bin/python3
import json, pathlib, sys
root = pathlib.Path(__file__).parents[1]
with (root / 'metadata-calls').open('a') as output:
    output.write(json.dumps(sys.argv[1:]) + '\\n')
""")
        fake.chmod(0o700)

    def shadow_notification_desktop(self):
        (self.panel / "NotificationDesktop.qml").write_text("""import QtQuick
import Quickshell
Scope {
    required property var services
    required property var context
    readonly property var notificationList: null
}
""")

    def shadow_panel_shell(self):
        (self.panel / "PanelShell.qml").write_text("""import QtQuick
import Quickshell
import Quickshell.Io
Scope {
    id: root
    property string panelDirectory: Quickshell.shellPath(".")
    property string notificationServicePath: Quickshell.shellPath("../notifications.qml")
    IpcHandler {
        target: "root-panel"
        function paths(): string { return JSON.stringify({panelDirectory: root.panelDirectory, notificationServicePath: root.notificationServicePath}); }
    }
}
""")

    def launch(self, entrypoint, label):
        log_path = self.root / f"{label}.log"
        stream = log_path.open("a+")
        self.addCleanup(stream.close)
        process = subprocess.Popen(["quickshell", "--path", str(self.config / entrypoint)],
                                   stdout=stream, stderr=subprocess.STDOUT, env=self.env)
        self.children.append(process)
        self.entrypoints[process.pid] = self.config / entrypoint
        return process, log_path

    def ipc(self, target, method, *args, entrypoint):
        return subprocess.run(["quickshell", "ipc", "--path", str(entrypoint), "call", "--", target,
                               method, *map(str, args)], env=self.env, text=True, capture_output=True, timeout=3)

    def wait_ipc(self, process, target, method, predicate, timeout=7):
        deadline = time.monotonic() + timeout
        last = None
        while time.monotonic() < deadline:
            if process.poll() is not None:
                self.fail(f"entrypoint exited: {process.returncode}")
            result = self.ipc(target, method, entrypoint=self.entrypoints[process.pid])
            if result.returncode == 0:
                last = result.stdout.strip()
                if predicate(last):
                    return last
            time.sleep(.025)
        self.fail(f"IPC did not become ready: {last}")

    def assert_private_imports(self, log_path):
        log = log_path.read_text()
        self.assertNotIn("qrc:/", log)
        self.assertNotIn(str(PANEL), log)
        self.assertNotIn("outsideConfigFolder", log)
        self.assertNotIn("file:", log)


class RootEntrypointTests(RootEntrypointFixture):
    def test_notifications_entrypoint_compiles_shared_outside_broker_in_private_root(self):
        (self.panel / "NotificationDesktop.qml").write_text('''import QtQuick
import Quickshell
import Quickshell.Io
Scope {
    required property var services
    required property var context
    readonly property var notificationList: null
    OutsidePressBroker { id: broker }
    property Component focusComponent: Component { NativeFocusHandoff {} }
    IpcHandler {
        target: "outside-broker"
        function snapshot(): string {
            return JSON.stringify({armed: broker.armed, registered: broker.registered,
                surfaces: JSON.parse(broker.layout).surfaces.length});
        }
    }
}
''')
        process, log = self.launch("notifications.qml", "outside-broker")
        try:
            snapshot = json.loads(self.wait_ipc(process, "outside-broker", "snapshot", lambda value: value.startswith("{")))
        except AssertionError:
            self.fail(log.read_text())
        self.assertEqual(snapshot, {"armed": False, "registered": False, "surfaces": 0})
        self.assert_private_imports(log)

    def test_notifications_entrypoint_compiles_real_source_group_in_private_root(self):
        history_path = self.panel / "NotificationListSurface.qml"
        history = history_path.read_text()
        start = history.index("    component Host: PanelWindow {")
        end = history.index("    // qmllint enable uncreatable-type", start)
        # Qt's offscreen platform has no PanelWindow backend. Replace only that
        # native type, keeping Content and its sibling imports in their real file.
        history_path.write_text(history[:start] + "    component Host: QtObject { required property var modelData }\n" + history[end:])
        (self.panel / "NotificationDesktop.qml").write_text('''import QtQuick
import Quickshell
import Quickshell.Io
Scope {
    id: desktop
    required property var services
    required property var context
    readonly property var notificationList: null
    NotificationSourceGroup {
        id: group
        width: 300
        sourceName: "Fixture"
    }
    property Component historyComponent: Component {
        NotificationListSurface {
            services: null
            coordinator: null
        }
    }
    IpcHandler {
        target: "history-style"
        function snapshot(): string {
            return JSON.stringify({collapse: group.toggleControl.text,
                clear: group.clearControl.glyph});
        }
    }
}
''')
        process, log = self.launch("notifications.qml", "notification-group")
        try:
            self.assertEqual(self.wait_ipc(process, "notifications", "ready", lambda value: value == "true"), "true")
        except AssertionError:
            self.fail(log.read_text())
        try:
            snapshot = json.loads(self.wait_ipc(process, "history-style", "snapshot", lambda value: value.startswith("{")))
        except AssertionError:
            self.fail(log.read_text())
        self.assertEqual(snapshot, {"collapse": "Collapse", "clear": "×"})
        self.assert_private_imports(log)

    def test_panel_entrypoint_passes_private_root_paths(self):
        self.shadow_panel_shell()
        process, log = self.launch("panel.qml", "panel")
        paths = json.loads(self.wait_ipc(process, "root-panel", "paths", lambda value: value.startswith("{")))
        self.assertEqual(paths, {"panelDirectory": str(self.panel),
                                 "notificationServicePath": str(self.config / "notifications.qml")})
        self.assert_private_imports(log)

    def test_notifications_entrypoint_loads_real_service_and_helper_from_private_copy(self):
        self.shadow_notification_desktop()
        process, log = self.launch("notifications.qml", "notifications")
        self.assertEqual(self.wait_ipc(process, "notifications", "ready", lambda value: value == "true"), "true")
        self.assertEqual(self.ipc("dnd", "set", "true", entrypoint=self.entrypoints[process.pid]).stdout.strip(), "true")
        deadline = time.monotonic() + 3
        calls = []
        while time.monotonic() < deadline:
            calls = (self.root / "metadata-calls").read_text().splitlines() if (self.root / "metadata-calls").exists() else []
            if json.dumps(["-n", "default", "0", "dnd-mode", "true"]) in calls:
                break
            time.sleep(.025)
        self.assertIn(json.dumps(["-n", "default", "0", "dnd-mode"]), calls)
        self.assertIn(json.dumps(["-n", "default", "0", "dnd-mode", "true"]), calls)
        self.assertFalse((self.runtime / "harmony-notifications.json").exists())
        self.assert_private_imports(log)

    def test_root_entrypoints_share_config_but_keep_ipc_and_notification_ownership_separate(self):
        self.shadow_notification_desktop()
        self.shadow_panel_shell()
        service, service_log = self.launch("notifications.qml", "notifications")
        self.assertEqual(self.wait_ipc(service, "notifications", "ready", lambda value: value == "true"), "true")
        panel, panel_log = self.launch("panel.qml", "panel")
        paths = json.loads(self.wait_ipc(panel, "root-panel", "paths", lambda value: value.startswith("{")))
        self.assertEqual(paths["notificationServicePath"], str(self.config / "notifications.qml"))
        owner = subprocess.run(["gdbus", "call", "--address", self.env["DBUS_SESSION_BUS_ADDRESS"],
                                "--dest", "org.freedesktop.DBus", "--object-path", "/org/freedesktop/DBus",
                                "--method", "org.freedesktop.DBus.GetConnectionUnixProcessID",
                                "org.freedesktop.Notifications"], env=self.env, text=True, capture_output=True, timeout=3)
        self.assertEqual(owner.returncode, 0, owner.stdout + owner.stderr)
        self.assertEqual(int(re.findall(r"\d+", owner.stdout)[-1]), service.pid)
        self.assertNotEqual(service.pid, panel.pid)
        self.assert_private_imports(service_log)
        self.assert_private_imports(panel_log)


if __name__ == "__main__":
    unittest.main()
