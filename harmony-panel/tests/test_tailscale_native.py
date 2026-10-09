"""Production QML + Python controller with fake CLI, no visible windows or network writes."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from test_vpn_monitor import fixture

PANEL = Path(__file__).resolve().parents[1]


class TailscaleNativeTests(unittest.TestCase):
    def test_confirmed_pending_failure_and_account_lifecycle(self):
        executable = shutil.which("quickshell")
        if not executable:
            self.skipTest("Quickshell unavailable")
        with tempfile.TemporaryDirectory(
            prefix="ts-native-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            for name in ("VpnState.qml", "VpnExitSelection.qml", "Vpn.js", "vpn_monitor.py"):
                shutil.copy2(PANEL / name, root / name)
            (root / "runtime").mkdir(mode=0o700)
            (root / "bin").mkdir()
            (root / "state.json").write_text(json.dumps(fixture()))
            fake = root / "bin" / "tailscale"
            fake.write_text("""#!/usr/bin/python3
import json, sys, time
from pathlib import Path
p = Path(__file__).parents[1] / "state.json"
s = json.loads(p.read_text())
a = sys.argv[1:]
with p.with_name("calls.jsonl").open("a") as f:
    f.write(json.dumps(a) + "\\n")
if a[0] == "status": print(json.dumps(s["status"]))
elif a[0] == "get": print(json.dumps(s["prefs"]))
elif a == ["switch", "--list", "--json"]: print(json.dumps(s["accounts"]))
else:
    time.sleep(.08)
    if a == ["set", "--accept-routes=true"]:
        print("access denied https://secret.invalid/login", file=sys.stderr)
        sys.exit(1)
    if a[0] in ("up", "down"):
        s["status"]["BackendState"] = "Running" if a[0] == "up" else "Stopped"
    elif a[0] == "set":
        k, v = a[1][2:].split("=", 1)
        s["prefs"][k] = v == "true" if v in ("true", "false") else v
    elif a[0] == "switch":
        for row in s["accounts"]: row["selected"] = row["id"] == a[1]
    else: sys.exit(9)
    p.write_text(json.dumps(s))
""")
            fake.chmod(0o700)
            (root / "shell.qml").write_text("""
import QtQuick
import Quickshell
import "." as Panel
Scope {
    id: root
    property int step: 0
    Panel.VpnState { id: controller }
    function check(ok, message) {
        if (!ok) { console.error("FAILED", message); Qt.quit(); }
    }
    Timer {
        interval: 30; running: true; repeat: true
        onTriggered: {
            if (!controller.available || controller.actionBusy) return;
            if (root.step === 0) {
                root.check(controller.enabled === false && controller.canToggle, "configured stopped");
                controller.toggle();
                root.check(controller.actionBusy && controller.enabled === false, "pending is not optimistic");
                controller.request("accept-dns", false); // must be ignored while busy
            } else if (root.step === 1) {
                root.check(controller.enabled && controller.snapshot.acceptDns, "confirmed connect and serialization");
                controller.request("accept-dns", false);
            } else if (root.step === 2) {
                root.check(!controller.snapshot.acceptDns, "confirmed DNS");
                controller.request("accept-routes", true);
            } else if (root.step === 3) {
                root.check(!controller.snapshot.acceptRoutes && controller.errorText.includes("permission denied"), "permission failure retains confirmation");
                controller.request("switch", "two");
                root.check(controller.actionError === "", "new action clears error");
            } else {
                root.check(controller.snapshot.profile === "two" && !controller.actionBusy && !controller.errorText, "account generation readback");
                console.log("TAILSCALE_NATIVE_PASS"); Qt.quit();
            }
            root.step++;
        }
    }
    Timer { interval: 15000; running: true; onTriggered: { console.error("FAILED deadline"); Qt.quit(); } }
}
""")
            env = os.environ | {
                "PATH": str(root / "bin") + ":/usr/bin",
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "software",
                "XDG_RUNTIME_DIR": str(root / "runtime"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
            }
            result = subprocess.run(
                [executable, "--path", str(root)],
                check=False,
                env=env,
                text=True,
                capture_output=True,
                timeout=20,
            )
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("TAILSCALE_NATIVE_PASS", output)
            self.assertNotIn("FAILED", output)
            self.assertNotIn("secret.invalid", output)
            self.assertNotIn("ERROR", output)
            calls = [
                json.loads(line)
                for line in (root / "calls.jsonl").read_text().splitlines()
            ]
            writes = [
                call
                for call in calls
                if call[0] in ("up", "down", "set")
                or call[0] == "switch"
                and call[1] != "--list"
            ]
            self.assertEqual(
                writes,
                [
                    ["up"],
                    ["set", "--accept-dns=false"],
                    ["set", "--accept-routes=true"],
                    ["switch", "two"],
                ],
            )


if __name__ == "__main__":
    unittest.main()
