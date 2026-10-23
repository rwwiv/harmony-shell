"""Load the real DND controller and popover hidden, with an isolated fake helper."""

import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path


class DndNativeTests(unittest.TestCase):
    def test_diagnostics_stay_in_logs_and_unknown_state_stays_disabled(self):
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(prefix="toggle-feedback-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            (root / "ToggleState.qml").symlink_to(panel / "ToggleState.qml")
            (root / "toggle_monitor.py").write_text('''import json,sys,time
def emit(enabled, error='', action_error='', request_id=0):
    print(json.dumps(dict(enabled=enabled,error=error,actionError=action_error,busy=False,requestId=request_id)),flush=True)
emit(None, 'private read diagnostic')
time.sleep(.2)
emit(False)
for line in sys.stdin:
    request = json.loads(line)
    if request['requestId'] == 1:
        emit(True, action_error='PipeWire DND metadata sync failed.', request_id=1)
    else:
        emit(None, 'private read diagnostic', 'private write diagnostic', 2)
''')
            (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import "." as Panel
Scope {
    property int step: 0
    Panel.ToggleState { id: state }
    Timer {
        interval: 20; running: true; repeat: true
        onTriggered: {
            if (step === 0 && state.received && state.enabled === null) {
                if (state.errorText !== "DND status unavailable.") throw new Error("Raw status leaked");
                state.setEnabled(true);
                if (state.requestId !== 0) throw new Error("Unknown state accepted write");
                step = 1;
            } else if (step === 1 && state.enabled === false) {
                state.setEnabled(true);
                step = 2;
            } else if (step === 2 && !state.busy) {
                if (state.enabled !== true || !state.soundSyncFailed || state.errorText || state.actionError) throw new Error("Partial failure missing or duplicated");
                state.setEnabled(false);
                step = 3;
            } else if (step === 3 && !state.busy) {
                if (state.enabled !== null || state.actionError !== "DND change not confirmed.") throw new Error("Unknown action presented as success");
                if (state.errorText !== "DND status unavailable.") throw new Error("Raw failure leaked");
                console.log("TOGGLE_FEEDBACK_OK"); Qt.quit();
            }
        }
    }
}
''')
            (root / "runtime").mkdir(mode=0o700)
            result = subprocess.run(["quickshell", "--path", directory],
                capture_output=True, text=True, timeout=5,
                env=os.environ | {"QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(root / "runtime"),
                                  "XDG_CACHE_HOME": str(root / "cache"), "XDG_STATE_HOME": str(root / "state")})
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("TOGGLE_FEEDBACK_OK", output)
            self.assertIn("private read diagnostic", output)
            self.assertIn("private write diagnostic", output)
            self.assertIn("PipeWire DND metadata sync failed.", output)

    def test_malformed_terminal_response_then_silence_restarts_and_accepts_new_action(self):
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(prefix="toggle-malformed-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            (root / "ToggleState.qml").symlink_to(panel / "ToggleState.qml")
            (root / "toggle_monitor.py").write_text("""import fcntl,json,pathlib,signal,sys,time
root = pathlib.Path(__file__).parent
lock = (root / 'owner').open('w')
fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
p = root / 'starts'
generation = int(p.read_text()) + 1 if p.exists() else 1
p.write_text(str(generation))
signal.signal(signal.SIGTERM, lambda *args: (root / 'terminated').touch())
def emit(enabled, busy=False, request_id=0):
    print(json.dumps(dict(enabled=enabled,error='',actionError='',busy=busy,requestId=request_id)),flush=True)
emit(generation > 1)
for line in sys.stdin:
    request = json.loads(line)
    with (root / 'requests').open('a') as output:
        output.write(json.dumps(dict(generation=generation,enabled=request['enabled'])) + '\\n')
    emit(not request['enabled'],True,request['requestId'])
    if generation == 1:
        print('malformed terminal acknowledgement',flush=True)
        while True:
            time.sleep(1)
    emit(request['enabled'],False,request['requestId'])
""")
            (root / "shell.qml").write_text("""import QtQuick
import Quickshell
import "." as Panel
Scope {
    property int step: 0
    property bool retainedOwnership: false
    Panel.ToggleState { id: state }
    Timer {
        interval: 25; running: true; repeat: true
        onTriggered: {
            if (step === 0 && state.enabled === false) {
                state.setEnabled(true);
                state.setEnabled(false);
                step = 1;
            } else if (step === 1 && state.failedGeneration && state.started) {
                if (!state.busy || state.enabled !== null || state.toggleQueued)
                    throw new Error("Failed generation lost ownership or retained intent");
                retainedOwnership = true;
            } else if (step === 1 && state.enabled === true) {
                if (!retainedOwnership || state.busy || !state.errorText.includes("interrupted"))
                    throw new Error("Malformed terminal response failed to recover");
                state.setEnabled(false);
                step = 2;
            } else if (step === 2 && !state.busy) {
                if (state.enabled !== false || state.actionError || state.errorText)
                    throw new Error("Healthy generation cannot complete new action");
                console.log("TOGGLE_MALFORMED_OK");
                Qt.quit();
            }
        }
    }
}
""")
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            result = subprocess.run(["quickshell", "--path", str(root)], check=False,
                capture_output=True, text=True, timeout=12,
                env=os.environ | {"QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(runtime),
                                  "XDG_CACHE_HOME": str(root / "cache"),
                                  "XDG_STATE_HOME": str(root / "state")})
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("TOGGLE_MALFORMED_OK", result.stdout + result.stderr)
            self.assertEqual((root / "starts").read_text(), "2")
            self.assertTrue((root / "terminated").exists())
            requests = [json.loads(line) for line in (root / "requests").read_text().splitlines()]
            self.assertEqual(requests, [{"generation": 1, "enabled": True},
                                        {"generation": 2, "enabled": False}])

    def test_process_crash_reconnect_keeps_action_error_without_replaying(self):
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(prefix="toggle-restart-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            (root / "ToggleState.qml").symlink_to(panel / "ToggleState.qml")
            (root / "toggle_monitor.py").write_text("""import json,pathlib,sys
p = pathlib.Path(__file__).with_name('starts')
count = int(p.read_text()) + 1 if p.exists() else 1
p.write_text(str(count))
print(json.dumps(dict(enabled=count > 1, error='', actionError='', busy=False, requestId=0)), flush=True)
for line in sys.stdin:
    request = json.loads(line)
    if count > 1:
        raise RuntimeError('Interrupted action was replayed')
    print(json.dumps(dict(enabled=False, error='', actionError='', busy=True,
                          requestId=request['requestId'])), flush=True)
    sys.exit(1)
""")
            (root / "shell.qml").write_text("""import QtQuick
import Quickshell
import "." as Panel
Scope {
    property int step: 0
    Panel.ToggleState { id: state }
    Timer {
        interval: 25; running: true; repeat: true
        onTriggered: {
            if (step === 0 && state.enabled === false) {
                state.setEnabled(true);
                step = 1;
            } else if (step === 1 && state.enabled === null && !state.started) {
                if (state.busy || state.toggleQueued || !state.actionError.includes("interrupted"))
                    throw new Error("Crash did not settle busy state with persistent error");
                step = 2;
            } else if (step === 2 && state.enabled === true) {
                if (state.busy || !state.errorText.includes("interrupted"))
                    throw new Error("Reconnect erased action error or replayed action");
                console.log("TOGGLE_RESTART_OK");
                Qt.quit();
            }
        }
    }
}
""")
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            result = subprocess.run(["quickshell", "--path", str(root)], check=False,
                capture_output=True, text=True, timeout=10,
                env=os.environ | {"QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(runtime),
                                  "XDG_CACHE_HOME": str(root / "cache"),
                                  "XDG_STATE_HOME": str(root / "state")})
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("TOGGLE_RESTART_OK", result.stdout + result.stderr)
            self.assertEqual((root / "starts").read_text(), "2")

    def test_hidden_controller_readback_busy_failure_and_recovery(self):
        if not os.environ.get("WAYLAND_DISPLAY"):
            self.skipTest("Hidden native load requires Wayland")
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(
            prefix="d", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            # Keep Hyprland's Unix socket pathname below sockaddr_un's limit.
            runtime = root
            (runtime / "hypr").symlink_to(Path(os.environ["XDG_RUNTIME_DIR"]) / "hypr")
            for source in panel.glob("*.qml"):
                if source.name != "shell.qml":
                    (root / source.name).symlink_to(source)
            for source in panel.glob("*.js"):
                (root / source.name).symlink_to(source)
            (root / "components").symlink_to(panel / "components")
            (root / "assets").symlink_to(panel / "assets")
            (root / "idle_intent.py").write_text("""import json, pathlib, sys
root = pathlib.Path(__file__).parent
with (root / 'idle-intent-requests').open('a') as output:
    output.write(json.dumps(sys.argv[1:]) + '\\n')
if sys.argv[1:] != ['load']:
    raise RuntimeError('Unexpected Keep awake persistence write')
print(json.dumps(dict(version=1, ok=True, found=False, enabled=False)), flush=True)
""")
            (root / "toggle_monitor.py").write_text("""import json, pathlib, signal, sys, time
signal.signal(signal.SIGTERM, signal.SIG_IGN)
root = pathlib.Path(__file__).parent
kind = sys.argv[1]
p = root / (kind + '-starts')
p.write_text(str(int(p.read_text()) + 1 if p.exists() else 1))
def emit(enabled, busy=False, error='', request_id=0):
    print(json.dumps(dict(enabled=enabled, busy=busy, error='', actionError=error,
                          requestId=request_id)), flush=True)
emit(False)
count = 0
for line in sys.stdin:
    value = json.loads(line)
    count += 1
    with (root / 'requests').open('a') as output:
        output.write(json.dumps(value) + '\\n')
    emit(not value['enabled'], True, request_id=value['requestId'])
    # An old observer snapshot must not acknowledge the current action.
    emit(not value['enabled'])
    if count == 2:
        print('malformed fixture output', flush=True)
    time.sleep(.2)
    emit(value['enabled'], error='partial failure' if count == 1 else '',
         request_id=value['requestId'])
""")
            (root / "shell.qml").write_text("""import QtQuick
import Quickshell
import "." as Panel
Scope {
    property int step: 0
    property bool malformedSeen: false
    Panel.DndState { id: state }
    Panel.IdleState { id: idleController }
    Panel.PopupCoordinator { id: globalCoordinator }
    QtObject {
        id: fakeServices
        property var dndState: state
        property var idleState: idleController
        property var vpnState: ({snapshot: null, errorText: "", available: false, canToggle: false, actionBusy: false})
        property var bluetoothState: ({snapshot: null})
        property var networkState: ({snapshot: null})
        property var batteryState: ({snapshot: null})
        property var bluetoothActions: ({errorText: "", failure: ""})
        property var networkActions: ({errorText: ""})
        property var batteryActions: ({errorText: ""})
        property var powerProfiles: ({profiles: [], activeProfile: "", busy: false, errorText: ""})
        property var audioStreams: ({recordingRows: [], playbackRows: [], errorText: ""})
        property var audioInput: ({node: null, microphone: true, available: false, muted: false, deviceName: "", deviceRows: [], actionError: ""})
        property var audioOutput: ({node: null, microphone: false, available: false, muted: false, deviceName: "", deviceRows: [], actionError: ""})
    }
    Panel.PanelInstance {
        id: fullPanel
        services: fakeServices
        coordinator: globalCoordinator
        screen: Quickshell.screens[0]
        presentationVisible: false
    }
    PanelWindow {
        id: bar
        visible: false
        Panel.ControlsButton { id: button; dndEnabled: state.enabled; dndBusy: state.actionBusy; dndError: state.errorText; inhibited: idleController.enabled; idleBusy: idleController.actionBusy }
        Panel.IdleButton { inhibited: idleController.enabled; busy: idleController.actionBusy }
    }
    Panel.PanelPopover { id: popup; panelWindow: bar; triggerItem: button; contentComponent: button.menuComponent }
    Timer {
        interval: 50; running: true; repeat: true
        onTriggered: {
            if (state.busy) {
                if (step === 2 && state.enabled === null) {
                    if (!state.started || state.toggleQueued || !state.failedGeneration) throw new Error("Malformed output lost process ownership or retained queued state");
                    malformedSeen = true;
                }
                return;
            }
            if (bar.visible || popup.visible || fullPanel.bar.visible || fullPanel.popup.visible) throw new Error("Mapped test window");
            if (step === 0) {
                // Not busy does not mean either asynchronous initial read has arrived.
                if (!state.received || !idleController.loaded || idleController.pending) return;
                if (state.enabled !== false) throw new Error("Initial read missing");
                if (idleController.enabled !== false || idleController.actionBusy || idleController.errorText) throw new Error("Initial Keep awake read missing");
                if (state.actionBusy) throw new Error("Poll marked as user action");
                state.refresh(true);
                if (!state.actionBusy) throw new Error("Toggle not busy");
                state.refresh(true); // Duplicate desired state must not invert twice.
            } else if (step === 1) {
                if (state.enabled !== true || state.errorText !== "DND change could not be completed.") throw new Error("Partial failure readback missing");
                state.refresh(false);
                if (state.actionBusy || button.dndBusy || button.dndEnabled !== true || !button.modesActive) throw new Error("Poll changed ready UI");
                if (popup.menu.dndEnabled !== true || popup.menu.dndBusy || popup.menu.dndError !== "DND change could not be completed.") throw new Error("Poll changed confirmed tile state");
                state.setEnabled(false);
                state.setEnabled(true);
                if (!state.toggleQueued || !state.actionBusy) throw new Error("Queued desired state was lost");
            } else if (step === 2) {
                if (state.enabled !== null || state.started) throw new Error("Failed generation acknowledgement was accepted");
                if (!malformedSeen) throw new Error("Malformed response lifecycle was not exercised");
            } else if (step === 3) {
                if (state.enabled === null) return;
                if (state.enabled !== false || !state.errorText.includes("interrupted")) throw new Error("Recovery lost interrupted error");
                console.log("DND_NATIVE_OK");
                Qt.quit();
            }
            step++;
        }
    }
}
""")
            result = subprocess.run(
                ["quickshell", "--path", str(root)],
                check=False,
                capture_output=True,
                text=True,
                timeout=10,
                env={
                    **os.environ,
                    "QT_QPA_PLATFORM": "wayland",
                    "WAYLAND_DISPLAY": str(
                        Path(os.environ["XDG_RUNTIME_DIR"])
                        / os.environ["WAYLAND_DISPLAY"]
                    ),
                    "XDG_RUNTIME_DIR": str(runtime),
                    "XDG_CACHE_HOME": str(root / "cache"),
                    "XDG_STATE_HOME": str(root / "state"),
                    "HARMONY_NATIVE_WIRELESS_CONTROLS": "1",
                    "HARMONY_PANEL_PRIMARY": "0",
                    "HARMONY_CALENDAR_EVENTS": "1",
                    "HARMONY_RESIZE_PROBE_HIDDEN": "0",
                },
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("DND_NATIVE_OK", result.stdout + result.stderr)
            self.assertNotIn("WARN", result.stdout + result.stderr)
            self.assertIn("invalid toggle monitor response", result.stdout + result.stderr)
            self.assertEqual((root / "dnd-starts").read_text(), "2")
            self.assertEqual((root / "idle-starts").read_text(), "1")
            intent_requests = [json.loads(line) for line in (root / "idle-intent-requests").read_text().splitlines()]
            self.assertEqual(intent_requests, [["load"]])
            requests = [json.loads(line) for line in (root / "requests").read_text().splitlines()]
            self.assertEqual([request["enabled"] for request in requests], [True, False])


class DndSoundSyncOffscreenTests(unittest.TestCase):
    """Class B: private offscreen controller, only a fake monitor is executed."""

    def test_failure_latches_until_clean_write_off_or_unknown(self):
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(prefix="dnd-sound-sync-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            (root / "ToggleState.qml").symlink_to(panel / "ToggleState.qml")
            (root / "toggle_monitor.py").write_text("""import json,sys,time
def emit(enabled, request_id=0, action_error='', busy=False):
    print(json.dumps(dict(enabled=enabled,error='',actionError=action_error,
                          busy=busy,requestId=request_id)),flush=True)
emit(False)
for line in sys.stdin:
    request = json.loads(line)
    rid = request['requestId']
    if rid == 1:
        emit(True, rid, 'PipeWire DND metadata sync failed.')
        # Clean ordinary reads, old settled acknowledgements, and even a busy
        # observer with the matching ID cannot erase the failed write.
        for ack, busy in [(0, False), (rid, False), (rid, True), (0, False)]:
            time.sleep(.1)
            emit(True, ack, busy=busy)
    elif rid == 2:
        emit(True, 1)
        time.sleep(.1)
        emit(True, rid, busy=True)
        time.sleep(.2)
        emit(True, rid)
    elif rid in (3, 4):
        error = 'Change failed: fixture. Change was not confirmed. ' if rid == 3 else ''
        emit(True, rid, error + 'PipeWire DND metadata sync failed.')
        time.sleep(.2)
        emit(False if rid == 3 else None)
    else:
        raise RuntimeError('Unexpected replay or extra write')
""")
            (root / "shell.qml").write_text("""import QtQuick
import Quickshell
import "." as Panel
Scope {
    property int step: 0
    property int ticks: 0
    Panel.ToggleState { id: state }
    Timer {
        interval: 20; running: true; repeat: true
        onTriggered: {
            if (step === 0 && state.enabled === false) {
                if (state.soundSyncFailed) throw new Error("Default not false");
                state.setEnabled(true); step = 1;
            } else if (step === 1 && !state.busy) {
                if (!state.soundSyncFailed || state.actionError || state.errorText)
                    throw new Error("Sync failure missing or duplicated");
                if (++ticks === 35) { state.setEnabled(true); step = 2; }
            } else if (step === 2) {
                if (state.busy) {
                    if (!state.soundSyncFailed) throw new Error("Busy or stale ack erased failure");
                } else {
                    if (state.soundSyncFailed) throw new Error("Clean write did not clear failure");
                    state.setEnabled(true); step = 3;
                }
            } else if (step === 3 && !state.busy) {
                if (!state.soundSyncFailed || state.actionError !== "Could not turn DND on.")
                    throw new Error("Appended sync failure hid the other write error");
                step = 4;
            } else if (step === 4 && state.enabled === false) {
                if (state.soundSyncFailed) throw new Error("Off did not clear failure");
                state.setEnabled(true); step = 5;
            } else if (step === 5 && !state.busy) {
                if (!state.soundSyncFailed || state.actionError || state.errorText)
                    throw new Error("Second sync failure missing or duplicated");
                step = 6;
            } else if (step === 6 && state.enabled === null) {
                if (state.soundSyncFailed) throw new Error("Unknown did not clear failure");
                console.log("DND_SOUND_SYNC_OK"); Qt.quit();
            }
        }
    }
}
""")
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            environment = {key: value for key, value in os.environ.items()
                           if key not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")
                           and not key.startswith("HARMONY_")}
            environment.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="rhi",
                               QSG_RHI_BACKEND="opengl", PYTHONDONTWRITEBYTECODE="1",
                               XDG_RUNTIME_DIR=str(runtime), XDG_CACHE_HOME=str(root / "cache"),
                               XDG_STATE_HOME=str(root / "state"))
            result = subprocess.run(["quickshell", "--path", directory], check=False,
                                    capture_output=True, text=True, timeout=8, env=environment)
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("DND_SOUND_SYNC_OK", output)
            self.assertIn("Change failed: fixture. Change was not confirmed. PipeWire DND metadata sync failed.", output)


if __name__ == "__main__":
    unittest.main()
