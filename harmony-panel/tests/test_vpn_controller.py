"""Exit-route identity/readback regressions against the real controller, fake CLI."""

import unittest

import test_vpn_monitor as base
from test_vpn_monitor import vpn


class ExitControllerTests(base.TailscaleTests):
    def test_reused_address_rejects_original_identity(self):
        self.fake.data["status"]["BackendState"] = "Running"
        self.fake.data["status"]["Peer"]["peer-key"]["ID"] = "replacement"
        self.controller.act({"action": "exit-node", "value": "100.64.0.2",
                             "exitNodeId": "node1", "profile": "one", "requestId": 1})
        self.assertEqual(self.controller.action_error, "invalid-request")
        self.assertFalse(any(call[1] == "set" for call in self.fake.calls))

    def test_failed_disable_and_enable_keep_observed_routing(self):
        self.fake.data["status"]["BackendState"] = "Running"
        self.fake.data["prefs"]["exit-node"] = "100.64.0.2"
        self.fake.ignore_write = True
        self.action("exit-node", "")
        self.assertEqual(self.controller.snapshot["exitNode"], "100.64.0.2")
        self.assertEqual(self.controller.action_error, "unconfirmed")
        self.fake.data["prefs"]["exit-node"] = ""
        self.action("exit-node", "100.64.0.2")
        self.assertEqual(self.controller.snapshot["exitNode"], "")
        self.assertEqual(self.controller.action_error, "unconfirmed")

    def test_target_disappears_during_handoff_prevents_write(self):
        original = self.controller.collect
        reads = 0

        def collect():
            nonlocal reads
            reads += 1
            if reads == 2:
                self.fake.data["status"]["Peer"] = {}
            return original()

        self.controller.collect = collect
        self.controller.act({"action": "exit-node", "value": "100.64.0.2",
                             "exitNodeId": "node1", "profile": "one", "requestId": 1})
        self.assertEqual(self.controller.action_error, "invalid-request")
        self.assertFalse(any(call[1] == "set" for call in self.fake.calls))

    def test_duplicate_inventory_is_unknown_not_arbitrary_identity(self):
        peer = self.fake.data["status"]["Peer"]["peer-key"]
        self.fake.data["status"]["Peer"]["duplicate"] = dict(peer)
        with self.assertRaises(vpn.Failure):
            self.controller.collect()

    def test_replaced_identity_during_write_is_not_confirmed_success(self):
        original = self.fake

        def runner(argv, **kwargs):
            result = original(argv, **kwargs)
            if argv[1] == "set":
                self.fake.data["status"]["Peer"]["peer-key"]["ID"] = "replacement"
            return result

        self.controller.runner = runner
        self.controller.act({"action": "exit-node", "value": "100.64.0.2",
                             "exitNodeId": "node1", "profile": "one", "requestId": 1})
        self.assertEqual(self.controller.action_error, "unconfirmed")


if __name__ == "__main__":
    unittest.main()
