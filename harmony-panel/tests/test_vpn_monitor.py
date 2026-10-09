"""Tailscale normalization and action contracts; no real networking commands."""

import contextlib
import copy
import importlib.util
import io
import json
import os
import selectors
import subprocess
import tempfile
import unittest
from pathlib import Path

PANEL = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("vpn_monitor", PANEL / "vpn_monitor.py")
vpn = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(vpn)


def fixture():
    return {
        "status": {
            "BackendState": "Stopped",
            "HaveNodeKey": True,
            "TailscaleIPs": ["100.64.0.1"],
            "CurrentTailnet": {"Name": "example.test"},
            "Health": [],
            "AuthURL": "https://secret.invalid/token",
            "Peer": {
                "peer-key": {
                    "ID": "node1",
                    "HostName": "gateway",
                    "Online": True,
                    "ExitNodeOption": True,
                    "TailscaleIPs": ["100.64.0.2"],
                },
                "offline": {
                    "ID": "node2",
                    "HostName": "offline",
                    "Online": False,
                    "ExitNodeOption": True,
                    "TailscaleIPs": ["100.64.0.3"],
                },
            },
        },
        "prefs": {
            "accept-dns": True,
            "accept-routes": False,
            "exit-node-allow-lan-access": False,
            "exit-node": "",
        },
        "accounts": [
            {
                "id": "one",
                "account": "demo@example.test",
                "tailnet": "example.test",
                "selected": True,
            },
            {
                "id": "two",
                "account": "other@example.test",
                "tailnet": "other.test",
                "selected": False,
            },
        ],
    }


class FakeCLI:
    def __init__(self):
        self.data = fixture()
        self.calls = []
        self.failure = None
        self.write_error = ""
        self.ignore_write = False

    def __call__(self, argv, **kwargs):
        assert kwargs["timeout"] == vpn.TIMEOUT
        assert argv[0] == "tailscale"
        self.calls.append(argv)
        if self.failure:
            raise self.failure
        action = argv[1]
        payload = ""
        if action == "status":
            payload = self.data["status"]
        elif action == "get":
            payload = self.data["prefs"]
        elif argv[1:] == ["switch", "--list", "--json"]:
            payload = self.data["accounts"]
        elif not self.ignore_write:
            if action in ("up", "down"):
                self.data["status"]["BackendState"] = (
                    "Running" if action == "up" else "Stopped"
                )
            elif action == "set":
                key, value = argv[2][2:].split("=", 1)
                self.data["prefs"][key] = (
                    value == "true" if value in ("true", "false") else value
                )
            elif action == "switch":
                for row in self.data["accounts"]:
                    row["selected"] = row["id"] == argv[2]
        if self.write_error and action in ("up", "down", "set"):
            return subprocess.CompletedProcess(argv, 1, "", self.write_error)
        return subprocess.CompletedProcess(argv, 0, json.dumps(payload), "")


