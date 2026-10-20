"""Session-only native state, using the existing per-test private-bus fixture."""

import unittest

import test_notifications_native as native


class NotificationSessionTests(unittest.TestCase):
    def setUp(self):
        self.fixture = native.NotificationsNativeTests(methodName="runTest")
        self.addCleanup(self.fixture.doCleanups)
        self.fixture.setUp()
        self.fixture.startup = self.fixture.startup.replace(
            "memory: notificationMemory",
            """memory: notificationMemory
            sessionOnly: true
            IpcHandler {
                target: "sessionFixture"
                function hasJournal(): bool { return notifications.journal !== null; }
                function invokeKey(key: int): bool {
                    return notifications.invokeEntry(notifications.entries.find(e => e.key === key));
                }
            }""")
        self.journal = self.fixture.root / "runtime/harmony-notifications.json"

    def assert_no_journal(self):
        self.assertEqual(self.fixture.ipc("sessionFixture", "hasJournal").stdout.strip(), "false")
        self.assertNotIn("recovery read", self.fixture.logs())
        self.assertNotIn("recovery write", self.fixture.logs())

    def test_fresh_history_is_capped_without_creating_a_journal(self):
        f = self.fixture
        self.assertEqual(f.start(state="1")["entries"], [])
        for index in range(55):
            f.notify(f"history {index}", timeout=30)
        state = f.wait(lambda s: len(s["entries"]) == 50 and all(e["live"] == 0 for e in s["entries"]))
        self.assertEqual({e["summary"] for e in state["entries"]},
                         {f"history {index}" for index in range(5, 55)})
        self.assertTrue(all(not e["actions"] and not e["recoveryPending"] for e in state["entries"]))
        self.assertFalse(self.journal.exists())
        self.assert_no_journal()

    def test_existing_corrupt_journal_is_never_loaded_or_modified(self):
        f = self.fixture
        original = b'{"private-notification-secret":'
        self.journal.write_bytes(original)
        before = self.journal.stat()
        self.assertEqual(f.start(state="1")["entries"], [])
        f.notify("new history", timeout=30)
        f.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["live"] == 0)
        f.restart(kill=True)
        self.assertEqual(f.snapshot()["entries"], [])
        after = self.journal.stat()
        self.assertEqual((after.st_ino, after.st_size, after.st_mtime_ns, after.st_atime_ns),
                         (before.st_ino, before.st_size, before.st_mtime_ns, before.st_atime_ns))
        self.assertEqual(self.journal.read_bytes(), original)
        self.assert_no_journal()

    def test_process_death_loses_history_and_native_action_authority(self):
        f = self.fixture
        f.start(state="1")
        f.notify("old history", timeout=30, actions=("default", "Expired"))
        f.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["live"] == 0)
        old_id = f.notify("old live", actions=("default", "Old"))
        f.wait(lambda s: len(s["entries"]) == 2 and s["entries"][0]["live"] == 1)
        self.assertEqual(f.restart(kill=True)["entries"], [])
        self.assertEqual(f.ipc("sessionFixture", "invokeKey", str(old_id)).stdout.strip(), "false")
        self.assertEqual(f.ipc("notifications", "restore").stdout.strip(), "false")
        new_id = f.notify("new live", replace=old_id, actions=("default", "New"))
        state = f.wait(lambda s: len(s["entries"]) == 1)
        self.assertEqual(state["entries"][0]["actions"], [{"identifier": "default", "text": "New"}])
        self.assertEqual(f.ipc("sessionFixture", "invokeKey", str(new_id)).stdout.strip(), "true")
        f.wait(lambda s: not s["entries"])
        self.assertFalse(self.journal.exists())
        self.assert_no_journal()

    def test_qml_reload_keeps_history_and_live_native_actions(self):
        f = self.fixture
        f.start(state="1")
        history_id = f.notify("reload history", timeout=30, actions=("default", "Expired"))
        f.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["live"] == 0)
        live_id = f.notify("reload live", actions=("default", "Open"))
        before = f.wait(lambda s: len(s["entries"]) == 2)["entries"]
        source = f.root / "shell.qml"
        source.write_text(source.read_text().replace("fixtureRevision: 0", "fixtureRevision: 1"))
        after = f.wait(lambda s: s["revision"] == 1 and s["ready"] and len(s["entries"]) == 2)["entries"]
        self.assertEqual([(e["key"], e["received"], e["count"], e["live"]) for e in after],
                         [(e["key"], e["received"], e["count"], e["live"]) for e in before])
        self.assertTrue(next(e for e in after if e["key"] == live_id)["lastGeneration"])
        self.assertEqual(f.ipc("sessionFixture", "invokeKey", str(history_id)).stdout.strip(), "false")
        self.assertEqual(f.ipc("sessionFixture", "invokeKey", str(live_id)).stdout.strip(), "true")
        f.wait(lambda s: len(s["entries"]) == 1 and s["entries"][0]["key"] == history_id)
        self.assertFalse(self.journal.exists())
        self.assert_no_journal()


if __name__ == "__main__":
    unittest.main()
