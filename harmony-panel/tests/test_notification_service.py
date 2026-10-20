"""Cross-process notification service contracts on a private D-Bus session."""

import importlib.util
import json
from pathlib import Path
import subprocess
import time
import unittest


PANEL = Path(__file__).resolve().parents[1]
NAME = "org.freedesktop.Notifications"
_native_spec = importlib.util.spec_from_file_location(
    "notifications_native", PANEL / "tests" / "test_notifications_native.py"
)
_native = importlib.util.module_from_spec(_native_spec)
_native_spec.loader.exec_module(_native)


class NotificationServiceTests(unittest.TestCase):
    """Use the production service, with only its compositor desktop substituted."""

    # Reuse the native fixture's private bus and D-Bus helpers without inheriting
    # its test cases.
    cleanup = _native.NotificationsNativeTests.cleanup
    dbus = _native.NotificationsNativeTests.dbus
    notify = _native.NotificationsNativeTests.notify
    calls = _native.NotificationsNativeTests.calls

    def setUp(self):
        _native.NotificationsNativeTests.setUp(self)
        self.service_process = None
        self.panel_process = None

    def write_service_fixture(self):
        self.service_dir = self.root / "service"
        self.service_dir.mkdir()
        # NotificationService resolves sibling QML types at compile time, even
        # when desktopComponent is replaced. Copy the production service and
        # shadow only NotificationDesktop so the test never loads PanelWindow or
        # Hyprland. All state, routing and IPC types remain production files.
        service_source = (PANEL / "NotificationService.qml").read_text()
        service_source = service_source.replace(
            "    readonly property alias notificationList: desktop.notificationList",
            "    readonly property alias notificationList: desktop.notificationList\n"
            "    readonly property alias routeForTest: routingForTest"
        ).replace("    NotificationRouting {", "    NotificationRouting {\n        id: routingForTest")
        self.service_dir.joinpath("NotificationDesktop.qml").write_text('''import QtQuick
import Quickshell
Scope {
    required property var services
    required property var context
    readonly property var notificationList: null
}
''')
        for name in ["NotificationState.qml", "NotificationDndState.qml", "NotificationRouting.qml",
                     "NotificationShellContext.qml", "NotificationJournal.qml", "PanelSettings.qml", "Notifications.js", "Settings.js",
                     "toggle_monitor.py"]:
            self.service_dir.joinpath(name).symlink_to(PANEL / name)
        self.service_dir.joinpath("components").symlink_to(PANEL / "components", target_is_directory=True)
        self.service_dir.joinpath("assets").symlink_to(PANEL / "assets", target_is_directory=True)
        self.service_dir.joinpath("shell.qml").write_text(f'''import QtQuick
import Quickshell
import Quickshell.Io
import "file:{self.service_dir}" as Panel

Scope {{
    id: root
    property bool autoDraw: false
    Component {{
        id: fakeDesktop
        Scope {{
            readonly property alias notificationList: fakeHistory
            QtObject {{
                id: fakeHistory
                property bool shown: false
                property var targetScreen: null
                function toggle(screen = null, keyboard = true) {{
                    shown = !shown;
                    targetScreen = screen;
                    return true;
                }}
                function open(screen = null, keyboard = false) {{
                    shown = true;
                    targetScreen = screen;
                    return true;
                }}
                function close() {{ shown = false; }}
            }}
        }}
    }}
    Panel.NotificationService {{
        id: service
        desktopComponent: fakeDesktop
        Component.onCompleted: shellContext.leaseMs = 120
    }}
    Timer {{
        interval: 10; running: true; repeat: true
        onTriggered: if (root.autoDraw)
            service.notificationState.drawnIds = service.notificationState.entries
                .filter(entry => entry.members.length || entry.recoveryPending).map(entry => entry.key)
    }}
    IpcHandler {{
        target: "fixture"
        function snapshot(): string {{
            const state = service.notificationState;
            const context = service.shellContext;
            return JSON.stringify({{
                ready: state.ready, unseen: state.unseen, historyShown: service.notificationList?.shown === true,
                pointerFocus: service.settings.snapshot.interaction.focusFollowsPointer,
                dnd: {{shown: service.dndState.shown, loaded: service.dndState.loaded}},
                drawnIDs: state.drawnIds,
                nativeentries: state.entries.map(entry => ({{key: entry.key, summary: entry.summary,
                    live: entry.members.length, missed: entry.missed, remaining: entry.remaining,
                    actions: entry.actions}})),
                shellfacts: {{epoch: service.routeForTest.epoch,
                    token: context.token, serial: context.serial, hosts: context.hosts,
                    captureActive: context.captureActive, exclusiveActive: context.exclusiveActive,
                    popupOwner: context.popupOwner}}
            }});
        }}
        function force(value: bool): bool {{ root.autoDraw = value; return true; }}
        function hold(value: bool): bool {{ service.notificationState.listOpen = value; return true; }}
    }}
}}\n''')
        self.service_dir.joinpath("NotificationService.qml").write_text(service_source)

    def write_panel_fixture(self):
        self.panel_dir = self.root / "panel"
        self.panel_dir.mkdir()
        self.panel_dir.joinpath("shell.qml").write_text(f'''import QtQuick
import Quickshell
import Quickshell.Io
import "file:{PANEL}" as Panel

Scope {{
    Panel.NotificationStatus {{ id: status; servicePath: "{self.service_dir}"; retryMs: 40 }}
    IpcHandler {{
        target: "fixture"
        function snapshot(): string {{ return JSON.stringify({{ready: status.ready, unseen: status.unseen,
            historyShown: status.historyShown, epoch: status.epoch, revision: status.revision,
            dnd: {{enabled: status.dndState.enabled, shown: status.dndState.shown, loaded: status.dndState.loaded}}}}); }}
        function history(): bool {{ return status.requestHistory("", true); }}
        function setDnd(value: bool): bool {{ return status.dndState.setEnabled(value); }}
        function context(value: string): bool {{ status.contextJson = value; return true; }}
    }}
}}\n''')

    def write_production_panel_startup(self):
        self.panel_dir = self.root / "panel"
        self.panel_dir.mkdir()
        source = (PANEL / "PanelShell.qml").read_text()
        start = source.index("    PersistentProperties {\n        id: notificationMemory")
        startup = source[start:source.index("    IdleState {", start)]
        dnd_binding = next(line for line in source.splitlines() if "readonly property var dndState:" in line)
        for name in ["NotificationStatus.qml", "NotificationState.qml", "NotificationJournal.qml",
                     "NotificationDndState.qml", "NotificationRouting.qml", "Notifications.js"]:
            (self.panel_dir / name).symlink_to(PANEL / name)
        (self.panel_dir / "shell.qml").write_text('''import QtQuick
import Quickshell
import Quickshell.Io
Scope {
    id: root
    property bool primaryPanel: true
    property bool notificationService: false
    property bool notificationCheckDone: false
    readonly property var notificationState: notificationsLoader.item
    property var notificationList: null
    property bool notificationCaptureActive: false
    property string notificationServicePath: "''' + str(self.service_dir) + '''"
    QtObject { id: popovers; property var hosts: []; property var owner: null }
    QtObject { id: sessionHost; property bool shown: false }
    QtObject { id: reminderSurface; property bool shown: false }
    QtObject { id: captureHost; property bool shown: false }
''' + dnd_binding + "\n" + startup + '''
    IpcHandler {
        target: "fixture"
        function snapshot(): string {
            return JSON.stringify({ready: root.notificationState?.ready || false,
                remote: root.notificationState?.remote || false,
                legacyDnd: dndLoader.item !== null,
                serviceDnd: root.dndState === root.notificationState?.dndState});
        }
    }
}
''')
        flags = self.root / "config/harmony-panel"
        flags.mkdir(exist_ok=True)
        (flags / "notification-service").touch()

    def launch(self, directory, attr):
        log = self.root / f"{attr}.log"
        stream = log.open("a+")
        self.addCleanup(stream.close)
        process = subprocess.Popen(["quickshell", "--path", str(directory)], env=self.env,
                                   stdout=stream, stderr=subprocess.STDOUT)
        self.children.append(process)
        setattr(self, attr, process)
        return process

    def start_service(self):
        if not hasattr(self, "service_dir"):
            self.write_service_fixture()
        self.launch(self.service_dir, "service_process")
        return self.wait_fixture(self.service_dir, lambda value: value["ready"], process=self.service_process,
                                 timeout=7)

    def start_panel(self):
        if not hasattr(self, "panel_dir"):
            self.write_panel_fixture()
        self.launch(self.panel_dir, "panel_process")
        return self.wait_fixture(self.panel_dir, lambda value: value["ready"], process=self.panel_process)

    def fixture(self, directory, method="snapshot", *args, check=True):
        result = subprocess.run(["quickshell", "ipc", "--path", str(directory), "call", "--",
                                 "fixture", method, *map(str, args)], env=self.env, text=True,
                                capture_output=True, timeout=3)
        if check:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr + self.logs())
        return result

    def service(self, method, *args, check=True):
        result = subprocess.run(["quickshell", "ipc", "--path", str(self.service_dir), "call", "--",
                                 "notifications", method, *map(str, args)], env=self.env, text=True,
                                capture_output=True, timeout=3)
        if check:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr + self.logs())
        return result

    def service_dnd(self, value):
        result = subprocess.run(["quickshell", "ipc", "--path", str(self.service_dir), "call", "--",
                                 "dnd", "set", str(value).lower()], env=self.env, text=True,
                                capture_output=True, timeout=3)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr + self.logs())
        return result

    def wait_fixture(self, directory, predicate, process, timeout=4):
        deadline = time.monotonic() + timeout
        last = None
        while time.monotonic() < deadline:
            if process.poll() is not None:
                self.fail(self.logs())
            result = self.fixture(directory, check=False)
            if result.returncode == 0 and result.stdout.strip().startswith("{"):
                last = json.loads(result.stdout)
                if predicate(last):
                    return last
            time.sleep(.025)
        self.fail(f"timed out waiting for {last}\n{self.logs()}")

    def wait_until(self, predicate, timeout=2):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if predicate():
                return
            time.sleep(.025)
        self.fail(self.logs())

    def service_snapshot(self):
        return json.loads(self.fixture(self.service_dir).stdout)

    def panel_snapshot(self):
        return json.loads(self.fixture(self.panel_dir).stdout)

    def terminate(self, process):
        if process and process.poll() is None:
            process.terminate()
            process.wait(timeout=3)

    def logs(self):
        logs = []
        for name in ("service_process", "panel_process"):
            path = self.root / f"{name}.log"
            if path.exists():
                logs.append(path.read_text())
        return "\n".join(logs)

    def test_service_reads_and_live_reloads_pointer_focus_setting(self):
        settings = self.root / "config/harmony-panel/settings.json"
        settings.parent.mkdir(exist_ok=True)
        settings.write_text("{}")
        initial = self.start_service()
        self.assertFalse(initial["pointerFocus"])
        pid = self.service_process.pid
        for enabled in (True, False, True):
            settings.write_text(json.dumps({"interaction": {"focusFollowsPointer": enabled}}))
            snapshot = self.wait_fixture(self.service_dir, lambda value: value["pointerFocus"] is enabled,
                                         process=self.service_process)
            self.assertTrue(snapshot["ready"])
            self.assertEqual(self.service_process.pid, pid)

    def test_service_owns_native_bus_and_panel_only_adapts_status(self):
        self.start_service()
        self.assertEqual(self.service_dnd(True).stdout.strip(), "true")
        self.wait_fixture(self.service_dir, lambda value: value["dnd"]["shown"] is True,
                          process=self.service_process, timeout=2)
        identifier = self.notify("before subscription")
        self.start_panel()
        panel = self.wait_fixture(self.panel_dir, lambda value: value["unseen"] == 1,
                                  process=self.panel_process)
        self.assertTrue(panel["ready"])
        self.assertNotIn("IpcHandler", (PANEL / "NotificationStatus.qml").read_text())

        owner = self.connection.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus",
            "org.freedesktop.DBus", "GetConnectionUnixProcessID", self.GLib.Variant("(s)", (NAME,)),
            None, self.Gio.DBusCallFlags.NO_AUTO_START, 2000, None).unpack()[0]
        self.assertEqual(owner, self.service_process.pid)
        self.assertNotEqual(owner, self.panel_process.pid)
        panel_handler = subprocess.run(["quickshell", "ipc", "--path", str(self.panel_dir), "call",
                                        "notifications", "ready"], env=self.env, text=True,
                                       capture_output=True, timeout=3)
        # Installed QS 0.3.2 returns exit 0 even for an unknown target.
        self.assertNotEqual(panel_handler.stdout.strip(), "true")
        self.assertIn("Target not found", panel_handler.stdout + panel_handler.stderr)
        handlers = subprocess.run(["quickshell", "ipc", "--path", str(self.panel_dir), "show"],
                                  env=self.env, text=True, capture_output=True, timeout=3)
        self.assertEqual(handlers.returncode, 0, handlers.stdout + handlers.stderr)
        self.assertNotRegex(handlers.stdout, r"(?m)^target (notifications|dnd)\b")

        self.assertEqual(self.fixture(self.panel_dir, "history").stdout.strip(), "true")
        self.wait_fixture(self.service_dir, lambda value: value["historyShown"], process=self.service_process)
        self.assertEqual(self.service_snapshot()["nativeentries"][0]["key"], identifier)

    def test_production_startup_uses_service_status_and_has_no_second_dnd_writer(self):
        self.start_service()
        self.write_production_panel_startup()
        state = self.start_panel()
        self.assertTrue(state["remote"])
        self.assertTrue(state["serviceDnd"])
        self.assertFalse(state["legacyDnd"])

    def test_unreadable_service_marker_cannot_fall_back_to_competing_notification_owner(self):
        self.start_service()
        self.write_production_panel_startup()
        marker = self.root / "config/harmony-panel/notification-service"
        marker.chmod(0)
        self.addCleanup(marker.chmod, 0o600)
        state = self.start_panel()
        self.assertTrue(state["remote"])
        self.assertFalse(state["legacyDnd"])
        owner = self.connection.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
            "GetConnectionUnixProcessID", self.GLib.Variant("(s)", (NAME,)), None,
            self.Gio.DBusCallFlags.NO_AUTO_START, 2000, None).unpack()[0]
        self.assertEqual(owner, self.service_process.pid)

    def test_capture_suppression_survives_context_expiry_until_fresh_inactive_confirmation(self):
        self.start_service()
        epoch = json.loads(self.service("status").stdout)["epoch"]
        context = {"epoch": epoch, "token": "fixture", "serial": 1, "hosts": [],
                   "captureActive": True, "exclusiveActive": True, "popupOwner": False}
        self.assertEqual(self.service("context", json.dumps(context)).stdout.strip(), "true")
        self.wait_fixture(self.service_dir, lambda value: value["shellfacts"]["token"] == "", process=self.service_process)
        self.assertTrue(self.service_snapshot()["shellfacts"]["captureActive"])
        self.assertEqual(self.service("history").stdout.strip(), "false")
        context.update(serial=2, captureActive=False, exclusiveActive=False)
        self.assertEqual(self.service("context", json.dumps(context)).stdout.strip(), "true")
        self.assertFalse(self.service_snapshot()["shellfacts"]["captureActive"])

    def test_dnd_uses_service_metadata_and_marks_held_notification_missed(self):
        self.start_service()
        self.start_panel()
        self.assertEqual(self.fixture(self.panel_dir, "setDnd", "true").stdout.strip(), "true")
        self.wait_fixture(self.panel_dir, lambda value: value["dnd"]["shown"] is True,
                          process=self.panel_process)
        self.assertEqual(self.calls()[0]["argv"], ["-n", "default", "0", "dnd-mode"])
        self.wait_until(lambda: len(self.calls()) >= 2)
        self.assertEqual(self.calls()[-1]["argv"][-1], "true")
        self.notify("held by dnd", timeout=150)
        state = self.wait_fixture(self.service_dir,
            lambda value: value["nativeentries"] and value["nativeentries"][0]["live"] == 0,
            process=self.service_process, timeout=2)
        self.assertTrue(state["nativeentries"][0]["missed"])
        self.assertEqual(state["unseen"], 1)

    def test_panel_death_does_not_stop_service_history_actions_or_timer(self):
        self.start_service()
        self.start_panel()
        self.fixture(self.service_dir, "force", "true")
        self.notify("action stays live", actions=("default", "Open"))
        self.notify("timer stays live", timeout=180)
        self.wait_fixture(self.service_dir, lambda value: len(value["nativeentries"]) == 2 and
                          len(value["drawnIDs"]) == 2,
                          process=self.service_process)
        self.fixture(self.panel_dir, "history")
        self.wait_fixture(self.service_dir, lambda value: value["historyShown"], process=self.service_process)
        self.terminate(self.panel_process)
        state = self.wait_fixture(self.service_dir,
            lambda value: any(entry["summary"] == "timer stays live" and entry["live"] == 0
                              for entry in value["nativeentries"]),
            process=self.service_process, timeout=2)
        self.assertEqual(self.service("invoke").stdout.strip(), "true")
        self.assertTrue(state["historyShown"])

    def test_service_restart_clears_adapter_then_reports_new_empty_epoch(self):
        self.start_service()
        self.start_panel()
        self.assertEqual(self.fixture(self.panel_dir, "setDnd", "true").stdout.strip(), "true")
        self.wait_fixture(self.panel_dir, lambda value: value["dnd"]["shown"] is True,
                          process=self.panel_process)
        self.notify("old service")
        before = self.wait_fixture(self.panel_dir, lambda value: value["unseen"] == 1,
                                   process=self.panel_process)
        self.terminate(self.service_process)
        cleared = self.wait_fixture(self.panel_dir, lambda value: not value["ready"] and value["unseen"] == 0,
                                    process=self.panel_process)
        self.assertEqual(cleared["epoch"], "")
        self.start_service()
        after = self.wait_fixture(self.panel_dir, lambda value: value["ready"], process=self.panel_process)
        self.assertNotEqual(after["epoch"], before["epoch"])
        self.assertEqual(self.service_snapshot()["nativeentries"], [])

    def test_context_validation_and_lease_do_not_pause_service_budget(self):
        self.start_service()
        epoch = json.loads(self.service("status").stdout)["epoch"]
        context = {"epoch": epoch, "token": "fixture", "serial": 1, "hosts": [],
                   "captureActive": False, "exclusiveActive": True, "popupOwner": True}
        self.assertEqual(self.service("context", json.dumps(context)).stdout.strip(), "true")
        facts = self.service_snapshot()["shellfacts"]
        self.assertTrue(facts["exclusiveActive"])
        self.assertEqual(self.service("history").stdout.strip(), "false")
        self.fixture(self.service_dir, "force", "true")
        self.notify("context must not hold", timeout=180)
        self.wait_fixture(self.service_dir,
            lambda value: value["nativeentries"] and value["nativeentries"][0]["live"] == 0,
            process=self.service_process, timeout=2)
        self.wait_fixture(self.service_dir, lambda value: not value["shellfacts"]["exclusiveActive"],
                          process=self.service_process, timeout=1)
        self.assertEqual(self.service("history").stdout.strip(), "true")
        before = self.service_snapshot()["shellfacts"]
        self.assertEqual(self.service("context", "{bad").stdout.strip(), "false")
        self.assertEqual(self.service_snapshot()["shellfacts"], before)


if __name__ == "__main__":
    unittest.main()