class TailscaleTests(unittest.TestCase):
    def setUp(self):
        self.fake = FakeCLI()
        self.controller = vpn.Controller(self.fake)
        self.errors = io.StringIO()
        self.redirect = contextlib.redirect_stderr(self.errors)
        self.redirect.__enter__()
        self.addCleanup(self.redirect.__exit__, None, None, None)

    def action(self, action, value, profile="one"):
        self.controller.act(
            {
                "action": action,
                "value": value,
                "profile": profile,
                "requestId": self.controller.request_id + 1,
            }
        )

    def test_poll_is_read_only_and_excludes_authentication_and_non_exit_peers(self):
        self.controller.poll()
        self.assertTrue(self.controller.snapshot["canToggle"])
        self.assertEqual(self.controller.snapshot["ips"], ["100.64.0.1"])
        self.assertNotIn("secret", json.dumps(self.controller.snapshot))
        self.assertEqual(
            self.fake.calls,
            [
                ["tailscale", "switch", "--list", "--json"],
                ["tailscale", "status", "--json"],
                ["tailscale", "get", "--json"],
                ["tailscale", "switch", "--list", "--json"],
            ],
        )

    def test_setup_states_and_unknown_profiles_disable_toggle(self):
        for state in vpn.STATES:
            with self.subTest(state=state):
                self.fake.data["status"]["BackendState"] = state
                snap = self.controller.collect()
                self.assertEqual(snap["canToggle"], state in ("Running", "Stopped"))
        self.fake.data["accounts"] = []
        self.assertFalse(self.controller.collect()["canToggle"])

    def test_malformed_status_preferences_accounts_are_rejected(self):
        for section, key, values in [
            ("status", "BackendState", [None, 1.5, [], "FutureState"]),
            ("status", "Peer", [False, []]),
            ("status", "Health", [False, [1]]),
            ("status", "TailscaleIPs", [["invalid"], [None], [1.5]]),
            ("prefs", "accept-dns", [None, 1, "true"]),
            ("prefs", "exit-node", [None, 1.5]),
        ]:
            for value in values:
                with self.subTest(section=section, key=key, value=value):
                    self.fake.data = fixture()
                    self.fake.data[section][key] = value
                    with self.assertRaises(vpn.Failure):
                        self.controller.collect()
        for rows in (
            None,
            {},
            [None],
            [{}],
            [{"id": "-bad", "selected": True}],
            [dict(fixture()["accounts"][0]), dict(fixture()["accounts"][0])],
        ):
            with self.assertRaises(vpn.Failure):
                vpn.accounts(rows)

    def test_no_address_and_health_warning_remain_explicit(self):
        self.fake.data["status"]["TailscaleIPs"] = []
        self.fake.data["status"]["Health"] = [
            "private diagnostic https://secret.invalid"
        ]
        snap = self.controller.collect()
        self.assertEqual(snap["ips"], [])
        self.assertTrue(snap["health"])
        self.assertNotIn("private", json.dumps(snap))

    def test_connect_disconnect_are_bare_and_confirmed(self):
        self.action("enabled", True)
        self.assertEqual(self.controller.snapshot["tailscale"], "connected")
        self.action("enabled", False)
        self.assertEqual(self.controller.snapshot["tailscale"], "disconnected")
        self.assertIn(["tailscale", "up"], self.fake.calls)
        self.assertIn(["tailscale", "down"], self.fake.calls)
        self.assertEqual(self.controller.action_error, "")

    def test_each_preference_preserves_other_preferences(self):
        for action, value, normalized in [
            ("exit-node", "100.64.0.2", "exitNode"),
            ("exit-node-allow-lan-access", True, "allowLan"),
            ("accept-dns", False, "acceptDns"),
            ("accept-routes", True, "acceptRoutes"),
            ("exit-node", "", "exitNode"),
        ]:
            before = copy.deepcopy(self.fake.data["prefs"])
            self.action(action, value)
            self.assertEqual(self.controller.action_error, "")
            self.assertEqual(self.controller.snapshot[normalized], value)
            before[action] = value
            self.assertEqual(before, self.fake.data["prefs"])

    def test_offline_arbitrary_exit_and_invalid_requests_never_write(self):
        for action, value in [
            ("exit-node", "100.64.0.3"),
            ("exit-node", "$(touch bad)"),
            ("switch", "--help"),
            ("accept-dns", 1),
            ("ssh", True),
            ("exit-node-allow-lan-access", True),
        ]:
            self.action(action, value)
            self.assertEqual(self.controller.action_error, "invalid-request")
        self.assertTrue(
            all(call[1] in ("status", "get", "switch") for call in self.fake.calls)
        )
        self.assertTrue(
            all(
                call[2:] == ["--list", "--json"]
                for call in self.fake.calls
                if call[1] == "switch"
            )
        )

    def test_login_cannot_run_up(self):
        self.fake.data["status"]["BackendState"] = "NeedsLogin"
        self.action("enabled", True)
        self.assertEqual(self.controller.action_error, "setup-required")
        self.assertNotIn(["tailscale", "up"], self.fake.calls)

    def test_saved_profile_without_node_key_cannot_run_up(self):
        self.fake.data["status"]["HaveNodeKey"] = False
        self.action("enabled", True)
        self.assertEqual(self.controller.action_error, "setup-required")
        self.assertNotIn(["tailscale", "up"], self.fake.calls)

    def test_saved_account_switch_and_stale_generation(self):
        self.action("switch", "two")
        self.assertEqual(self.controller.snapshot["profile"], "two")
        self.action("accept-dns", False)
        self.assertEqual(self.controller.action_error, "profile-changed")
        self.assertNotIn(["tailscale", "set", "--accept-dns=false"], self.fake.calls)

    def test_profile_change_during_read_prevents_snapshot(self):
        original = self.fake

        def runner(argv, **kwargs):
            if argv[1] == "get":
                for row in original.data["accounts"]:
                    row["selected"] = not row["selected"]
            return original(argv, **kwargs)

        controller = vpn.Controller(runner)
        controller.poll()
        self.assertIsNone(controller.snapshot)
        self.assertEqual(controller.error, "profile-changed")

    def test_failed_poll_retains_last_snapshot_and_sanitizes_errors(self):
        self.controller.poll()
        previous = self.controller.snapshot
        for error, code in [
            (FileNotFoundError(), "not-installed"),
            (PermissionError(), "permission-denied"),
            (subprocess.TimeoutExpired("secret", 4), "timeout"),
            (OSError("secret"), "command-failed"),
        ]:
            self.fake.failure = error
            self.controller.poll()
            self.assertIs(self.controller.snapshot, previous)
            self.assertEqual(self.controller.error, code)
        self.assertNotIn("secret", self.errors.getvalue())

    def test_write_failure_readback_and_permission_reason(self):
        self.fake.write_error = "access denied: https://secret.invalid/token"
        self.action("accept-dns", False)
        self.assertFalse(self.controller.snapshot["acceptDns"])
        self.assertEqual(self.controller.action_error, "permission-denied")
        self.assertNotIn("secret", self.errors.getvalue())

    def test_unconfirmed_write_is_not_optimistic(self):
        self.fake.ignore_write = True
        self.action("enabled", True)
        self.assertEqual(self.controller.snapshot["tailscale"], "disconnected")
        self.assertEqual(self.controller.action_error, "unconfirmed")

    def test_nonzero_status_accepts_only_documented_setup_states(self):
        for state, accepted in [
            ("Stopped", True),
            ("NeedsLogin", True),
            ("Running", False),
        ]:
            controller = vpn.Controller(
                lambda *args, state=state, **kwargs: subprocess.CompletedProcess(
                    [], 1, json.dumps({"BackendState": state}), ""
                )
            )
            if accepted:
                self.assertEqual(
                    controller.run(["status", "--json"])["BackendState"], state
                )
            else:
                with self.assertRaises(vpn.Failure):
                    controller.run(["status", "--json"])

    def test_real_process_fake_path_serializes_json_lines(self):
        with tempfile.TemporaryDirectory(
            prefix="tailscale-cli-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            fake = root / "tailscale"
            fake.write_text(
                "#!/usr/bin/python3\nimport json,sys\nfrom pathlib import Path\np=Path(__file__).with_name('state.json')\ns=json.loads(p.read_text())\na=sys.argv[1:]\nwith p.with_name('calls.jsonl').open('a') as f: f.write(json.dumps(a)+'\\n')\nif a[0]=='status': print(json.dumps(s['status']))\nelif a[0]=='get': print(json.dumps(s['prefs']))\nelif a==['switch','--list','--json']: print(json.dumps(s['accounts']))\nelif a[0]=='set':\n k,v=a[1][2:].split('=',1); s['prefs'][k]=v=='true' if v in ('true','false') else v; p.write_text(json.dumps(s))\nelse: sys.exit(9)\n"
            )
            fake.chmod(0o700)
            (root / "state.json").write_text(json.dumps(fixture()))
            with subprocess.Popen(
                ["python3", "-B", str(PANEL / "vpn_monitor.py")],
                env=os.environ | {"PATH": str(root)},
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                executable="/usr/bin/python3",
            ) as process:
                selector = selectors.DefaultSelector()
                selector.register(process.stdout, selectors.EVENT_READ)

                def read():
                    self.assertTrue(selector.select(10), "helper response deadline")
                    return json.loads(process.stdout.readline())

                try:
                    self.assertEqual(read()["snapshot"]["profile"], "one")
                    process.stdin.write(
                        json.dumps(
                            {
                                "action": "accept-dns",
                                "value": False,
                                "profile": "one",
                                "requestId": 1,
                            }
                        )
                        + "\n"
                    )
                    process.stdin.flush()
                    response = read()
                    self.assertFalse(response["snapshot"]["acceptDns"])
                    self.assertEqual(response["requestId"], 1)
                    process.stdin.close()
                    self.assertEqual(process.wait(timeout=5), 0)
                finally:
                    selector.close()
                    if process.poll() is None:
                        process.kill()
                        process.wait()
            calls = [
                json.loads(line)
                for line in (root / "calls.jsonl").read_text().splitlines()
            ]
            self.assertEqual(
                [call for call in calls if call[0] == "set"],
                [["set", "--accept-dns=false"]],
            )


if __name__ == "__main__":
    unittest.main()
