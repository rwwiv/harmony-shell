"""Real root controller and IPC facade, fake persistent helper, no mapped window."""

import json
import os
import re
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

PANEL = Path(__file__).resolve().parents[1]


class NativeTests(unittest.TestCase):
    def test_rapid_press_release_routes_before_streaming_confirmation(self):
        with tempfile.TemporaryDirectory(prefix="dictation-rapid-", dir=PANEL / "tests") as directory:
            root = Path(directory)
            for name in ("DictationState.qml", "DictationRouting.qml", "Dictation.js"):
                (root / name).symlink_to(PANEL / name)
            (root / "fake.py").write_text('''import json,os,pathlib,selectors,sys,time
sys.path.insert(0, TESTS)
from test_dictation_worker import Fake, worker
root = pathlib.Path(__file__).parent
class Delayed(Fake):
    def __init__(self):
        super().__init__()
        self.ready = None
    def record(self, op):
        super().record(op)
        with (root / 'calls').open('a') as log: log.write(op + '\\n')
        if op == 'start': self.ready = time.monotonic() + .15
        else: self.state, self.ready = 'idle', None
    def observe(self):
        if self.ready is not None and time.monotonic() >= self.ready:
            self.state = 'streaming'
        return self.state
backend = Delayed()
owner = worker.Worker(backend, lambda v: print(json.dumps(v), flush=True),
                      lambda *v: print(repr(v), file=sys.stderr, flush=True))
with selectors.DefaultSelector() as poll:
    poll.register(sys.stdin, selectors.EVENT_READ)
    buffer = b''
    while True:
        for key, _ in poll.select(.02):
            chunk = os.read(key.fd, 4096)
            if not chunk: sys.exit(0)
            buffer += chunk
            while b'\\n' in buffer:
                line, buffer = buffer.split(b'\\n', 1)
                owner.accept(json.loads(line))
        owner.tick()
'''.replace("TESTS", repr(str(PANEL / "tests"))))
            command = json.dumps([sys.executable, "-B", str(root / "fake.py")])
            (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import "." as Panel
Scope {
    property bool sent: false
    Panel.DictationState { id: state; active: true; workerCommand: COMMAND }
    Panel.DictationRouting { id: routing; controller: state }
    Timer {
        interval: 10; running: true; repeat: true
        onTriggered: {
            if (!routing.available()) return;
            if (!sent) {
                if (!routing.start() || !routing.stop()) throw new Error("Request rejected");
                if (state.snapshot.state !== "idle") throw new Error("Expected unconfirmed start");
                sent = true;
            } else if (state.snapshot.id === 2 && state.snapshot.state === "idle") {
                // Acceptance itself also publishes idle; allow enough time for
                // delayed streaming observation and the queued stop dispatch.
                finish.start();
            }
        }
    }
    Timer { id: finish; interval: 400; onTriggered: { console.log("RAPID_OK"); Qt.quit(); } }
}
'''.replace("COMMAND", command))
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            runtime_fd = os.open(runtime, os.O_RDONLY | os.O_DIRECTORY)
            self.addCleanup(os.close, runtime_fd)
            env = os.environ | {"QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": f"/proc/self/fd/{runtime_fd}",
                                "XDG_CACHE_HOME": str(root / "cache"), "XDG_STATE_HOME": str(root / "state")}
            env.pop("WAYLAND_DISPLAY", None)
            result = subprocess.run(["quickshell", "--path", directory], capture_output=True,
                                    text=True, timeout=5, env=env, pass_fds=(runtime_fd,))
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("RAPID_OK", output)
            # IpcHandler warns about the controller QVariant in the existing
            # facade; it is not an IPC property and is not part of this contract.
            self.assertNotRegex(output, r"(?:ReferenceError|TypeError|Error:|ERROR)")
            self.assertEqual((root / "calls").read_text().splitlines(), ["start", "stop"])

    def test_root_snapshot_renders_all_dropdowns_through_shared_module(self):
        self.render_dropdowns("whisper")

    def test_parakeet_root_snapshot_renders_fixed_language_and_native_dropdowns(self):
        self.render_dropdowns("parakeet")

    def render_dropdowns(self, engine):
        with tempfile.TemporaryDirectory(prefix="dictation-choices-", dir=PANEL / "tests") as directory:
            root = Path(directory)
            for name in ("DictationState.qml", "DictationSettings.qml", "Dictation.js", "AudioIcons.js", "UtilityIcon.qml", "GlyphIcon.qml", "CustomIcon.qml", "components"):
                (root / name).symlink_to(PANEL / name)
            choices = {
                "whisper.model": ["base.en"],
                "whisper.language": ["auto", "en", "fr", "de", "it", "es", "pt", "nl", "pl", "zh", "ja", "ko", "ru", "ar"],
                "audio.device": ["default", "jack", "pipewire", "pulse", "fixture-input-1", "fixture-input-2", "fixture-input-3"],
                "output.mode": ["type", "clipboard", "paste", "file"],
            }
            if engine == "parakeet":
                choices = {"parakeet.model": ["parakeet-unified-en-0.6b"],
                           "audio.device": choices["audio.device"], "output.mode": choices["output.mode"]}
            snapshot = dict(version=1, engine=engine, available=True, settingsAvailable=True, state="idle", elapsed=None,
                            configured={key: values[0] for key, values in choices.items()}, applied={},
                            choices=choices, pending={}, phase="idle", error="", id=0)
            (root / "fake.py").write_text(
                "import pathlib,sys\nprint(" + repr(json.dumps(snapshot)) + ", flush=True)\n"
                "for line in sys.stdin:\n"
                "    pathlib.Path(__file__).with_name('requests').write_text(line)\n"
                "    raise RuntimeError('Unexpected mutation')\n")
            command = json.dumps([sys.executable, "-B", str(root / "fake.py")])
            (root / "shell.qml").write_text('''import QtQuick
import QtQuick.Window
import Quickshell
import "." as Panel
Scope {
    Panel.DictationState { id: state; active: true; workerCommand: COMMAND }
    Window {
        width: 400; height: 850; visible: true
        Item {
            id: host
            anchors.fill: parent
            Panel.DictationSettings {
                id: settings
                width: 360; controller: state; expanded: true
                popupHost: host; animationsEnabled: false
            }
        }
    }
    Timer {
        id: probe
        property int field: 0
        property bool opening: true
        interval: 40; running: true; repeat: true
        onTriggered: {
            try {
                inspectDropdown();
            } catch (error) {
                stop();
                console.error("DICTATION_CHOICES_FAILED: field=" + field
                              + " opening=" + opening + " engine=" + state.snapshot.engine
                              + ": " + error);
                Qt.exit(1);
            }
        }
        function inspectDropdown() {
            if (!state.settingsAvailable) return;
            if (state.snapshot.engine === "parakeet" && field === 1) {
                const row = settings.fieldAt(field);
                if (row.selector.visible) throw new Error("Parakeet language must be read-only");
                field++;
            }
            const choice = settings.fieldAt(field).selector;
            if (opening) {
                choice.popup.open();
                opening = false;
                return;
            }
            const list = choice.popup.list;
            const option = list.itemAtIndex(0);
            if (!choice.popup.opened || list.count !== choice.count || !option
                    || list.height <= 0 || list.width <= 0 || !list.clip
                    || !option.visible || option.label.text !== choice.model[0]
                    || option.contentItem.width <= 0 || choice.popup.host !== host
                    || choice.popup.width !== choice.width || option.width !== list.width
                    || !option.selectionIndicator || !option.selectionIndicatorTrailing
                    || !option.selectionMarked || !option.Accessible.checkable
                    || !option.Accessible.checked)
                throw new Error("Dropdown has no visible choices: " + field);
            const position = option.mapToItem(host, 0, 0);
            if (position.y < 0 || position.y + option.height > host.height)
                throw new Error("Dropdown clipped by host");
            console.log("CHOICES:" + field + ":" + list.count + ":" + list.height);
            choice.popup.close();
            opening = true;
            if (++field === 4) {
                console.log("DICTATION_CHOICES_OK");
                Qt.quit();
            }
        }
    }
    Timer {
        interval: 6000; running: true
        onTriggered: {
            probe.stop();
            console.error("DICTATION_CHOICES_FAILED: fixture deadline: field=" + probe.field
                          + " opening=" + probe.opening
                          + " settingsAvailable=" + state.settingsAvailable
                          + " snapshot=" + JSON.stringify(state.snapshot));
            Qt.exit(1);
        }
    }
}
'''.replace("COMMAND", command))
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            runtime_fd = os.open(runtime, os.O_RDONLY | os.O_DIRECTORY)
            self.addCleanup(os.close, runtime_fd)
            env = os.environ | {"QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": f"/proc/self/fd/{runtime_fd}",
                                "XDG_CACHE_HOME": str(root / "cache"), "XDG_STATE_HOME": str(root / "state")}
            env.pop("WAYLAND_DISPLAY", None)
            result = subprocess.run(["quickshell", "--path", directory], capture_output=True,
                                    text=True, timeout=8, env=env, pass_fds=(runtime_fd,))
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("DICTATION_CHOICES_OK", output)
            self.assertNotRegex(output, r"(?:ReferenceError|TypeError|Error:|WARN)")
            self.assertFalse((root / "requests").exists(), "Dropdown inspection mutated worker settings")
            for index, values in zip([0, 2, 3] if engine == "parakeet" else range(4), choices.values()):
                self.assertIn(f"CHOICES:{index}:{len(values)}:", output)

    def test_lightweight_cli_routes_to_private_fixture_only(self):
        with tempfile.TemporaryDirectory(prefix="dictation-ipc-", dir=PANEL / "tests") as directory:
            root = Path(directory)
            (root / "DictationRouting.qml").symlink_to(PANEL / "DictationRouting.qml")
            (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import "." as Panel
Scope {
    QtObject {
        id: fake
        property bool available: true
        function record(operation) { console.log("FAKE_RECORD:" + operation); return true; }
    }
    Panel.DictationRouting { controller: fake }
}
''')
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            # Long persistent staging paths exceed sockaddr_un.sun_path. The FD
            # names the same private directory without writing outside staging.
            runtime_fd = os.open(runtime, os.O_RDONLY | os.O_DIRECTORY)
            self.addCleanup(os.close, runtime_fd)
            env = os.environ | {"QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": f"/proc/self/fd/{runtime_fd}",
                                "XDG_CACHE_HOME": str(root / "cache"), "XDG_STATE_HOME": str(root / "state"),
                                "HARMONY_PANEL_CONFIG": directory}
            env.pop("WAYLAND_DISPLAY", None)
            with subprocess.Popen(["quickshell", "--path", directory], stdout=subprocess.PIPE,
                                  stderr=subprocess.PIPE, text=True, env=env, pass_fds=(runtime_fd,)) as process:
                try:
                    deadline = time.monotonic() + 3
                    while True:
                        result = subprocess.run(["bash", str(PANEL / "dictation.sh"), "available"],
                                                capture_output=True, text=True, env=env, timeout=4, pass_fds=(runtime_fd,))
                        if result.returncode == 0 or time.monotonic() >= deadline:
                            break
                        time.sleep(.05)
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                    for operation in ("start", "stop", "toggle"):
                        result = subprocess.run(["bash", str(PANEL / "dictation.sh"), operation],
                                                capture_output=True, text=True, env=env, timeout=4, pass_fds=(runtime_fd,))
                        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                finally:
                    process.terminate()
                    stdout, stderr = process.communicate(timeout=3)
                for operation in ("start", "stop", "toggle"):
                    self.assertEqual((stdout + stderr).count("FAKE_RECORD:" + operation), 1)

    def test_live_settings_gate_closes_worker_and_never_replays_after_crash_or_enable(self):
        with tempfile.TemporaryDirectory(prefix="dictation-native-", dir=PANEL / "tests") as directory:
            root = Path(directory)
            for name in ("DictationState.qml", "DictationRouting.qml", "Dictation.js", "PanelSettings.qml", "Settings.js", "components"):
                (root / name).symlink_to(PANEL / name)
            binding = re.search(r'DictationState\s*\{\s*id: dictationService\s*active: ([^\n]+)',
                                (PANEL / "shell.qml").read_text()).group(1)
            settings_path = root / "settings.json"
            settings_path.write_text('{}')
            (root / "fake.py").write_text('''import json,pathlib,sys
root = pathlib.Path(__file__).parent
p = root / 'starts'
generation = int(p.read_text()) + 1 if p.exists() else 1
p.write_text(str(generation))
def emit(state, ident=0):
    print(json.dumps(dict(version=1, engine='', available=True, settingsAvailable=False,
        state=state, elapsed=None, configured={}, applied={}, choices={}, pending={},
        phase='idle', error='', id=ident)), flush=True)
emit('idle')
for line in sys.stdin:
    request = json.loads(line)
    with (root / 'requests').open('a') as output:
        output.write(json.dumps(dict(generation=generation, op=request['op'])) + '\\n')
    if request['op'] == 'start':
        emit('recording', request['id'])
    else:
        print('PRIVATE_FIXTURE_STDERR', file=sys.stderr, flush=True)
        print('malformed snapshot', flush=True)
''')
            command = json.dumps([sys.executable, "-B", str(root / "fake.py")])
            (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import Quickshell.Io
import "." as Panel
Scope {
    id: root
    property int step: 0
    property int polls: 0
    Panel.PanelSettings { id: settings; path: Quickshell.env("TEST_SETTINGS") }
    FileView { id: settingsWriter; path: settings.path }
    Panel.DictationState { id: state; active: ACTIVE_BINDING; workerCommand: COMMAND }
    Panel.DictationRouting { id: routing; controller: state }
    Timer {
        interval: 25; running: true; repeat: true
        onTriggered: {
            root.polls++;
            if (root.step === 0 && root.polls > 5) {
                if (state.started || routing.available() || routing.start())
                    throw new Error("Default settings launched worker or accepted action");
                settingsWriter.setText('{"dictation":{"enabled":true}}');
                root.step = 1;
            } else if (root.step === 1 && routing.available()) {
                if (!routing.start()) throw new Error("Start rejected");
                root.step = 2;
            } else if (root.step === 2 && state.snapshot.state === "recording") {
                if (state.feedback !== "Recording") throw new Error("Invented timer");
                if (!routing.stop()) throw new Error("Stop rejected");
                root.step = 3;
            } else if (root.step === 3 && !state.started) {
                if (state.feedback !== "Dictation unknown") throw new Error("Lost active uncertainty");
                root.step = 4;
            } else if (root.step === 4 && routing.available()) {
                if (state.snapshot.state !== "idle") throw new Error("Bad recovered state");
                root.step = 5;
                root.polls = 0;
            } else if (root.step === 5 && root.polls > 10) {
                settingsWriter.setText('{"dictation":{"enabled":false}}');
                root.step = 6;
            } else if (root.step === 6 && !state.active && !state.started) {
                if (routing.available() || routing.settingsAvailable() || routing.start())
                    throw new Error("Disabled settings accepted action");
                root.step = 7;
                root.polls = 0;
            } else if (root.step === 7 && root.polls > 10) {
                if (state.started) throw new Error("Disabled worker restarted");
                settingsWriter.setText('{"dictation":{"enabled":true}}');
                root.step = 8;
            } else if (root.step === 8 && routing.available()) {
                if (state.snapshot.state !== "idle") throw new Error("Replayed action on enable");
                root.step = 9;
                root.polls = 0;
            } else if (root.step === 9 && root.polls > 10) {
                console.log("DICTATION_NATIVE_OK");
                Qt.quit();
            }
        }
    }
}
'''.replace("COMMAND", command).replace("ACTIVE_BINDING", binding))
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            env = os.environ | {"QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(runtime),
                                "TEST_SETTINGS": str(settings_path),
                                "XDG_CACHE_HOME": str(root / "cache"), "XDG_STATE_HOME": str(root / "state")}
            env.pop("WAYLAND_DISPLAY", None)
            result = subprocess.run(["quickshell", "--path", directory], capture_output=True,
                                    text=True, timeout=12, env=env)
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("DICTATION_NATIVE_OK", output)
            self.assertNotIn("PRIVATE_FIXTURE_STDERR", output)
            self.assertEqual((root / "starts").read_text(), "3")
            requests = [json.loads(line) for line in (root / "requests").read_text().splitlines()]
            self.assertEqual(requests, [{"generation": 1, "op": "start"}, {"generation": 1, "op": "stop"}])


if __name__ == "__main__":
    unittest.main()
