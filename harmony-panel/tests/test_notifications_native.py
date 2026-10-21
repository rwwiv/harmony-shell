"""Native notification contracts on a per-test private bus, never the host bus."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest

PANEL = Path(__file__).resolve().parents[1]
NAME = "org.freedesktop.Notifications"


class NotificationsNativeTests(unittest.TestCase):
    def setUp(self):
        import gi
        gi.require_version("Gio", "2.0")
        from gi.repository import Gio, GLib
        self.Gio, self.GLib = Gio, GLib
        self.temp = tempfile.TemporaryDirectory(prefix="notifications-", dir="/tmp/opencode")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.children = []
        self.addCleanup(self.cleanup)
        for name in ["runtime", "config", "bin"]:
            (self.root / name).mkdir(mode=0o700)
        # No owner configuration, display, Harmony switches or Hyprland sockets.
        self.env = {key: value for key, value in os.environ.items()
                    if not key.startswith("HARMONY_") and key not in
                    {"WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "DISPLAY", "DBUS_SESSION_BUS_ADDRESS", "LD_LIBRARY_PATH", "LD_PRELOAD"}}
        self.env.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                        XDG_RUNTIME_DIR=str(self.root / "runtime"), XDG_CONFIG_HOME=str(self.root / "config"),
                        XDG_CACHE_HOME=str(self.root / "cache"), XDG_STATE_HOME=str(self.root / "state"),
                        PATH=str(self.root / "bin") + ":" + os.environ["PATH"])
        (self.root / "bin/python3").symlink_to("/usr/bin/python3")
        bus = subprocess.Popen(["dbus-daemon", "--session", "--nofork", "--print-address=1",
                                "--address=unix:path=" + str(self.root / "bus")],
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=self.env)
        self.children.append(bus)
        self.env["DBUS_SESSION_BUS_ADDRESS"] = bus.stdout.readline().strip()
        self.assertTrue(self.env["DBUS_SESSION_BUS_ADDRESS"].startswith("unix:path=" + str(self.root)))
        self.connection = Gio.DBusConnection.new_for_address_sync(
            self.env["DBUS_SESSION_BUS_ADDRESS"], Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT |
            Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None)
        self.connection.set_exit_on_close(False)
        fake = self.root / "bin/pw-metadata"
        fake.write_text("""#!/usr/bin/python3
import fcntl,json,pathlib,sys,time
p=pathlib.Path(__file__).parent.parent
lock=(p/'metadata-lock').open('w')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
fail=(p/'fail').exists() or (p/'fail-next').exists()
if (p/'fail-next').exists(): (p/'fail-next').unlink()
with (p/'metadata-calls').open('a') as out:
    out.write(json.dumps(dict(argv=sys.argv[1:],state=(p/'runtime/harmony-panel/dnd').read_text() if (p/'runtime/harmony-panel/dnd').exists() else None))+'\\n')
time.sleep(float((p/'delay').read_text()) if (p/'delay').exists() else 0)
if fail:
    print('private metadata failure',file=sys.stderr); sys.exit(1)
