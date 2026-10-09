"""Production VpnState with a fake JSON-line process, isolated from live IPC."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from test_vpn_monitor import PANEL, fixture


class VpnStateProcessTests(unittest.TestCase):
    def test_failed_disable_restore_and_account_scope(self):
        with tempfile.TemporaryDirectory(prefix="vpn-state-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            for name in ("VpnState.qml", "VpnExitSelection.qml", "Vpn.js", "vpn_monitor.py"):
                shutil.copy2(PANEL / name, root / name)
            shutil.copy2(PANEL / "tests/VpnFakeMonitor.py", root / "VpnFakeMonitor.py")
            initial = fixture()
            initial["status"]["BackendState"] = "Running"
            initial["prefs"]["exit-node"] = "100.64.0.2"
            (root / "fixture.json").write_text(json.dumps(initial))
            (root / "runtime").mkdir(mode=0o700)
            (root / "shell.qml").write_text('''
import QtQuick
import Quickshell
Scope {
    id: root
    property int step: 0
    VpnState {
        id: controller
        processCommand: ["/usr/bin/python3", "-B", Quickshell.shellPath("VpnFakeMonitor.py")]
    }
    function check(ok, name) {
        if (!ok) { console.error("FAILED", name); Qt.quit(); }
    }
    Timer {
        interval: 30; running: true; repeat: true
        onTriggered: {
            if (!controller.available || controller.actionBusy) return;
            if (root.step === 0) {
                root.check(controller.exitSelection.selected.id === "node1", "observed choice");
                controller.exitSelection.toggle();
                root.check(controller.actionBusy && controller.exitSelection.routing, "pending disable retains paint");
            } else if (root.step === 1) {
                root.check(controller.exitSelection.routing && !!controller.actionError, "failed disable retains paint");
                controller.exitSelection.toggle();
            } else if (root.step === 2) {
                root.check(!controller.exitSelection.routing && controller.exitSelection.selected.id === "node1", "disabled retains choice");
                controller.exitSelection.choose("100.64.0.2", "node1");
                root.check(controller.requestId === 2 && !controller.actionBusy, "off choice never writes route");
                controller.invalidate();
                root.check(!controller.available && controller.exitSelection.selected.id === "node1", "unknown retains memory");
                controller.exitSelection.toggle();
                root.check(controller.requestId === 2, "unknown never writes");
            } else if (root.step === 3) {
                root.check(!controller.exitSelection.routing && controller.exitSelection.selected.id === "node1", "helper restart retains memory without active route");
                controller.exitSelection.toggle();
            } else if (root.step === 4) {
                root.check(controller.exitSelection.routing && controller.requestId === 3, "identity validated restore");
                controller.request("switch", "two");
            } else {
                root.check(controller.snapshot.profile === "two" && !controller.exitSelection.selected, "no foreign choice");
                controller.exitSelection.toggle();
                root.check(controller.requestId === 4, "no silent fallback");
                console.log("VPN_STATE_PROCESS_PASS"); Qt.quit();
            }
            root.step++;
        }
    }
    Timer { interval: 10000; running: true; onTriggered: { console.error("FAILED deadline"); Qt.quit(); } }
}
''')
            result = subprocess.run(
                ["quickshell", "--path", str(root)],
                env=os.environ | {"QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                                  "XDG_RUNTIME_DIR": str(root / "runtime"),
                                  "XDG_CACHE_HOME": str(root / "cache"), "XDG_STATE_HOME": str(root / "state")},
                capture_output=True, text=True, timeout=15, check=False,
            )
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("VPN_STATE_PROCESS_PASS", output)
            self.assertNotIn("FAILED", output)
            self.assertNotIn("ERROR", output)


if __name__ == "__main__":
    unittest.main()
