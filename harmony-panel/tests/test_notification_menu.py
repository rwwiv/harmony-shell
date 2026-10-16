"""Phase 0 menu routes, using private HOME and fake command boundaries only."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


MENU = Path.home() / ".local/bin/harmony-menu"
BOUNDS = ["--foreground", "--kill-after=1s", "2s"]
ROUTES = [("notifications", verb) for verb in
          ("dismiss", "dismiss-all", "invoke", "restore", "history")] + [("dnd", "toggle")]


class NotificationMenuTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="notification-menu-", dir="/tmp/opencode")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.config = self.root / ".config/quickshell/harmony-panel"
        self.config.mkdir(parents=True)
        self.flag = self.root / ".config/harmony-panel/native-notifications"
        self.flag.parent.mkdir()
        self.runtime = self.root / "runtime"
        self.runtime.mkdir()
        self.log = self.root / "calls"
        self.extension = self.root / ".config/omarchy/extensions/menu.sh"
        self.extension.parent.mkdir(parents=True)
        self.extension.write_text('printf "sourced\\n" >>"$HOME/extension-calls"\n')
        self.env = {key: value for key, value in os.environ.items()
                    if not key.startswith("HARMONY_") and key not in
                    ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "BASH_ENV", "ENV")}
        self.env.update({
            "HOME": str(self.root), "XDG_CONFIG_HOME": str(self.root / ".config"),
            "XDG_RUNTIME_DIR": str(self.runtime), "XDG_STATE_HOME": str(self.root / "state"),
            "XDG_CACHE_HOME": str(self.root / "cache"), "XDG_DATA_HOME": str(self.root / "data"),
            "PATH": str(self.bin), "CALLS": str(self.log),
            "ACK": "true", "STATUS": "0", "TIMEOUT_STATUS": "0",
        })
        self.executable("timeout", '''
if [[ $TIMEOUT_STATUS != 0 ]]; then exit "$TIMEOUT_STATUS"; fi
shift 3
exec "$@"
''')
        self.executable("quickshell", 'printf "%s\\n" "$ACK"\nexit "$STATUS"\n')
        self.executable("makoctl", 'exit "$STATUS"\n')
        for name in ("qs", "systemctl", "hyprctl", "notify-send", "notification-send",
                     "walker", "launch-walker", "harmony-walker", "pgrep", "python3",
                     "dnd-toggle", "toggle-notification-silencing", "dnd-metadata", "wpctl"):
            self.executable(name, "exit 99\n")

    def executable(self, name, body):
        path = self.bin / name
        path.write_text('#!/bin/bash\nprintf "%s\\t" "' + name +
                        '" "$@" >>"$CALLS"\nprintf "\\n" >>"$CALLS"\n' + body)
        path.chmod(0o700)

    def calls(self):
        return [line.split("\t")[:-1] for line in self.log.read_text().splitlines()] if self.log.exists() else []

    def run_menu(self, *args, **env):
        self.log.unlink(missing_ok=True)
        (self.root / "extension-calls").unlink(missing_ok=True)
        result = subprocess.run([str(MENU), *args], env=self.env | env,
                                capture_output=True, text=True, timeout=5)
        self.assertEqual(list(self.runtime.iterdir()), [])
        return result

    def native_command(self, target, verb):
        action = "dismissAll" if verb == "dismiss-all" else verb
        return ["quickshell", "ipc", "--path", str(self.config), "call", "--", target, action]

    def legacy_command(self, target, verb):
        if target == "dnd":
            return ["makoctl", "mode", "-t", "do-not-disturb"]
        return ["makoctl", "dismiss", "--all"] if verb == "dismiss-all" else ["makoctl", verb]

    def assert_route(self, command):
        self.assertEqual(self.calls(), [["timeout", *BOUNDS, *command], command])
        self.assertEqual((self.root / "extension-calls").read_text(), "sourced\n")

    def test_enabled_routes_send_one_exact_bounded_ipc(self):
        self.flag.touch()
        for target, verb in ROUTES:
            for alias in (target, target.upper()):
                with self.subTest(target=alias, verb=verb):
                    result = self.run_menu(alias, verb)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(result.stderr, "")
                    self.assert_route(self.native_command(target, verb))

    def test_absent_flag_routes_to_mako_without_sound_or_state_writes(self):
        for target, verb in ROUTES:
            if verb == "history":
                continue
            for alias in (target, target.upper()):
                with self.subTest(target=alias, verb=verb):
                    result = self.run_menu(alias, verb)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assert_route(self.legacy_command(target, verb))
        self.assertFalse(self.flag.exists())
        self.assertEqual(list(self.flag.parent.iterdir()), [])

    def test_legacy_history_is_unavailable_without_any_command(self):
        result = self.run_menu("notifications", "history")
        self.assertEqual(result.returncode, 2)
        self.assertIn("history is unavailable under mako", result.stderr)
        self.assertEqual(self.calls(), [])
        self.assertEqual((self.root / "extension-calls").read_text(), "sourced\n")

    def test_native_bad_ack_and_failures_never_retry_fallback_or_cold_start(self):
        self.flag.touch()
        cases = [(ack, "0") for ack in ("false", "", "TRUE", "true extra", " true", "true\nfalse")]
        cases += [("true", status) for status in ("1", "2", "124", "127", "137", "255")]
        for target, verb in ROUTES:
            for ack, status in cases:
                with self.subTest(target=target, verb=verb, ack=ack, status=status):
                    result = self.run_menu(target, verb, ACK=ack, STATUS=status)
                    self.assertEqual(result.returncode, 2)
                    self.assertIn(f"harmony-menu: {target} ", result.stderr)
                    self.assertIn("not retried", result.stderr)
                    self.assertLess(len(result.stderr), 1200)
                    self.assert_route(self.native_command(target, verb))

    def test_native_diagnostic_bounds_untrusted_ack(self):
        self.flag.touch()
        result = self.run_menu("notifications", "invoke", ACK="x" * 10000)
        self.assertEqual(result.returncode, 2)
        self.assertIn("not acknowledged; not retried", result.stderr)
        self.assertLess(len(result.stderr), 1200)
        self.assert_route(self.native_command("notifications", "invoke"))

    def test_timeout_failure_is_visible_without_dispatch_or_fallback(self):
        for native in (False, True):
            if native:
                self.flag.touch()
            for target, verb in ROUTES:
                if not native and verb == "history":
                    continue
                with self.subTest(native=native, target=target, verb=verb):
                    result = self.run_menu(target, verb, TIMEOUT_STATUS="124")
                    self.assertEqual(result.returncode, 2 if native else 124)
                    if native:
                        self.assertIn("status 124", result.stderr)
                        self.assertIn("not retried", result.stderr)
                    command = self.native_command(target, verb) if native else self.legacy_command(target, verb)
                    self.assertEqual(self.calls(), [["timeout", *BOUNDS, *command]])

    def test_legacy_preserves_command_failure_status(self):
        for target, verb in ROUTES:
            if verb == "history":
                continue
            for status in ("1", "7", "124", "127", "137", "255"):
                with self.subTest(target=target, verb=verb, status=status):
                    result = self.run_menu(target, verb, STATUS=status)
                    self.assertEqual(result.returncode, int(status))
                    self.assert_route(self.legacy_command(target, verb))

    def test_invalid_vectors_reject_before_extensions_or_any_helper(self):
        for native in (False, True):
            if native:
                self.flag.touch()
            for target in ("notifications", "NOTIFICATIONS", "dnd", "DND"):
                valid = "dismiss" if target.lower() == "notifications" else "toggle"
                vectors = [(), ("",), ("unknown",), (valid.upper(),), (valid, "extra"),
                           (valid, ""), ("--help",), ("dismissAll",), ("$(touch nope)",)]
                for args in vectors:
                    with self.subTest(native=native, target=target, args=args):
                        result = self.run_menu(target, *args)
                        self.assertEqual(result.returncode, 2)
                        self.assertIn("Usage: harmony-menu " + target.lower(), result.stderr)
                        self.assertEqual(self.calls(), [])
                        self.assertFalse((self.root / "extension-calls").exists())

    def test_home_flag_controls_routing_not_alternate_xdg_config(self):
        alternate = self.root / "alternate/harmony-panel"
        alternate.mkdir(parents=True)
        (alternate / "native-notifications").touch()
        result = self.run_menu("dnd", "toggle", XDG_CONFIG_HOME=str(alternate.parent))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assert_route(self.legacy_command("dnd", "toggle"))
        self.flag.touch()
        result = self.run_menu("dnd", "toggle", XDG_CONFIG_HOME=str(alternate.parent))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assert_route(self.native_command("dnd", "toggle"))
        self.flag.unlink()
        result = self.run_menu("dnd", "toggle")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assert_route(self.legacy_command("dnd", "toggle"))


if __name__ == "__main__":
    unittest.main()
