"""Scalar observer races in a real QS engine, without a notification owner."""

import json
import subprocess

from test_notifications_native import NotificationsNativeTests


class NotificationStatusTests(NotificationsNativeTests):
    # Reuse only the private fixture and helpers, not its backend test methods.
    def start_observer(self):
        (self.root / "shell.qml").write_text('''import Quickshell
import Quickshell.Io
Scope {
    NotificationStatus { id: observer; active: false }
    IpcHandler {
        target: "fixture"
        function apply(value: string, fromSignal: bool): bool { return observer.applyStatus(value, fromSignal); }
        function unavailable(): bool { observer.unavailable(); return true; }
        function acknowledge(): bool { observer.acknowledgedContext = observer.contextJson; return true; }
        function snapshot(): string {
            return JSON.stringify({ready: observer.ready, epoch: observer.epoch, unseen: observer.unseen,
                contextSynced: observer.contextSynced, enabled: observer.dndState.enabled,
                noEntries: observer.entries === undefined, pending: observer.queued.length});
        }
    }
}
''')
        self.log = (self.root / "quickshell.log").open("a+")
        self.addCleanup(self.log.close)
        self.process = subprocess.Popen(["quickshell", "--path", str(self.root)], env=self.env,
                                        stdout=self.log, stderr=subprocess.STDOUT)
        self.children.append(self.process)
        self.wait(lambda state: state["noEntries"])

    def apply(self, epoch="service", revision=1, unseen=3, from_signal=True):
        value = {"epoch": epoch, "revision": revision, "ready": True, "unseen": unseen,
                 "historyShown": False, "dnd": {"enabled": False, "shown": False, "loaded": True,
                 "busy": False, "actionError": "", "errorText": "", "soundSyncFailed": False}}
        self.assertEqual(self.ipc("fixture", "apply", json.dumps(value), str(from_signal).lower()).stdout.strip(), "true")

    def test_observer_query_waits_for_confirmed_signal_subscription(self):
        self.start_observer()
        self.apply(from_signal=False)
        self.assertFalse(self.snapshot()["ready"])
        self.assertEqual(self.snapshot()["unseen"], 0)
        self.apply()
        self.assertTrue(self.snapshot()["ready"])
        self.assertEqual(self.snapshot()["unseen"], 3)

    def test_observer_delayed_query_cannot_roll_back_a_signal_or_restart_epoch(self):
        self.start_observer()
        self.apply(revision=3, unseen=5)
        self.apply(revision=2, unseen=1, from_signal=False)
        self.assertEqual(self.snapshot()["unseen"], 5)
        self.apply(epoch="new", unseen=0)
        self.apply(revision=4, unseen=9, from_signal=False)
        self.assertEqual(self.snapshot()["epoch"], "new")
        self.assertEqual(self.snapshot()["unseen"], 0)

    def test_observer_disconnect_invalidates_badge_context_and_dnd(self):
        self.start_observer()
        self.apply()
        self.ipc("fixture", "acknowledge")
        self.assertTrue(self.snapshot()["contextSynced"])
        self.ipc("fixture", "unavailable")
        state = self.snapshot()
        self.assertFalse(state["ready"])
        self.assertFalse(state["contextSynced"])
        self.assertEqual(state["unseen"], 0)
        self.assertEqual(state["pending"], 0)
        self.assertIsNone(state["enabled"])


def load_tests(loader, _tests, _pattern):
    # The inherited helper class has a substantial independent backend suite.
    # This module intentionally runs only its three observer scenarios.
    return loader.loadTestsFromNames([
        f"{__name__}.NotificationStatusTests.{name}"
        for name in NotificationStatusTests.__dict__ if name.startswith("test_observer_")
    ])
