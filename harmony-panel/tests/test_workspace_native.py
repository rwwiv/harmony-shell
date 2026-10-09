"""Read-only Hyprland workspace cold-load/reload check; no mapped surfaces or actions."""

import json
import os
import subprocess
import tempfile
import time
import unittest
from pathlib import Path


class WorkspaceNativeTests(unittest.TestCase):
    def test_workspace_subscription_loads_and_reloads_hidden(self):
        display = os.environ.get("WAYLAND_DISPLAY")
        runtime = os.environ.get("XDG_RUNTIME_DIR")
        if not display or not runtime:
            self.skipTest("Requires an existing Wayland and Hyprland connection")
        source = """
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "." as Panel
Scope {
    id: root
    PanelWindow {
        id: host
        visible: false
        implicitWidth: 1536
        implicitHeight: 36
        Panel.WorkspaceStrip {
            id: strip
            workspaces: Hyprland.workspaces.values
            monitors: Hyprland.monitors.values
            screenName: host.screen ? host.screen.name : ""
        }
    }
    FileView { id: output; path: Quickshell.env("TEST_OUTPUT"); preload: false }
    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            if (!strip.monitor || !strip.monitor.activeWorkspace || !strip.visibleWorkspaces.length) return;
            strip.forceLayout();
            const row = strip.children.find(child => child.objectName === "workspaceButtons");
            const buttons = row.children.filter(child => child.objectName.startsWith("workspace-"));
            if (buttons.length !== strip.visibleWorkspaces.length) return;
            output.setText(JSON.stringify({
                generation: @GENERATION@,
                hidden: !host.visible,
                screen: strip.screenName,
                monitor: strip.monitor.name,
                ids: strip.visibleWorkspaces.map(workspace => workspace.id),
                active: strip.monitor.activeWorkspace.id,
                selected: buttons.filter(button => button.current).map(button => button.workspaceId),
                sameMonitor: strip.visibleWorkspaces.every(workspace => workspace.monitor === strip.monitor),
                noSpecial: strip.visibleWorkspaces.every(workspace => !workspace.name.startsWith("special"))
            }));
            running = false;
        }
    }
}
"""
        with tempfile.TemporaryDirectory(prefix="w", dir="/tmp/opencode") as directory:
            root = Path(directory)
            panel = Path(__file__).parents[1]
            for name in (
                "WorkspaceStrip.qml",
                "WorkspaceButton.qml",
                "Workspaces.js",
                "components",
            ):
                (root / name).symlink_to(panel / name)
            # Keep the full Unix socket pathname below sockaddr_un's 108 bytes.
            private_runtime = root
            # Hyprland resolves its IPC socket under XDG_RUNTIME_DIR.
            (private_runtime / "hypr").symlink_to(Path(runtime) / "hypr")
            output = root / "result.json"
            entrypoint = root / "shell.qml"
            entrypoint.write_text(source.replace("@GENERATION@", "1"))
            process = subprocess.Popen(
                ["quickshell", "--path", str(root)],
                env=os.environ
                | {
                    "WAYLAND_DISPLAY": str(Path(runtime) / display),
                    "XDG_RUNTIME_DIR": str(private_runtime),
                    "XDG_CACHE_HOME": str(root / "cache"),
                    "XDG_STATE_HOME": str(root / "state"),
                    "TEST_OUTPUT": str(output),
                    "QT_QPA_PLATFORM": "wayland",
                    "QT_QUICK_BACKEND": "software",
                },
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
            )
            try:
                for generation in (1, 2):
                    if generation == 2:
                        entrypoint.write_text(source.replace("@GENERATION@", "2"))
                    deadline = time.monotonic() + 8
                    result = {}
                    while time.monotonic() < deadline:
                        try:
                            result = json.loads(output.read_text())
                        except (FileNotFoundError, json.JSONDecodeError):
                            pass
                        if (
                            result.get("generation") == generation
                            or process.poll() is not None
                        ):
                            break
                        time.sleep(0.05)
                    self.assertEqual(result.get("generation"), generation)
                    self.assertTrue(result["hidden"])
                    self.assertTrue(result["sameMonitor"])
                    self.assertTrue(result["noSpecial"])
                    self.assertEqual(result["screen"], result["monitor"])
                    self.assertEqual(result["selected"], [result["active"]])
                    print("Hidden workspace subscription:", result)
            finally:
                process.terminate()
                try:
                    logs, _ = process.communicate(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()
                    logs, _ = process.communicate(timeout=3)
                print(logs)
            self.assertNotIn("WARN", logs)
            self.assertNotIn("ERROR", logs)
            self.assertIn("Reloading configuration", logs)
