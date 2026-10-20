"""Native menu routes, using private HOME and fake command boundaries only."""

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
        self.config = self.root / ".config/quickshell/panel.qml"
        self.config.parent.mkdir(parents=True)
        self.service_marker = self.root / ".config/harmony-panel/notification-service"
        self.service_marker.parent.mkdir()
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
        for name in ("makoctl", "qs", "systemctl", "hyprctl", "notify-send", "notification-send",
                     "walker", "launch-walker", "harmony-walker", "pgrep", "python3",
                      "dnd-toggle", "toggle-notification-silencing", "dnd-metadata", "wpctl",
                      "pw-metadata", "pkill"):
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

    def assert_route(self, command):
        self.assertEqual(self.calls(), [["timeout", *BOUNDS, *command], command])
        self.assertEqual((self.root / "extension-calls").read_text(), "sourced\n")

    def test_default_routes_send_one_exact_bounded_ipc_without_enable_file(self):
        for target, verb in ROUTES:
            for alias in (target, target.upper()):
                with self.subTest(target=alias, verb=verb):
                    result = self.run_menu(alias, verb)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(result.stderr, "")
                    self.assert_route(self.native_command(target, verb))
        self.assertEqual(list(self.service_marker.parent.iterdir()), [])

    def test_service_routes_go_directly_to_notification_owner_not_panel(self):
        self.service_marker.touch()
        for target, verb in ROUTES:
            with self.subTest(target=target, verb=verb):
                result = self.run_menu(target, verb)
                self.assertEqual(result.returncode, 0, result.stderr)
                command = self.native_command(target, verb)
                command[3] = str(self.config.parent / "notifications.qml")
                self.assert_route(command)

    def test_dnd_toggle_and_toggle_notification_silencing_make_one_service_call(self):
        self.service_marker.touch()
        (self.bin / "bash").symlink_to("/bin/bash")
        (self.bin / "harmony-menu").symlink_to(MENU)
        command = self.native_command("dnd", "toggle")
        command[3] = str(self.config.parent / "notifications.qml")
        for name in ("dnd-toggle", "toggle-notification-silencing"):
            for status, expected in (("0", 0), ("17", 2)):
                with self.subTest(script=name, status=status):
                    self.log.unlink(missing_ok=True)
                    (self.root / "extension-calls").unlink(missing_ok=True)
                    result = subprocess.run(
                        [str(MENU.parent / name)], env=self.env | {"STATUS": status},
                        capture_output=True, text=True, timeout=5)
                    self.assertEqual(result.returncode, expected, result.stderr)
                    self.assert_route(command)

    def test_live_hyprland_config_has_no_makoctl_or_toggle_dnd_binding(self):
        for name in ("defaults/bindings/utilities.lua", "bindings/bindings.lua"):
            path = Path.home() / ".config/hypr" / name
            with self.subTest(path=path):
                if not path.exists():
                    self.skipTest(f"missing {path}")
                text = path.read_text()
                self.assertNotIn("makoctl", text)
                self.assertNotIn("toggle-dnd", text)

    def test_native_bad_ack_and_failures_never_retry_fallback_or_cold_start(self):
        cases = [(ack, "0") for ack in ("false", "", "TRUE", "true extra", " true", "true ", "true\nfalse")]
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
        result = self.run_menu("notifications", "invoke", ACK="x" * 10000)
        self.assertEqual(result.returncode, 2)
        self.assertIn("not acknowledged; not retried", result.stderr)
        self.assertLess(len(result.stderr), 1200)
        self.assert_route(self.native_command("notifications", "invoke"))

    def test_timeout_failure_is_visible_without_dispatch_or_fallback(self):
        for service in (False, True):
            if service:
                self.service_marker.touch()
            for target, verb in ROUTES:
                with self.subTest(service=service, target=target, verb=verb):
                    result = self.run_menu(target, verb, TIMEOUT_STATUS="124")
                    self.assertEqual(result.returncode, 2)
                    self.assertIn("status 124", result.stderr)
                    self.assertIn("not retried", result.stderr)
                    command = self.native_command(target, verb)
                    if service:
                        command[3] = str(self.config.parent / "notifications.qml")
                    self.assertEqual(self.calls(), [["timeout", *BOUNDS, *command]])

    def test_invalid_vectors_reject_before_extensions_or_any_helper(self):
        for service in (False, True):
            if service:
                self.service_marker.touch()
            for target in ("notifications", "NOTIFICATIONS", "dnd", "DND"):
                valid = "dismiss" if target.lower() == "notifications" else "toggle"
                vectors = [(), ("",), ("unknown",), (valid.upper(),), (valid, "extra"),
                           (valid, ""), ("--help",), ("dismissAll",), ("$(touch nope)",)]
                for args in vectors:
                    with self.subTest(service=service, target=target, args=args):
                        result = self.run_menu(target, *args)
                        self.assertEqual(result.returncode, 2)
                        self.assertIn("Usage: harmony-menu " + target.lower(), result.stderr)
                        self.assertEqual(self.calls(), [])
                        self.assertFalse((self.root / "extension-calls").exists())

    def test_home_service_marker_controls_routing_not_alternate_xdg_config(self):
        alternate = self.root / "alternate/harmony-panel"
        alternate.mkdir(parents=True)
        (alternate / "notification-service").touch()
        result = self.run_menu("dnd", "toggle", XDG_CONFIG_HOME=str(alternate.parent))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assert_route(self.native_command("dnd", "toggle"))
        self.service_marker.touch()
        result = self.run_menu("dnd", "toggle", XDG_CONFIG_HOME=str(alternate.parent))
        self.assertEqual(result.returncode, 0, result.stderr)
        command = self.native_command("dnd", "toggle")
        command[3] = str(self.config.parent / "notifications.qml")
        self.assert_route(command)
        self.service_marker.unlink()
        result = self.run_menu("dnd", "toggle")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assert_route(self.native_command("dnd", "toggle"))


if __name__ == "__main__":
    unittest.main()