print("update: id:0 key:'dnd-mode' value:'"+((p/'seed').read_text() if (p/'seed').exists() else 'false')+"' type:'(null)'")
""")
        fake.chmod(0o700)
        for name in ["NotificationState.qml", "NotificationStatus.qml", "NotificationJournal.qml", "Notifications.js", "NotificationDndState.qml",
                     "NotificationRouting.qml", "toggle_monitor.py"]:
            (self.root / name).symlink_to(PANEL / name)
        # The production shell's entire startup marker and loader block, not a
        # separately maintained approximation.
        source = (PANEL / "PanelShell.qml").read_text()
        start = source.index("    PersistentProperties {\n        id: notificationMemory")
        end = source.index("    IdleState {", start)
        self.startup = source[start:end].replace("NotificationRouting {", "NotificationRouting {\n                    id: fixtureRoute\n                    Component.onCompleted: root.routeForTest = fixtureRoute")
        self.process = None

    def cleanup(self):
        if getattr(self, "connection", None):
            self.connection.close_sync(None)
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

    def start(self, primary=True, state=None):
        if state is not None:
            path = self.root / "runtime/harmony-panel/dnd"
            path.parent.mkdir(exist_ok=True)
            path.write_text(state)
        (self.root / "shell.qml").write_text('''import QtQuick
import Quickshell
import Quickshell.Io
Scope {
    id: root
    readonly property bool primaryPanel: PRIMARY
    property string panelDirectory: "PANELDIR"
    property string notificationServicePath: ""
    property bool notificationCheckDone: !primaryPanel
    property bool notificationService: false
    readonly property var dndState: dndLoader.item
    property bool autoDraw: false
    property int fixtureRevision: 0
    property var routeForTest: null
    QtObject {
        id: entryEndCapture
        property var events: []
        property var present: []
    }
    Connections {
        target: notificationsLoader.item
        function onEntryEnded(key, expired) {
            entryEndCapture.present = entryEndCapture.present.concat([notificationsLoader.item.entries.some(entry => entry.key === key)]);
            entryEndCapture.events = entryEndCapture.events.concat([{key: key, expired: expired}]);
        }
    }
    Connections {
        target: Quickshell
        function onReloadCompleted() { Quickshell.inhibitReloadPopup(); }
    }
STARTUP
    Timer {
        interval: 10; running: true; repeat: true
        onTriggered: if (root.autoDraw && notificationsLoader.item)
            notificationsLoader.item.drawnIds = notificationsLoader.item.entries.filter(e => e.members.length || e.recoveryPending).map(e => e.key)
    }
    IpcHandler {
        target: "fixture"
        function snapshot(): string {
            const n = notificationsLoader.item;
            const d = root.dndState;
            return JSON.stringify({revision: root.fixtureRevision, checked: root.notificationCheckDone, native: root.primaryPanel,
                ready: n ? n.ready : false, enabled: d ? d.enabled : null, loaded: d ? d.loaded : false,
                 busy: d ? d.busy : false, shown: d ? d.shown : null,
                 actionError: d ? d.actionError : "", errorText: d ? d.errorText : "",
                 unseen: n ? n.unseen : 0, listed: n ? n.listEntries.length : 0,
                  ended: entryEndCapture.events,
                  endedWhilePresent: entryEndCapture.present,
                  restored: n && n.restored ? n.restored.key : null,
                 entries: n ? n.entries.map(e => ({key:e.key,summary:e.summary,body:e.body.slice(0,4096),bodyLength:e.body.length,count:e.count,
                      live:e.members.length,recoveryPending:e.recoveryPending === true,missed:e.missed,actions:e.actions,remaining:e.remaining,
                     lastGeneration:e.lastGeneration,received:e.received})) : []});
        }
        function events(): string { return JSON.stringify(entryEndCapture.events); }
        function legacyMemory(): bool { notificationMemory.initialized = false; return true; }
        function expireRestored(): bool {
            const state = notificationsLoader.item;
            if (!state.restored) return false;
            state.restoredRemaining = 1;
            state.restoredClock = -100;
            state.tick();
            return state.restored === null;
        }
        function draw(value: bool): bool { root.autoDraw = value; return true; }
        function set(value: bool): bool { return root.dndState.setEnabled(value); }
        function pause(value: bool): bool { notificationsLoader.item.listOpen = value; return true; }
        function freeze(value: bool): bool { notificationsLoader.item.frozen = value; return true; }
        function mapped(): bool { notificationsLoader.item.listMapped(); return true; }
        function frozen(value: bool): bool { notificationsLoader.item.frozen = value; return true; }
        function removeFirst(): bool {
            const state = notificationsLoader.item;
            return state.dismissEntry(state.entries[0], true);
        }
        function deferredDismiss(): string {
            const state = notificationsLoader.item;
            const route = root.routeForTest;
            const entry = state.drawnLive()[0];
            const acknowledged = route.dismiss();
            return JSON.stringify({acknowledged: acknowledged, immediateLive: entry.members.length});
        }
    }
}
'''.replace("PRIMARY", "true" if primary else "false").replace("PANELDIR", str(self.root)).replace("STARTUP", self.startup))
        self.log = (self.root / "quickshell.log").open("a+")
        self.addCleanup(self.log.close)
        self.process = subprocess.Popen(["quickshell", "--path", str(self.root)], env=self.env,
                                        stdout=self.log, stderr=subprocess.STDOUT)
        self.children.append(self.process)
        return self.wait(lambda s: s["checked"] and (s["ready"] if primary else True))

    def ipc(self, target, method, *args, check=True):
        result = subprocess.run(["quickshell", "ipc", "--path", str(self.root), "call", "--", target, method, *args],
                                env=self.env, capture_output=True, text=True, timeout=3)
        if check:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr + self.logs())
        return result

    def logs(self):
        return (self.root / "quickshell.log").read_text()

    def snapshot(self):
        return json.loads(self.ipc("fixture", "snapshot").stdout.strip())

    def wait(self, predicate, timeout=7):
        deadline = time.monotonic() + timeout
        last = None
        while time.monotonic() < deadline:
            if self.process.poll() is not None:
                self.fail(self.logs())
            result = self.ipc("fixture", "snapshot", check=False)
            if result.returncode == 0 and result.stdout.strip().startswith("{"):
                last = json.loads(result.stdout.strip())
                if predicate(last):
                    return last
            time.sleep(.025)
        self.fail(f"Timed out: {last}\nIPC: {result.stdout}{result.stderr}\n{self.logs()}")

    def dbus(self, method, signature=None, args=()):
        return self.connection.call_sync(NAME, "/org/freedesktop/Notifications", NAME, method,
            self.GLib.Variant(signature, args) if signature else None, None,
            self.Gio.DBusCallFlags.NO_AUTO_START, 2000, None).unpack()

    def notify(self, summary="title", timeout=0, replace=0, app="app", actions=(), hints=None, body="body"):
        return self.dbus("Notify", "(susssasa{sv}i)",
                         (app, replace, "", summary, body, list(actions), hints or {}, timeout))[0]

    def calls(self):
        path = self.root / "metadata-calls"
        return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []

    def ended(self):
        return json.loads(self.ipc("fixture", "events").stdout)

    def restart(self, kill=False):
        if kill:
            self.process.kill()
        else:
            self.process.terminate()
        self.process.wait(timeout=3)
        return self.start(state="0")

    def test_secondary_panel_does_not_claim_name_or_read_metadata(self):
        self.start(primary=False)
        result = self.connection.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus",
            "org.freedesktop.DBus", "NameHasOwner", self.GLib.Variant("(s)", (NAME,)), None,
            self.Gio.DBusCallFlags.NO_AUTO_START, 2000, None).unpack()
        self.assertEqual(result, (False,))
        self.assertFalse(self.snapshot()["native"])
        self.assertIsNone(self.snapshot()["enabled"])
        self.assertEqual(self.snapshot()["entries"], [])
        self.assertEqual(self.calls(), [])
        self.assertFalse((self.root / "runtime/harmony-panel/dnd").exists())

    def test_primary_panel_is_native_without_enable_file(self):
        self.assertFalse((self.root / "config/harmony-panel").exists())
        self.start(state="0")
        self.assertTrue(self.snapshot()["native"])
        self.assertEqual(self.ipc("notifications", "ready").stdout.strip(), "true")
        self.notify("native by default")
        self.wait(lambda s: len(s["entries"]) == 1)
        self.assertFalse((self.root / "config/harmony-panel").exists())

    def test_capabilities_replace_signals_caption_unknown_id_and_sender_close(self):
        self.start(state="0")
        capabilities = self.dbus("GetCapabilities")[0]
        self.assertEqual(set(capabilities), {"body", "body-markup", "actions", "icon-static",
                         "x-canonical-private-synchronous", "x-dunst-stack-tag", "value"})
        first = self.notify(actions=("default", "First"))
        self.wait(lambda s: len(s["entries"]) == 1)
        self.assertEqual(self.notify("replacement", replace=first, actions=("default", "Second")), first)
        state = self.wait(lambda s: s["entries"][0]["summary"] == "replacement")
        self.assertEqual(state["entries"][0]["actions"], [{"identifier": "default", "text": "Second"}])
        # All notification properties and action identities remain identical:
        # only NotificationAction.textChanged can refresh this caption.
        self.assertEqual(self.notify("replacement", replace=first, actions=("default", "Third")), first)
        self.wait(lambda s: s["entries"][0]["actions"] == [{"identifier": "default", "text": "Third"}])
        fresh = self.notify("unknown", replace=99999)
        self.assertNotEqual(fresh, 99999)
        self.dbus("CloseNotification", "(u)", (first,))
        self.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["summary"] == "unknown")

    def test_notify_send_wait_expiry_is_raw_milliseconds_and_transient_listed_only_while_live(self):
        self.start(state="1")
        started = time.monotonic()
        # This address was created here, not inherited from the desktop.
        sender = subprocess.Popen(["notify-send", "--wait", "--expire-time=350", "--transient", "--app-name=private-app", "private expiry"],
                                  env=self.env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        self.children.append(sender)
        state = self.wait(lambda s: s["listed"] == 1)
        self.assertEqual(state["unseen"], 0)
        self.assertEqual(state["entries"][0]["live"], 1)
        _, errors = sender.communicate(timeout=4)
        self.assertEqual(sender.returncode, 0, errors)
        self.assertLess(time.monotonic() - started, 2)
        self.wait(lambda s: not s["entries"])
        self.assertEqual(self.snapshot()["listed"], 0)

    def test_timeout_ends_entry_as_expired(self):
        self.start(state="0")
        self.ipc("fixture", "draw", "true")
        identifier = self.notify("timeout exit", timeout=400)
        self.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["live"] == 1)
        state = self.wait(lambda s: s["ended"] == [{"key": identifier, "expired": True}], timeout=2)
        self.assertEqual(state["ended"], [{"key": identifier, "expired": True}])

    def test_native_close_ends_entry_as_manual(self):
        self.start(state="0")
        identifier = self.notify("native close exit", timeout=0)
        self.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["live"] == 1)
        self.dbus("CloseNotification", "(u)", (identifier,))
        state = self.wait(lambda s: s["ended"] == [{"key": identifier, "expired": False}])
        self.assertEqual(state["ended"], [{"key": identifier, "expired": False}])
        self.assertEqual(state["endedWhilePresent"], [True])

    def test_transient_timeout_signals_before_removing_the_entry(self):
        self.start(state="0")
        self.ipc("fixture", "draw", "true")
        identifier = self.notify("transient exit", timeout=200,
                                 hints={"transient": self.GLib.Variant("b", True)})
        state = self.wait(lambda s: bool(s["ended"]) and not s["entries"])
        self.assertEqual(state["ended"], [{"key": identifier, "expired": True}])
        self.assertEqual(state["endedWhilePresent"], [True])

    def test_restored_snapshot_timeout_signals_expiry(self):
        self.start(state="0")
        self.ipc("fixture", "draw", "true")
        identifier = self.notify("restored exit", timeout=200)
        self.wait(lambda s: s["ended"] == [{"key": identifier, "expired": True}])
        self.assertEqual(self.ipc("notifications", "restore").stdout.strip(), "true")
        self.wait(lambda s: s["restored"] == identifier)
        self.assertEqual(self.ipc("fixture", "expireRestored").stdout.strip(), "true")
        state = self.wait(lambda s: len(s["ended"]) == 2)
        self.assertEqual(state["ended"], [{"key": identifier, "expired": True}] * 2)
        self.assertIsNone(state["restored"])

    def test_dismiss_entry_ends_entry_as_manual(self):
        self.start(state="0")
        self.ipc("fixture", "draw", "true")
        identifier = self.notify("dismiss entry exit", timeout=0)
        self.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["live"] == 1)
        self.assertEqual(self.ipc("notifications", "dismiss").stdout.strip(), "true")
        state = self.wait(lambda s: s["ended"] == [{"key": identifier, "expired": False}])
        self.assertEqual(state["ended"], [{"key": identifier, "expired": False}])

    def test_coalesced_entry_ends_only_after_its_last_member(self):
        self.start(state="0")
        first = self.notify("coalesced exit", timeout=0)
        second = self.notify("coalesced exit", timeout=0)
        self.assertNotEqual(first, second)
        self.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["live"] == 2)
        self.dbus("CloseNotification", "(u)", (first,))
        self.wait(lambda s: s["entries"][0]["live"] == 1)
        self.assertEqual(self.ended(), [])
        self.dbus("CloseNotification", "(u)", (second,))
        state = self.wait(lambda s: s["ended"] == [{"key": first, "expired": False}])
        self.assertEqual(state["ended"], [{"key": first, "expired": False}])

    def test_resident_action_stays_nonresident_action_removes_and_each_ipc_answers(self):
        self.start(state="0")
        self.ipc("fixture", "draw", "true")
        resident = self.notify(actions=("default", "Open"), hints={"resident": self.GLib.Variant("b", True)})
        self.wait(lambda s: len(s["entries"]) == 1)
        self.assertEqual(self.ipc("notifications", "invoke").stdout.strip(), "true")
        self.assertEqual(self.snapshot()["entries"][0]["live"], 1)
        self.dbus("CloseNotification", "(u)", (resident,))
        self.notify("ordinary", actions=("default", "Open"))
        self.wait(lambda s: len(s["entries"]) == 1)
        time.sleep(.05)
        self.assertEqual(self.ipc("notifications", "invoke").stdout.strip(), "true")
        self.wait(lambda s: not s["entries"])
        self.notify("dismiss")
        self.wait(lambda s: len(s["entries"]) == 1)
        time.sleep(.05)
        self.assertEqual(self.ipc("notifications", "dismiss").stdout.strip(), "true")
        self.wait(lambda s: s["entries"][0]["live"] == 0)
        self.assertEqual(self.ipc("notifications", "restore").stdout.strip(), "true")
        self.assertEqual(self.ipc("notifications", "dismiss").stdout.strip(), "false")
        for method, expected in [("dismissAll", "false"), ("history", "false"), ("unseen", "0"), ("ready", "true")]:
            self.assertEqual(self.ipc("notifications", method).stdout.strip(), expected)
        result = self.ipc("notifications", "invoke", "extra", check=False)
        self.assertIn("argument", result.stdout + result.stderr)
        self.assertEqual(self.snapshot()["entries"][0]["live"], 0)

    def test_observable_caption_only_replacement_restarts_hold_identical_keeps_deadline(self):
        self.start(state="1")
        first = self.notify(timeout=650, actions=("default", "First"))
        self.wait(lambda s: s["entries"] and s["entries"][0]["remaining"] < 400)
        self.assertEqual(self.notify(timeout=650, replace=first, actions=("default", "Second")), first)
        state = self.wait(lambda s: s["entries"][0]["actions"] == [{"identifier": "default", "text": "Second"}])
        self.assertGreater(state["entries"][0]["remaining"], 500)
        before = self.wait(lambda s: s["entries"][0]["remaining"] < 350)["entries"][0]["remaining"]
        self.assertEqual(self.notify(timeout=650, replace=first, actions=("default", "Second")), first)
        self.assertLessEqual(self.snapshot()["entries"][0]["remaining"], before)
        self.wait(lambda s: s["entries"][0]["live"] == 0)

    def test_ipc_ack_precedes_mutation_and_invalid_arguments_never_dispatch(self):
        self.start(state="0")
        self.ipc("fixture", "draw", "true")
        self.notify(actions=("default", "Open"))
        self.wait(lambda s: bool(s["entries"]))
        time.sleep(.05)
        for target, method, args, diagnostic in [
            ("notifications", "invoke", ("extra",), "Too many arguments"),
            ("fixture", "set", (), "Too few arguments"),
            ("fixture", "set", ("not-a-bool",), "Unable to parse argument"),
        ]:
            result = self.ipc(target, method, *args, check=False)
            self.assertIn(diagnostic, result.stdout + result.stderr)
            state = self.snapshot()
            self.assertEqual(state["entries"][0]["live"], 1)
            self.assertFalse(state["enabled"])
        self.assertEqual(self.calls(), [])
        result = self.ipc("fixture", "deferredDismiss")
        self.assertTrue(result.stdout.strip().startswith("{"), result.stdout + result.stderr + self.logs())
        self.assertEqual(json.loads(result.stdout),
                         {"acknowledged": True, "immediateLive": 1})
        self.wait(lambda s: s["entries"][0]["live"] == 0)

    def test_tag_replace_keeps_slot_time_and_no_action_authority_after_expiry(self):
        self.start(state="1")
        hints = {"x-dunst-stack-tag": self.GLib.Variant("s", "progress")}
        first = self.notify("old", timeout=0, actions=("default", "Open"), hints=hints)
        before = self.wait(lambda s: bool(s["entries"]))["entries"][0]
        second = self.notify("new", timeout=120, actions=("default", "Open"), hints=hints)
        self.assertNotEqual(first, second)
        state = self.wait(lambda s: s["entries"][0]["summary"] == "new")
        self.assertEqual(len(state["entries"]), 1)
        self.assertEqual(state["entries"][0]["key"], before["key"])
        self.assertEqual(state["entries"][0]["received"], before["received"])
        state = self.wait(lambda s: s["entries"][0]["live"] == 0)
        self.assertEqual(state["entries"][0]["actions"], [])
        self.assertEqual(self.ipc("notifications", "invoke").stdout.strip(), "false")

    def test_sender_close_of_normal_leaves_transient_peer_live_then_removes_entry(self):
        self.start(state="1")
        normal = self.notify(timeout=250)
        self.notify(timeout=250, hints={"transient": self.GLib.Variant("b", True)})
        self.wait(lambda s: s["entries"][0]["live"] == 2)
        self.dbus("CloseNotification", "(u)", (normal,))
        state = self.wait(lambda s: s["entries"][0]["live"] == 1)
        self.assertEqual(state["listed"], 1)
        self.assertEqual(state["unseen"], 0)
        self.wait(lambda s: not s["entries"])

    def test_tag_replace_after_fifty_newer_snapshots_keeps_live_slot_and_expires(self):
        self.start(state="1")
        closes = []
        subscription = self.connection.signal_subscribe(
            NAME, NAME, "NotificationClosed", "/org/freedesktop/Notifications", None,
            self.Gio.DBusSignalFlags.NONE,
            lambda connection, sender, path, interface, member, parameters, *unused:
                closes.append(parameters.unpack()))
        self.addCleanup(self.connection.signal_unsubscribe, subscription)

        def seen_close(identifier):
            context = self.GLib.MainContext.default()
            while context.pending():
                context.iteration(False)
            return (identifier, 1) in closes  # Expired, not Dismissed or CloseRequested.

        hints = {"x-dunst-stack-tag": self.GLib.Variant("s", "old-progress")}
        old = self.notify("old sticky tag", timeout=0, hints=hints)
        original = self.wait(lambda s: bool(s["entries"]))["entries"][0]
        for index in range(50):
            self.notify(f"newer snapshot {index}", timeout=30)
        state = self.wait(lambda s: len(s["entries"]) == 51 and sum(e["live"] for e in s["entries"]) == 1)
        self.assertEqual(sum(e["live"] == 0 for e in state["entries"]), 50)
        replacement = self.notify("timed replacement", timeout=250, hints=hints)
        self.assertNotEqual(replacement, old)
        state = self.wait(lambda s: seen_close(old) and any(e["summary"] == "timed replacement" and e["live"] == 1 for e in s["entries"]))
        entry = next(e for e in state["entries"] if e["summary"] == "timed replacement")
        for field in ("key", "received", "count"):
            self.assertEqual(entry[field], original[field])
        self.assertEqual(state["listed"], 51)
        self.assertEqual(sum(e["live"] == 0 for e in state["entries"]), 50)
        state = self.wait(lambda s: seen_close(replacement) and all(e["live"] == 0 for e in s["entries"]))
        self.assertEqual(len(state["entries"]), 50)
        self.assertEqual([reason for identifier, reason in closes if identifier == old], [1])
        self.assertEqual([reason for identifier, reason in closes if identifier == replacement], [1])

    def test_coalesced_mixed_transient_sender_close_does_not_orphan_peer(self):
        self.start(state="1")
        normal = self.notify(timeout=250)
        transient = self.notify(timeout=250, hints={"transient": self.GLib.Variant("b", True)})
        self.assertNotEqual(normal, transient)
        state = self.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["live"] == 2)
        self.assertEqual(state["listed"], 1)
        self.assertEqual(state["unseen"], 1)
        self.assertEqual(state["entries"][0]["count"], 2)
        self.dbus("CloseNotification", "(u)", (transient,))
        self.wait(lambda s: s["entries"][0]["live"] == 1)
        self.wait(lambda s: s["entries"][0]["live"] == 0)
        self.assertEqual(self.snapshot()["listed"], 1)

    def test_coalesced_nonresident_action_closes_every_peer_without_snapshot(self):
        self.start(state="0")
        self.ipc("fixture", "draw", "true")
        for _ in range(3):
            self.notify(actions=("default", "Open"))
        self.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["live"] == 3)
        self.assertEqual(self.ipc("notifications", "invoke").stdout.strip(), "true")
        self.wait(lambda s: not s["entries"])

    def test_coalesced_sticky_senders_and_resident_peers_keep_their_contracts(self):
        self.start(state="1")
        critical = self.notify("critical group", timeout=100, hints={"urgency": self.GLib.Variant("y", 2)})
        self.notify("critical group", timeout=100)
        zero = self.notify("zero group", timeout=0)
        self.notify("zero group", timeout=100)
        self.wait(lambda s: len(s["entries"]) == 2)
        time.sleep(.25)
        self.assertEqual(sum(e["live"] for e in self.snapshot()["entries"]), 4)
        self.dbus("CloseNotification", "(u)", (critical,))
        self.dbus("CloseNotification", "(u)", (zero,))
        self.wait(lambda s: sum(e["live"] for e in s["entries"]) == 0)
        self.ipc("dnd", "toggle")
        self.wait(lambda s: not s["busy"] and not s["enabled"])
        self.ipc("fixture", "draw", "true")
        resident = self.notify("resident group", actions=("default", "Open"),
                               hints={"resident": self.GLib.Variant("b", True)})
        self.notify("resident group", actions=("default", "Open"))
        self.wait(lambda s: s["entries"][0]["live"] == 2)
        time.sleep(.05)
        self.assertEqual(self.ipc("notifications", "invoke").stdout.strip(), "true")
        self.wait(lambda s: s["entries"][0]["live"] == 1)
        self.dbus("CloseNotification", "(u)", (resident,))
        self.wait(lambda s: all(e["live"] == 0 for e in s["entries"]))

    def test_seed_reply_cannot_overwrite_explicit_choice_or_replay_get(self):
        (self.root / "delay").write_text("2")
        (self.root / "seed").write_text("false")
        self.start()
        self.wait(lambda s: s["busy"] and not s["loaded"])
        self.ipc("dnd", "toggle")
        self.assertTrue(self.wait(lambda s: s["enabled"])["shown"])
        (self.root / "delay").write_text("0")
        state = self.wait(lambda s: not s["busy"] and s["loaded"])
        self.assertTrue(state["enabled"])
        self.assertEqual((self.root / "runtime/harmony-panel/dnd").read_text(), "1")
        self.assertEqual([call["argv"] for call in self.calls()],
                         [["-n", "default", "0", "dnd-mode"], ["-n", "default", "0", "dnd-mode", "true"]])
        self.assertEqual(self.calls()[1]["state"], "1")

    def test_latest_queue_across_failure_prunes_same_intent_without_retry(self):
        self.start(state="0")
        (self.root / "fail-next").touch()
        (self.root / "delay").write_text(".4")
        self.ipc("dnd", "toggle")
        self.wait(lambda s: s["busy"] and len(self.calls()) == 1)
        self.ipc("dnd", "toggle")
        self.ipc("dnd", "toggle")
        state = self.wait(lambda s: not s["busy"] and bool(s["actionError"]))
        self.assertTrue(state["enabled"])
        self.assertEqual(len(self.calls()), 1)
        self.ipc("dnd", "toggle")
        self.wait(lambda s: not s["busy"] and not s["enabled"] and not s["actionError"])
        self.assertEqual([call["argv"][-1] for call in self.calls()], ["true", "false"])

    def test_history_dismisses_active_and_arrivals_without_removing_history(self):
        self.start(state="1")
        self.notify("held", timeout=150)
        state = self.wait(lambda s: s["entries"] and s["entries"][0]["live"] == 0)
        self.assertEqual(state["unseen"], 1)
        self.notify("critical", timeout=50, hints={"urgency": self.GLib.Variant("y", 2)})
        self.ipc("fixture", "pause", "true")
        self.notify("paused", timeout=100)
        state = self.wait(lambda s: len(s["entries"]) == 3 and all(e["live"] == 0 for e in s["entries"]))
        self.assertEqual({e["summary"] for e in state["entries"]}, {"held", "critical", "paused"})
        self.ipc("fixture", "mapped")
        self.assertEqual(self.snapshot()["unseen"], 0)
        self.ipc("fixture", "pause", "false")
        self.assertEqual(sum(e["live"] for e in self.snapshot()["entries"]), 0)
        self.assertTrue(all(not event["expired"] for event in self.ended()[-2:]))
        self.assertEqual(self.ipc("dnd", "toggle").stdout.strip(), "true")
        self.wait(lambda s: not s["busy"] and not s["enabled"])

    def test_history_dismisses_coalesced_sticky_and_restored_popups_but_new_arrivals_resume(self):
        self.start(state="0")
        self.notify("coalesced", actions=("default", "Open"))
        self.notify("coalesced", actions=("default", "Open"))
        self.notify("critical", hints={"urgency": self.GLib.Variant("y", 2)})
        self.ipc("fixture", "pause", "true")
        state = self.wait(lambda s: len(s["entries"]) == 2 and all(e["live"] == 0 for e in s["entries"]))
        coalesced = next(e for e in state["entries"] if e["summary"] == "coalesced")
        self.assertEqual(coalesced["count"], 2)
        self.assertEqual(coalesced["actions"], [])
        self.ipc("fixture", "pause", "false")
        self.ipc("notifications", "restore")
        self.wait(lambda s: s["restored"] is not None)
        self.ipc("fixture", "pause", "true")
        self.assertIsNone(self.snapshot()["restored"])
        self.ipc("fixture", "pause", "false")
        state = self.snapshot()
        self.assertIsNone(state["restored"])
        self.assertEqual(len(state["entries"]), 2)
        self.notify("after history")
        state = self.wait(lambda s: any(e["summary"] == "after history" and e["live"] == 1 for e in s["entries"]))
        self.assertEqual(sum(e["live"] for e in state["entries"]), 1)

    def test_history_retires_recovered_popup_without_deleting_snapshot_or_replaying_after_restart(self):
        self.start(state="0")
        self.notify("recovered sticky")
        state = self.restart(kill=True)
        recovered = state["entries"][0]
        self.assertTrue(recovered["recoveryPending"])
        self.ipc("fixture", "pause", "true")
        self.ipc("fixture", "pause", "false")
        state = self.snapshot()
        self.assertEqual(len(state["entries"]), 1)
        self.assertFalse(state["entries"][0]["recoveryPending"])
        self.assertEqual(state["ended"], [{"key": recovered["key"], "expired": False}])
        state = self.restart(kill=True)
        self.assertEqual(len(state["entries"]), 1)
        self.assertEqual(state["entries"][0]["summary"], "recovered sticky")
        self.assertFalse(state["entries"][0]["recoveryPending"])

    def test_seed_then_explicit_file_before_metadata_and_latest_queue(self):
        (self.root / "seed").write_text("true")
        self.start()
        self.wait(lambda s: s["loaded"] and s["enabled"])
        self.assertEqual(self.calls()[0]["argv"], ["-n", "default", "0", "dnd-mode"])
        self.assertIsNone(self.calls()[0]["state"])
        (self.root / "delay").write_text(".3")
        self.ipc("dnd", "toggle")
        self.wait(lambda s: s["busy"] and len(self.calls()) == 2)
        self.ipc("dnd", "toggle")
        state = self.wait(lambda s: not s["busy"] and s["enabled"])
        self.assertTrue(state["shown"])
        writes = self.calls()[1:]
        self.assertEqual([call["argv"][-1] for call in writes], ["false", "true"])
        self.assertEqual([call["state"] for call in writes], ["0", "1"])

    def test_failed_get_leaves_off_and_no_file_then_failed_set_keeps_choice_and_clears(self):
        (self.root / "fail").touch()
        self.start()
        self.wait(lambda s: s["loaded"] and not s["busy"])
        self.assertFalse(self.snapshot()["enabled"])
        self.assertFalse((self.root / "runtime/harmony-panel/dnd").exists())
        self.ipc("dnd", "toggle")
        state = self.wait(lambda s: not s["busy"] and bool(s["actionError"]))
        self.assertTrue(state["enabled"])
        self.assertEqual(state["actionError"], "PipeWire DND metadata sync failed.")
        (self.root / "fail").unlink()
        self.ipc("dnd", "toggle")
        self.wait(lambda s: not s["busy"] and not s["actionError"])
        self.assertIn("harmony-panel dnd: metadata get failed: exit", self.logs())
        self.assertIn("private metadata failure", self.logs())

    def test_kept_file_never_reads_metadata(self):
        self.start(state="1")
        self.wait(lambda s: s["loaded"])
        self.assertTrue(self.snapshot()["enabled"])
        self.assertEqual(self.calls(), [])

    def test_metadata_failed_to_start_surfaces_and_set_timeout_keeps_state(self):
        self.start(state="0")
        (self.root / "delay").write_text("4")
        self.ipc("dnd", "toggle")
        state = self.wait(lambda s: not s["busy"] and bool(s["actionError"]))
        self.assertTrue(state["enabled"])
        self.assertIn("timed out", self.logs())
        # Fake the outer executable disappearing, exercising native Process's
        # runningChanged-only FailedToStart path rather than an invented signal.
        fake = self.root / "bin/timeout"
        fake.write_text("#!/missing/private-interpreter\n")
        fake.chmod(0o700)
        self.ipc("dnd", "toggle")
        self.wait(lambda s: not s["busy"] and not s["enabled"])
        self.assertIn("Process failed to start", self.logs())

    def test_reload_retracks_last_generation_without_new_slot_or_time(self):
        self.start(state="0")
        self.notify("reload")
        before = self.wait(lambda s: len(s["entries"]) == 1)["entries"][0]
        source = self.root / "shell.qml"
        source.write_text(source.read_text() + "\n// private reload\n")
        after = self.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["lastGeneration"])["entries"][0]
        self.assertEqual(after["key"], before["key"])
        self.assertEqual(after["received"], before["received"])
        self.assertEqual(after["live"], 1)
        # Read-only snapshots also survive the QML engine replacement.
        self.dbus("CloseNotification", "(u)", (before["key"],))
        self.notify("snapshot", timeout=100, app="notify-send")
        self.ipc("fixture", "draw", "true")
        snapshot = self.wait(lambda s: s["entries"] and s["entries"][0]["live"] == 0)["entries"][0]
        source.write_text(source.read_text().replace("fixtureRevision: 0", "fixtureRevision: 1"))
        after = self.wait(lambda s: s["revision"] == 1 and s["ready"] and s["entries"] and s["entries"][0]["live"] == 0)["entries"][0]
        self.assertEqual(after["received"], snapshot["received"])
        self.assertEqual(after["actions"], [])

    def test_process_restart_recovers_sticky_popup_without_stale_action_authority(self):
        self.start(state="0")
        identifier = self.notify("sticky restart", timeout=0, actions=["default", "Open"])
        before = self.wait(lambda s: len(s["entries"]) == 1)["entries"][0]
        self.process.terminate()
        self.process.wait(timeout=3)
        self.start(state="0")
        after = self.wait(lambda s: len(s["entries"]) == 1)["entries"][0]
        self.assertEqual(after["summary"], before["summary"])
        self.assertEqual(after["received"], before["received"])
        self.assertEqual(after["remaining"], 0)
        self.assertTrue(after["recoveryPending"])
        self.assertEqual(after["live"], 0)
        self.assertEqual(after["actions"], [])
        self.assertLess(after["key"], 0)
        new_id = self.notify("new server notification", timeout=0)
        state = self.wait(lambda s: len(s["entries"]) == 2)
        self.assertNotEqual(after["key"], new_id)
        self.assertTrue(any(e["key"] == after["key"] for e in state["entries"]))

    def test_upgrade_reload_preserves_legacy_memory_without_journal_marker(self):
        self.start(state="0")
        self.notify("legacy live", timeout=0)
        self.ipc("fixture", "draw", "true")
        self.notify("legacy history", timeout=50)
        before = self.wait(lambda s: len(s["entries"]) == 2 and any(e["live"] == 0 for e in s["entries"]))["entries"]
        journal = self.root / "runtime/harmony-notifications.json"
        journal.unlink()
        self.ipc("fixture", "legacyMemory")
        source = self.root / "shell.qml"
        source.write_text(source.read_text().replace("fixtureRevision: 0", "fixtureRevision: 1"))
        after = self.wait(lambda s: s["revision"] == 1 and s["ready"] and len(s["entries"]) == 2)["entries"]
        self.assertEqual([(e["key"], e["received"], e["count"]) for e in after],
                         [(e["key"], e["received"], e["count"]) for e in before])
        self.assertFalse(any(e["recoveryPending"] for e in after))

    def test_restart_dismissed_recovery_stays_history_after_reload_and_restart(self):
        self.start(state="0")
        self.notify("dismiss recovered", actions=("default", "Open"))
        self.wait(lambda s: len(s["entries"]) == 1)
        self.restart(kill=True)
        self.ipc("fixture", "draw", "true")
        self.wait(lambda s: s["entries"][0]["recoveryPending"])
        self.assertEqual(self.ipc("notifications", "invoke").stdout.strip(), "false")
        self.assertEqual(self.ipc("notifications", "restore").stdout.strip(), "false")
        source = self.root / "shell.qml"
        source.write_text(source.read_text().replace("fixtureRevision: 0", "fixtureRevision: 1"))
        state = self.wait(lambda s: s["revision"] == 1 and s["ready"])
        self.assertEqual(len(state["entries"]), 1)
        self.assertTrue(state["entries"][0]["recoveryPending"])
        self.ipc("fixture", "draw", "true")
        time.sleep(.05)
        self.assertEqual(self.ipc("notifications", "dismiss").stdout.strip(), "true")
        state = self.wait(lambda s: not s["entries"][0]["recoveryPending"])
        self.assertEqual(state["ended"], [{"key": state["entries"][0]["key"], "expired": False}])
        self.assertEqual(state["endedWhilePresent"], [True])
        state = self.restart(kill=True)
        self.assertEqual(len(state["entries"]), 1)
        self.assertFalse(state["entries"][0]["recoveryPending"])

    def test_restart_timed_budget_holds_then_expires_without_resurrection(self):
        self.start(state="0")
        self.ipc("fixture", "draw", "true")
        self.notify("timed restart", timeout=2400)
        before = self.wait(lambda s: s["entries"] and 700 < s["entries"][0]["remaining"] < 1100)["entries"][0]
        # A crash may retain at most the last checkpoint's extra second.
        state = self.restart(kill=True)
        recovered = state["entries"][0]
        self.assertTrue(recovered["recoveryPending"])
        self.assertLess(recovered["remaining"], 2400)
        self.assertGreaterEqual(recovered["remaining"], before["remaining"])
        self.assertLessEqual(recovered["remaining"] - before["remaining"], 1100)
        self.ipc("fixture", "draw", "true")
        self.ipc("fixture", "freeze", "true")
        budget = self.snapshot()["entries"][0]["remaining"]
        time.sleep(.2)
        self.assertEqual(self.snapshot()["entries"][0]["remaining"], budget)
        self.ipc("fixture", "freeze", "false")
        state = self.wait(lambda s: not s["entries"][0]["recoveryPending"], timeout=4)
        self.assertEqual(state["ended"], [{"key": recovered["key"], "expired": True}])
        self.assertEqual(state["endedWhilePresent"], [True])
        state = self.restart(kill=True)
        self.assertFalse(state["entries"][0]["recoveryPending"])
        self.assertEqual(state["entries"][0]["remaining"], 0)

    def test_restart_history_transient_exclusion_and_native_id_collision(self):
        self.start(state="0")
        first = self.notify("same content", actions=("default", "Old action"))
        self.notify("transient", hints={"transient": self.GLib.Variant("b", True)})
        self.ipc("fixture", "draw", "true")
        self.notify("history", timeout=100, actions=("default", "Expired action"))
        self.wait(lambda s: len(s["entries"]) == 3 and any(e["summary"] == "history" and e["live"] == 0 for e in s["entries"]))
        state = self.restart()
        self.assertEqual({e["summary"] for e in state["entries"]}, {"same content", "history"})
        self.assertEqual(sum(e["recoveryPending"] for e in state["entries"]), 1)
        self.assertTrue(all(e["key"] < 0 and not e["actions"] and e["live"] == 0 for e in state["entries"]))
        new_id = self.notify("same content", replace=first, actions=("default", "New action"))
        self.assertEqual(new_id, first)
        state = self.wait(lambda s: len(s["entries"]) == 3)
        self.assertEqual(sum(e["live"] for e in state["entries"]), 1)
        self.dbus("CloseNotification", "(u)", (new_id,))
        state = self.wait(lambda s: len(s["entries"]) == 2)
        self.assertTrue(any(e["summary"] == "same content" and e["recoveryPending"] for e in state["entries"]))

    def test_corrupt_or_future_journal_is_preserved_without_content_in_errors(self):
        path = self.root / "runtime/harmony-notifications.json"
        for text in ['{"private-notification-secret":', '{"version":999,"entries":[]}']:
            if self.process is not None:
                self.process.terminate()
                self.process.wait(timeout=3)
            path.write_text(text)
            self.start(state="0")
            self.notify("new arrival")
            self.wait(lambda s: len(s["entries"]) == 1)
            time.sleep(1.1)
            self.assertEqual(path.read_text(), text)
            self.assertIn("recovery read", self.logs())
            self.assertNotIn("private-notification-secret", self.logs())

    def test_recovery_list_removal_and_checkpoint_write_rate(self):
        self.start(state="0")
        identifier = self.notify("cached sticky")
        self.wait(lambda s: len(s["entries"]) == 1)
        journal = self.root / "runtime/harmony-notifications.json"
        modified = journal.stat().st_mtime_ns
        time.sleep(1.2)
        self.assertEqual(journal.stat().st_mtime_ns, modified)
        self.notify("updated sticky", replace=identifier)
        self.wait(lambda s: s["entries"][0]["summary"] == "updated sticky")
        self.assertEqual(json.loads(journal.read_text())["entries"][0]["summary"], "updated sticky")
        self.restart(kill=True)
        self.assertEqual(self.ipc("fixture", "removeFirst").stdout.strip(), "true")
        self.wait(lambda s: not s["entries"])
        self.assertEqual(json.loads(journal.read_text())["entries"], [])
        self.assertEqual(self.restart(kill=True)["entries"], [])

    def test_journal_io_failures_are_reported_without_notification_content(self):
        journal = self.root / "runtime/harmony-notifications.json"
        journal.write_text("private-notification-secret")
        journal.chmod(0)
        try:
            self.start(state="0")
            self.assertIn("recovery read", self.logs())
            self.assertNotIn("private-notification-secret", self.logs())
        finally:
            journal.chmod(0o600)
        self.process.terminate()
        self.process.wait(timeout=3)
        journal.unlink()
        self.start(state="0")
        runtime = self.root / "runtime"
        runtime.chmod(0o500)
        try:
            self.notify("private-notification-secret")
            self.wait(lambda s: len(s["entries"]) == 1)
            self.assertIn("recovery write", self.logs())
            self.assertNotIn("private-notification-secret", self.logs())
        finally:
            runtime.chmod(0o700)

    def test_oversized_pending_keeps_last_checkpoint_and_resumes_after_removal(self):
        self.start(state="0")
        self.notify("last durable", actions=("default", "Old action"))
        self.wait(lambda s: len(s["entries"]) == 1)
        journal = self.root / "runtime/harmony-notifications.json"
        before = journal.read_bytes()
        modified = journal.stat().st_mtime_ns
        identifier = self.notify("oversized pending", body="x" * (4 * 1024 * 1024 // 3 + 1),
                                 actions=("default", "Not durable"))
        state = self.wait(lambda s: len(s["entries"]) == 2)
        self.assertEqual(sum(e["live"] for e in state["entries"]), 2)
        self.assertTrue(any(e["bodyLength"] > 4 * 1024 * 1024 // 3 for e in state["entries"]))
        time.sleep(1.1)
        self.assertEqual(journal.read_bytes(), before)
        self.assertEqual(journal.stat().st_mtime_ns, modified)
        self.assertEqual(self.logs().count("checkpoint capacity exceeded"), 1)
        self.assertIn("newer state is not durable", self.logs())
        self.dbus("CloseNotification", "(u)", (identifier,))
        self.wait(lambda s: len(s["entries"]) == 1)
        self.notify("durability resumed", actions=("default", "Current action"))
        self.wait(lambda s: len(s["entries"]) == 2)
        self.assertEqual({e["summary"] for e in json.loads(journal.read_text())["entries"]},
                         {"last durable", "durability resumed"})
        state = self.restart(kill=True)
        self.assertEqual(len(state["entries"]), 2)
        self.assertTrue(all(e["recoveryPending"] and not e["actions"] and e["live"] == 0 for e in state["entries"]))

    def test_oversized_loaded_journal_is_preserved(self):
        journal = self.root / "runtime/harmony-notifications.json"
        before = b" " * (4 * 1024 * 1024 // 3 + 1)
        journal.write_bytes(before)
        self.start(state="0")
        self.notify("still visible")
        self.wait(lambda s: len(s["entries"]) == 1)
        self.assertEqual(journal.read_bytes(), before)
        self.assertIn("recovery read", self.logs())
        self.assertIn("UTF-16 code units", self.logs())
