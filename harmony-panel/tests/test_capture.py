"""Capture execution boundaries, with fake helpers only."""

import fcntl
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

PANEL = Path(__file__).parents[1]
HOME = Path.home()
sys.path.insert(0, str(PANEL))
import capture_menu


class CaptureTests(unittest.TestCase):
    def test_action_preferences_survive_process_restart_without_audio(self):
        with tempfile.TemporaryDirectory(
            prefix="capture-preferences-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            for name in (
                "CapturePreferences.qml",
                "CaptureView.qml",
                "CaptureGlyphs.js",
                "CaptureActionRow.qml",
                "components",
            ):
                (root / name).symlink_to(PANEL / name)
            (root / "runtime").mkdir(mode=0o700)
            (root / "shell.qml").write_text("""import QtQuick
import Quickshell
import "." as Panel
Scope {
    Panel.CapturePreferences { id: preferences }
    Panel.CaptureView {
        id: view
        cachedMode: preferences.action
    }
    Timer {
        interval: 50; running: true
        onTriggered: {
            view.reset();
            if (view.mode !== Quickshell.env("EXPECTED_ACTION")) throw new Error("Wrong restored action: " + view.mode);
            if (view.desktopAudio || view.microphoneAudio) throw new Error("Restored audio");
            if (Quickshell.env("SAVE_ACTION")) preferences.committed(Quickshell.env("SAVE_ACTION"));
            console.log("CAPTURE_PREFERENCES_OK"); Qt.quit();
        }
    }
}
""")
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "XDG_RUNTIME_DIR": str(root / "runtime"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
            }
            env.pop("WAYLAND_DISPLAY", None)
            env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
            for expected, saved in (
                ("screenshot", "record"),
                ("record", "text"),
                ("text", "color"),
                ("color", "invalid"),
                ("screenshot", ""),
            ):
                result = subprocess.run(
                    ["quickshell", "--path", directory],
                    env=env | {"EXPECTED_ACTION": expected, "SAVE_ACTION": saved},
                    check=False,
                    capture_output=True,
                    text=True,
                    timeout=8,
                )
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn("CAPTURE_PREFERENCES_OK", result.stdout + result.stderr)
                self.assertNotIn("TypeError", result.stdout + result.stderr)
            contents = (root / "state/harmony-panel/capture.ini").read_text()
            self.assertIn("action=invalid", contents)
            self.assertNotIn("microphone", contents)
            self.assertNotIn("desktop", contents)

    def test_compositor_must_release_overlay_before_execution(self):
        mapped = subprocess.CompletedProcess(
            [],
            0,
            json.dumps({"DP-1": {"levels": {"3": [{"namespace": "harmony-capture"}]}}}),
            "",
        )
        released = subprocess.CompletedProcess(
            [], 0, '{"DP-1": {"levels": {"3": []}}}', ""
        )
        with (
            patch.object(
                capture_menu.subprocess, "run", side_effect=[mapped, released]
            ) as run,
            patch.object(capture_menu.time, "sleep"),
        ):
            capture_menu.wait_for_overlay_release()
            self.assertEqual(run.call_count, 2)
        with (
            patch.object(capture_menu.subprocess, "run", return_value=mapped),
            patch.object(capture_menu.time, "monotonic", side_effect=[0, 0, 3]),
            patch.object(capture_menu.time, "sleep"),
            self.assertRaisesRegex(RuntimeError, "still mapped"),
        ):
            capture_menu.wait_for_overlay_release()
        with (
            patch.object(
                sys, "argv", ["capture_menu.py", "run", "record", "false", "false"]
            ),
            patch.object(
                capture_menu,
                "wait_for_overlay_release",
                side_effect=RuntimeError("overlay not released"),
            ),
            patch.object(capture_menu, "execute") as execute,
            patch("sys.stderr"),
        ):
            self.assertEqual(capture_menu.main(), 1)
            execute.assert_not_called()

    def test_notification_windows_must_unmap_after_suppression_ack_before_capture(self):
        for namespace in ("harmony-notifications", "harmony-notification-list"):
            mapped = subprocess.CompletedProcess([], 0, json.dumps({
                "DP-1": {"levels": {"3": [{"namespace": namespace}]}}
            }), "")
            released = subprocess.CompletedProcess([], 0, '{"DP-1": {"levels": {"3": []}}}', "")
            with (self.subTest(namespace=namespace),
                  patch.object(capture_menu.subprocess, "run", side_effect=[mapped, released]) as run,
                  patch.object(capture_menu.time, "sleep")):
                capture_menu.wait_for_overlay_release()
                self.assertEqual(run.call_count, 2)
            with (self.subTest(blocked=namespace),
                  patch.object(capture_menu.subprocess, "run", return_value=mapped),
                  patch.object(capture_menu.time, "monotonic", side_effect=[0, 0, 3]),
                  patch.object(capture_menu.time, "sleep"),
                  self.assertRaisesRegex(RuntimeError, "still mapped")):
                capture_menu.wait_for_overlay_release()

    def test_legacy_display_geometry_handles_scale_and_all_rotations(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            root = Path(directory)
            calls = root / "calls"
            for name, body in {
                "pkill": "exit 1",
                "hyprctl": f'cat "{root / "monitor.json"}"',
                "grim": f'printf "%s\\n" "$2" >"{calls}"',
            }.items():
                helper = root / name
                helper.write_text("#!/bin/sh\n" + body + "\n")
                helper.chmod(0o700)
            env = os.environ | {
                "HOME": directory,
                "OMARCHY_SCREENSHOT_DIR": directory,
                "PATH": directory + ":" + os.environ["PATH"],
            }
            for scale in (1, 1.25, 2):
                for transform in range(8):
                    with self.subTest(scale=scale, transform=transform):
                        monitor = {
                            "x": -1920,
                            "y": -80,
                            "width": 2560,
                            "height": 1440,
                            "scale": scale,
                            "transform": transform,
                            "focused": True,
                        }
                        (root / "monitor.json").write_text(json.dumps([monitor]))
                        result = subprocess.run(
                            [
                                str(HOME / ".local/bin/capture-screenshot"),
                                "fullscreen",
                                "save",
                            ],
                            check=False,
                            env=env,
                            capture_output=True,
                            text=True,
                            timeout=3,
                        )
                        self.assertEqual(result.returncode, 0, result.stderr)
                        width, height = (1440, 2560) if transform % 2 else (2560, 1440)
                        self.assertEqual(
                            calls.read_text().strip(),
                            f"-1920,-80 {int(width / scale)}x{int(height / scale)}",
                        )

    def test_explicit_geometry_helpers_bypass_picker_and_preserve_coordinates(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            root = Path(directory)
            calls = root / "calls"
            for name in (
                "pgrep",
                "pkill",
                "hyprctl",
                "slurp",
                "hyprpicker",
                "gpu-screen-recorder",
                "grim",
                "notify-send",
            ):
                helper = root / name
                code = 1 if name in ("pgrep", "gpu-screen-recorder") else 0
                helper.write_text(
                    f'#!/bin/sh\nprintf "%s\\n" "{name} $*" >>"{calls}"\nexit {code}\n'
                )
                helper.chmod(0o700)
            env = os.environ | {
                "HOME": directory,
                "XDG_RUNTIME_DIR": directory,
                "OMARCHY_SCREENSHOT_DIR": directory,
                "OMARCHY_SCREENRECORD_DIR": directory,
                "PATH": directory + ":" + os.environ["PATH"],
            }
            shot = subprocess.run(
                [
                    str(HOME / ".local/bin/capture-screenshot"),
                    "region",
                    "save",
                    "--geometry=-1200,-20 640x480",
                ],
                env=env,
                check=False,
                capture_output=True,
                text=True,
                timeout=3,
            )
            self.assertEqual(shot.returncode, 0, shot.stderr)
            lines = calls.read_text().splitlines()
            self.assertEqual(len(lines), 1)
            self.assertTrue(lines[0].startswith("grim -g -1200,-20 640x480 "), lines)
            calls.unlink()
            record = subprocess.run(
                [
                    str(HOME / ".local/bin/capture-screenrecording"),
                    "--start-only",
                    "--geometry=-1200,-20 640x480",
                ],
                env=env | {"OMARCHY_SCREENRECORD_USE_PORTAL": "true"},
                check=False,
                capture_output=True,
                text=True,
                timeout=3,
            )
            self.assertEqual(record.returncode, 1)
            self.assertIn("recorder exited", record.stderr)
            lines = calls.read_text().splitlines()
            self.assertEqual(
                [line.split()[0] for line in lines],
                ["pgrep", "pgrep", "gpu-screen-recorder"],
            )
            self.assertIn("-w 640x480+-1200+-20 -k", lines[-1])
            self.assertNotIn(" -a ", lines[-1])
            for helper in ("capture-screenshot", "capture-screenrecording"):
                for geometry in ("0,0 0x4", "00,0 40x40", "0,0 40x40; touch bad"):
                    calls.unlink(missing_ok=True)
                    result = subprocess.run(
                        [
                            str(HOME / ".local/bin" / helper),
                            "--start-only",
                            "--geometry=" + geometry,
                        ],
                        env=env,
                        check=False,
                        capture_output=True,
                        text=True,
                        timeout=3,
                    )
                    self.assertEqual(result.returncode, 2)
                    self.assertIn("invalid logical geometry", result.stderr)
                    self.assertFalse(calls.exists())

    def test_explicit_commands_and_audio_defaults(self):
        self.assertEqual(capture_menu.command("screenshot"), ["capture-screenshot"])
        self.assertEqual(
            capture_menu.command("screenshot", True, True), ["capture-screenshot"]
        )
        base = ["capture-screenrecording", "--start-only"]
        self.assertEqual(capture_menu.command("record"), base)
        self.assertEqual(
            capture_menu.command("record", True, False), base + ["--with-desktop-audio"]
        )
        self.assertEqual(
            capture_menu.command("record", False, True),
            base + ["--with-microphone-audio"],
        )
        self.assertEqual(
            capture_menu.command("record", True, True),
            base + ["--with-desktop-audio", "--with-microphone-audio"],
        )
        for invalid in ("", "fullscreen", "region", "windows", "stop"):
            with self.assertRaises(ValueError):
                capture_menu.command(invalid)
        self.assertEqual(capture_menu.command("color"), ["hyprpicker", "-a"])
        self.assertEqual(capture_menu.command("text"), ["capture-text-extraction"])
        with self.assertRaises(ValueError):
            capture_menu.command("stop")

    def test_open_only_dispatches_idempotent_ui_open(self):
        with (
            patch.object(sys, "argv", ["capture_menu.py", "open"]),
            patch.object(capture_menu, "open_menu") as opening,
            patch.object(capture_menu, "execute") as execute,
        ):
            self.assertEqual(capture_menu.main(), 0)
            opening.assert_called_once_with("capture", "open")
            execute.assert_not_called()

    def test_fake_helper_failure_surfaces_and_picker_has_long_deadline(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            helper = Path(directory) / "hyprpicker"
            helper.write_text('#!/bin/sh\necho "fake picker failed" >&2\nexit 7\n')
            helper.chmod(0o700)
            with (
                patch.dict(os.environ, {"PATH": directory + ":" + os.environ["PATH"]}),
                self.assertRaisesRegex(RuntimeError, "fake picker failed"),
            ):
                capture_menu.execute(capture_menu.command("color"), timeout=3)
        with (
            patch.object(
                sys, "argv", ["capture_menu.py", "run", "record", "false", "false"]
            ),
            patch.object(capture_menu, "execute") as execute,
            patch.object(capture_menu, "wait_for_overlay_release"),
        ):
            self.assertEqual(capture_menu.main(), 0)
            execute.assert_called_once_with(
                ["capture-screenrecording", "--start-only"], timeout=600
            )

    def test_start_only_active_recording_never_stops_or_selects(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            root = Path(directory)
            calls = root / "calls"
            for name in (
                "pgrep",
                "pkill",
                "hyprctl",
                "slurp",
                "gpu-screen-recorder",
                "notify-send",
            ):
                helper = root / name
                helper.write_text(f'#!/bin/sh\necho "{name} $*" >>"{calls}"\nexit 0\n')
                helper.chmod(0o700)
            env = os.environ | {
                "HOME": directory,
                "XDG_RUNTIME_DIR": directory,
                "OMARCHY_SCREENRECORD_DIR": directory,
                "PATH": directory + ":" + os.environ["PATH"],
            }
            result = subprocess.run(
                [str(HOME / ".local/bin/capture-screenrecording"), "--start-only"],
                env=env,
                check=False,
                capture_output=True,
                text=True,
                timeout=3,
            )
            self.assertEqual(result.returncode, 1)
            self.assertIn("already active", result.stderr)
            self.assertEqual(
                calls.read_text().splitlines(), ["pgrep -f ^gpu-screen-recorder"]
            )
            calls.unlink()
            lock = root / f"harmony-recording-start-{os.getuid()}.lock"
            with lock.open("w") as file:
                fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)
                result = subprocess.run(
                    [str(HOME / ".local/bin/capture-screenrecording"), "--start-only"],
                    env=env,
                    check=False,
                    capture_output=True,
                    text=True,
                    timeout=3,
                )
            self.assertEqual(result.returncode, 1)
            self.assertIn("start is pending", result.stderr)
            self.assertFalse(calls.exists())

    def test_direct_entrypoint_never_touches_walker_or_replays_ambiguous_ipc(self):
        for status, reply in ((0, "true"), (0, "false"), (4, "")):
            with (
                self.subTest(status=status, reply=reply),
                tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory,
            ):
                root = Path(directory)
                calls = root / "calls"
                for name in ("quickshell", "walker", "pgrep", "python3", "systemctl"):
                    helper = root / name
                    helper.write_text(
                        f'#!/bin/sh\necho "{name} $*" >>"{calls}"\necho "{reply}"\nexit {status}\n'
                    )
                    helper.chmod(0o700)
                env = os.environ | {
                    "HOME": directory,
                    "XDG_RUNTIME_DIR": directory,
                    "HARMONY_CAPTURE_PILL": "1",
                    "PATH": directory + ":" + os.environ["PATH"],
                }
                result = subprocess.run(
                    [str(HOME / ".local/bin/harmony-menu"), "capture"],
                    env=env,
                    check=False,
                    capture_output=True,
                    text=True,
                    timeout=4,
                )
                self.assertEqual(
                    result.returncode == 0, status == 0 and reply == "true"
                )
                self.assertEqual(len(calls.read_text().splitlines()), 1)
                self.assertTrue(
                    calls.read_text().strip().endswith("call -- capture open")
                )
                self.assertEqual(list(root.glob("harmony-capture-ipc.*")), [])

    def test_missing_instance_enters_cold_start_once(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            root = Path(directory)
            calls = root / "calls"
            for name, status in (("quickshell", 255), ("python3", 0)):
                helper = root / name
                helper.write_text(
                    f'#!/bin/sh\necho "{name} $*" >>"{calls}"\nexit {status}\n'
                )
                helper.chmod(0o700)
            env = os.environ | {
                "HOME": directory,
                "XDG_RUNTIME_DIR": directory,
                "HARMONY_CAPTURE_PILL": "1",
                "PATH": directory + ":" + os.environ["PATH"],
            }
            result = subprocess.run(
                [str(HOME / ".local/bin/harmony-menu"), "capture"],
                env=env,
                check=False,
                capture_output=True,
                text=True,
                timeout=4,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(len(calls.read_text().splitlines()), 2)
            self.assertTrue(
                calls.read_text().splitlines()[1].endswith("capture_menu.py open")
            )

    def test_cold_start_polls_readiness_before_single_open(self):
        import session_menu

        responses = [
            subprocess.CompletedProcess([], 255, "", ""),
            subprocess.CompletedProcess([], 0, "", ""),
            subprocess.CompletedProcess([], 0, "true", ""),
            subprocess.CompletedProcess([], 0, "true", ""),
        ]
        with patch.object(session_menu.subprocess, "run", side_effect=responses) as run:
            session_menu.open_menu("capture", "open")
        self.assertEqual(
            [call.args[0][-1] for call in run.call_args_list],
            ["ready", "harmony-panel.service", "ready", "open"],
        )

    def test_explicit_mode_survives_rejected_and_failed_surface_handoff(self):
        with tempfile.TemporaryDirectory(
            prefix="capture-retry-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            for name in (
                "CaptureView.qml",
                "CaptureGlyphs.js",
                "OsdPlacement.js",
                "CaptureActionRow.qml",
                "CapturePreferences.qml",
                "components",
            ):
                (root / name).symlink_to(PANEL / name)
            # Replace native display/focus edges, retaining production open,
            # selection, timer, controller and failure-recovery logic unchanged.
            surface_source = (PANEL / "CaptureSurface.qml").read_text()
            surface_source = surface_source.replace(
                "id: root", "id: root\n    property bool testForceMapped: false\n    readonly property alias testView: view\n    readonly property string testCachedAction: preferences.action", 1
            )

            def replace_block(source, marker, replacement):
                start = source.index(marker)
                opening = source.index("{", start)
                depth = 1
                end = opening + 1
                while depth:
                    depth += (source[end] == "{") - (source[end] == "}")
                    end += 1
                return source[:start] + replacement + source[end:]

            surface_source = replace_block(
                surface_source,
                "PanelWindow {",
                """QtObject {
                id: window
                property var screen: root.targetScreen
                readonly property var contentItem: captureView
                property bool visible: root.testForceMapped || root.shown && root.presentationEnabled
                property Item captureView: CaptureView { id: view; cachedMode: preferences.action }
            }""",
            )
            surface_source = replace_block(
                surface_source, "NativeFocusHandoff {", "QtObject { id: focusHandoff; function beginOpening(keyboard, target) {} }"
            )
            (root / "CaptureSurface.qml").write_text(surface_source)
            (root / "runtime").mkdir(mode=0o700)
            (root / "state/harmony-panel").mkdir(parents=True)
            (root / "state/harmony-panel/capture.ini").write_text(
                "[General]\naction=text\n"
            )
            (root / "shell.qml").write_text("""import QtQuick
import Quickshell
import "." as Panel
Scope {
    id: root
    property int step: 0
    property int barrierTicks: 0
    QtObject { id: notificationBridge; property bool contextSynced: false }
    QtObject {
        id: controller
        property bool busy: false
        property string errorText: ""
        property string failure: "failed"
        property int calls: 0
        property bool reject: true
        signal actionFinished(bool success)
        function activate(mode, desktop, microphone) {
            calls++;
            if (surface.notificationBridge && !surface.notificationBridge.contextSynced) throw new Error("Notification suppression was not acknowledged");
            if (!surface.launchPending) throw new Error("Notification suppression gap before activate");
            if (reject) return false;
            busy = true;
            return true;
        }
    }
    QtObject { id: coordinator; property var owner: null; function dismiss() {} }
    QtObject { id: session; property bool shown: false; function close() {} }
    Panel.CaptureSurface {
        id: surface
        controller: controller
        coordinator: coordinator
        sessionSurface: session
        presentationEnabled: false
        animationsEnabled: false
    }
    Connections {
        target: surface
        function onLaunchPendingChanged() {
            if (root.step === 4 && !surface.launchPending && !controller.busy) throw new Error("News suppression dropped before helper exit");
        }
    }
    Timer {
        interval: 30; running: true; repeat: true
        onTriggered: {
            if (root.step === 0) {
                surface.open(Quickshell.screens[0], "record");
                if (surface.selectedMode !== "record") throw new Error("Explicit mode lost on open");
                if (surface.testCachedAction !== "text") throw new Error("Open wrote mode cache");
                surface.testView.desktopAudio = true;
                surface.testView.microphoneAudio = true;
                surface.select("record", true, true);
                if (surface.testCachedAction !== "record") throw new Error("Commit did not write mode cache");
                root.step = 1;
            } else if (root.step === 1 && surface.shown && !surface.launchPending) {
                if (surface.selectedMode !== "record") throw new Error("Rejected handoff restored unrelated cache");
                if (surface.handoffError !== "Capture didn't start") throw new Error("Wrong rejection fragment");
                if (!surface.testView.desktopAudio || !surface.testView.microphoneAudio) throw new Error("Rejection erased draft");
                surface.close();
                controller.actionFinished(false);
                root.step = 2;
            } else if (root.step === 2) {
                if (!surface.shown || surface.selectedMode !== "record") throw new Error("Failed handoff restored unrelated cache");
                if (surface.presentedFailure !== "failed") throw new Error("Helper failure fragment lost");
                if (!surface.testView.desktopAudio || !surface.testView.microphoneAudio) throw new Error("Failure erased draft");
                surface.testForceMapped = true;
                surface.select("record", true, true);
                root.step = 3;
            } else if (root.step === 3 && surface.shown && !surface.launchPending) {
                if (controller.calls !== 1) throw new Error("Mapped surface dispatched helper");
                if (surface.handoffError !== "Capture didn't start") throw new Error("Mapped refusal not reopened");
                surface.testForceMapped = false;
                surface.close();
                surface.open(Quickshell.screens[0], "record");
                if (surface.testView.desktopAudio || surface.testView.microphoneAudio || surface.handoffError || surface.presentedFailure) throw new Error("Fresh open retained draft or failure");
                controller.reject = false;
                surface.notificationBridge = notificationBridge;
                root.step = 4;
                surface.select("record", false, false);
            } else if (root.step === 4 && controller.busy) {
                if (surface.launchPending || surface.shown) throw new Error("Successful handoff did not release selection");
                root.step = 5;
                controller.busy = false;
                controller.actionFinished(true);
                surface.notificationBarrierTimeoutMs = 160;
                notificationBridge.contextSynced = false;
                surface.open(Quickshell.screens[0], "screenshot");
                surface.select("screenshot", false, false);
            } else if (root.step === 4 && surface.launchPending) {
                if (++root.barrierTicks === 8) {
                    if (controller.calls !== 1) throw new Error("Capture bypassed pending notification context");
                    notificationBridge.contextSynced = true;
                }
            } else if (root.step === 5 && surface.shown && !surface.launchPending) {
                if (controller.calls !== 2) throw new Error("Unacknowledged notification suppression dispatched capture");
                if (!surface.handoffError.includes("Notification service")) throw new Error("Suppression timeout was not surfaced");
                console.log("CAPTURE_RETRY_OK"); Qt.quit();
            }
        }
    }
}
""")
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "XDG_RUNTIME_DIR": str(root / "runtime"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
            }
            env.pop("WAYLAND_DISPLAY", None)
            env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
            result = subprocess.run(
                ["quickshell", "--path", directory],
                env=env,
                check=False,
                capture_output=True,
                text=True,
                timeout=8,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("CAPTURE_RETRY_OK", result.stdout + result.stderr)
            self.assertNotIn("TypeError", result.stdout + result.stderr)

    def test_actual_controller_and_routing_offscreen(self):
        with tempfile.TemporaryDirectory(
            prefix="capture-native-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            for name in (
                "CaptureState.qml",
                "CaptureRouting.qml",
                "PopupCoordinator.qml",
                "components",
            ):
                (root / name).symlink_to(PANEL / name)
            (root / "runtime").mkdir(mode=0o700)
            (root / "capture_menu.py").write_text(
                'import sys,time\nfrom pathlib import Path\nassert sys.argv[1:] == ["run", "record", "false", "false"], sys.argv\nmarker=Path(__file__).with_suffix(".count")\ncount=int(marker.read_text()) if marker.exists() else 0\nmarker.write_text(str(count+1))\ntime.sleep(.1)\nprint("fake capture failure",file=sys.stderr)\nsys.exit(3 if count == 1 else 7)\n'
            )
            (root / "shell.qml").write_text("""import QtQuick
import Quickshell
import "." as Panel
Scope {
    id: root
    property int step: 0
    Panel.CaptureState { id: state }
    Panel.PopupCoordinator { id: coordinator }
    QtObject { id: session; property bool shown: false; function close() { shown = false; } }
    QtObject {
        id: surface
        property var controller: state
        property bool shown: false
        property bool launchPending: false
        property string mode: ""
        property var openedScreen: null
        function open(screen, requestedMode = "") { openedScreen = screen; mode = requestedMode; shown = true; }
        function close() { shown = false; }
    }
    Panel.CaptureRouting { id: route; coordinator: coordinator; surface: surface; sessionSurface: session; screens: Quickshell.screens }
    Timer {
        interval: 30; running: true; repeat: true
        onTriggered: {
            if (root.step === 0) {
                route.screens = [{name: "first"}, {name: "focused"}];
                route.focusedScreen = "focused";
                for (const invalid of ["text", "", "Record", "color", "record ", "stop"]) {
                    if (route.openWith(invalid) || surface.shown) throw new Error("Invalid mode opened");
                }
                for (const mode of ["screenshot", "record"]) {
                    if (!route.openWith(mode) || surface.mode !== mode || surface.openedScreen.name !== "focused") throw new Error("Explicit mode or focused screen lost");
                    route.openWith(mode === "record" ? "screenshot" : "record");
                    if (surface.mode !== mode) throw new Error("Repeated explicit open changed command");
                    surface.close();
                }
                route.focusedScreen = "absent";
                route.openWith("record");
                if (surface.openedScreen.name !== "first") throw new Error("No first-screen fallback");
                surface.close();
                route.screens = [];
                if (route.openWith("record") || route.open()) throw new Error("Not-ready open admitted");
                route.screens = Quickshell.screens;
                if (!route.open() || !surface.shown || state.busy) throw new Error("Open must only present UI");
                if (surface.mode !== "") throw new Error("Old open gained a mode");
                route.open();
                if (!surface.shown) throw new Error("Repeated open toggled closed");
                surface.close();
                surface.launchPending = true;
                route.open();
                route.openWith("record");
                if (surface.shown) throw new Error("Reopened during handoff");
                surface.launchPending = false;
                if (!state.activate("record", false, false)) throw new Error("Capture rejected");
                route.open();
                route.openWith("screenshot");
                if (surface.shown) throw new Error("Reopened during capture");
                root.step = 1;
            } else if (root.step === 1 && state.busy) {
                if (state.activate("record", true, true)) throw new Error("Duplicate capture accepted");
                root.step = 2;
            } else if (root.step === 2 && !state.busy) {
                if (state.failure !== "failed") throw new Error("Wrong failure classification");
                if (state.errorText.includes("fake capture failure")) throw new Error("Raw stderr exposed");
                surface.close();
                if (state.activate("stop", false, false)) throw new Error("Stop accepted");
                if (!state.activate("record", false, false) || state.failure !== "") throw new Error("Activation did not clear failure");
                root.step = 3;
            } else if (root.step === 3 && !state.busy) {
                if (state.failure !== "noText") throw new Error("Exit 3 not classified as noText");
                if (!state.activate("record", false, false) || state.failure !== "") throw new Error("Next activation did not clear noText");
                root.step = 4;
            } else if (root.step === 4 && !state.busy) {
                console.log("CAPTURE_NATIVE_OK"); Qt.quit();
            }
        }
    }
}
""")
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "XDG_RUNTIME_DIR": str(root / "runtime"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
            }
            env.pop("WAYLAND_DISPLAY", None)
            env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
            result = subprocess.run(
                ["quickshell", "--path", directory],
                env=env,
                check=False,
                capture_output=True,
                text=True,
                timeout=8,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("CAPTURE_NATIVE_OK", result.stdout + result.stderr)
            self.assertNotIn("TypeError", result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
