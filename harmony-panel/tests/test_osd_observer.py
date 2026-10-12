"""Resident admission/readback, using synthetic devices and a private wpctl stub."""

import json
import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

PANEL = Path(__file__).resolve().parents[1]
SOURCE = """import QtQuick
import Quickshell
import Quickshell.Io
Scope {
    QtObject {
        id: audio
        property bool available: true
        property real volume: .5
        property bool muted: false
        property var node: ({id: 42})
        property int writes: 0
        property int keyReadbacks: 0
        property var keyReadbackMuted: null
        property bool delayed: false
        function setVolume(value) { writes++; if (!delayed) volume = value; }
        function keyReadback(muted) { keyReadbacks++; keyReadbackMuted = muted; }
    }
    OsdState { id: state; screens: [{name: "fixture"}]; audioInput: audio; audioOutput: audio }
    QtObject {
        id: fixtureController
        property var pending: state.pending
        property bool staleConfirm: false
        property int confirmations: 0
        property string confirmationStatus: ""
        function audio(direction, delta, monitor, externalWrite) { return state.audio(direction, delta, monitor, externalWrite); }
        function externalWriteFinished(action) { state.externalWriteFinished(action); }
        function clearTarget(action) { state.clearTarget(action); }
        function cancelAudio(ticket) { state.cancelAudio(ticket); }
        function confirm(ticket, level, muted) {
            confirmations++;
            if (staleConfirm) state.cancelAudio(ticket);
            confirmationStatus = state.confirm(ticket, level, muted);
            return confirmationStatus;
        }
    }
    OsdAudioObserver { id: observer; controller: fixtureController }
    OsdRouting { id: routing; controller: state; audioObserver: observer }
    IpcHandler {
        target: "fixture"
        function snapshot(): string {
            return JSON.stringify({shown: state.shown, reading: state.snapshot, nativeWrites: audio.writes, volume: audio.volume, pending: !!state.pending, active: !!observer.active || observer.queue.length > 0, attempts: observer.attempts, keyReadbacks: audio.keyReadbacks, keyReadbackMuted: audio.keyReadbackMuted, confirmations: fixtureController.confirmations, confirmationStatus: fixtureController.confirmationStatus});
        }
        function burst(count: int): void {
            audio.delayed = true;
            for (let i = 0; i < count; i++) routing.admitV1("audio-output", 1, "", "");
        }
        function burstReplies(count: int): string {
            const replies = [];
            for (let i = 0; i < count; i++) replies.push(routing.admitV1("audio-output", 1, "", ""));
            return JSON.stringify(replies);
        }
        function removeDevice(): void { audio.node = {id: 43}; }
        function removeScreen(): void { state.screens = []; }
        function unavailable(): void { audio.available = false; }
        function comparison(): void { routing.layoutSupported = false; }
        function missingWriter(): void { observer.writeCommand = ["missing-fixture-command"]; }
        function fastWriter(): void { observer.writeCommand = ["fast-wpctl", "set-volume"]; }
        function staleConfirm(): void { fixtureController.staleConfirm = true; }
    }
}
"""
READER = """#!/usr/bin/python3
import json, os, sys, time
from pathlib import Path
options = json.loads(Path(os.environ['READ_OPTIONS']).read_text())
with open(os.environ['CALLS'], 'a') as log:
    log.write(json.dumps(sys.argv[1:]) + '\\n')
if sys.argv[1] == 'set-volume':
    time.sleep(options.get('write_delay', 0))
    sys.exit(3 if options.get('write_fail') else 0)
time.sleep(options.get('delay', 0))
if options.get('fail'): sys.exit(3)
print(options.get('output', 'Volume: 0.55'))
"""
FAST_WRITER = """#!/bin/sh
printf '["%s", "%s", "%s"]\\n' "$1" "$2" "$3" >> "$CALLS"
"""


class OsdObserverTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(
            prefix="osd-observer-", dir="/tmp/opencode"
        )
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name)
        self.config = root / "qml"
        self.config.mkdir()
        for name in ("OsdState.qml", "OsdRouting.qml", "OsdAudioObserver.qml"):
            (self.config / name).symlink_to(PANEL / name)
        (self.config / "shell.qml").write_text(SOURCE)
        runtime = root / "runtime"
        runtime.mkdir(mode=0o700)
        bin_dir = root / "bin"
        bin_dir.mkdir()
        (bin_dir / "timeout").symlink_to(shutil.which("timeout"))
        (bin_dir / "wpctl").write_text(READER)
        (bin_dir / "wpctl").chmod(0o755)
        (bin_dir / "fast-wpctl").write_text(FAST_WRITER)
        (bin_dir / "fast-wpctl").chmod(0o755)
        self.options = root / "read.json"
        self.calls = root / "calls"
        self.calls.write_text("")
        self.configure()
        self.env = os.environ | {
            "QT_QPA_PLATFORM": "offscreen",
            "QT_QUICK_BACKEND": "software",
            "XDG_RUNTIME_DIR": str(runtime),
            "XDG_CACHE_HOME": str(root / "cache"),
            "PATH": str(bin_dir),
            "READ_OPTIONS": str(self.options),
            "CALLS": str(self.calls),
        }
        self.env.pop("WAYLAND_DISPLAY", None)
        self.env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
        self.log = (root / "log").open("w+")
        self.addCleanup(self.log.close)
        self.process = subprocess.Popen(
            [shutil.which("quickshell"), "--path", str(self.config)],
            env=self.env,
            stdout=self.log,
            stderr=subprocess.STDOUT,
        )
        self.addCleanup(self.stop)
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            result = self.call("osd", "ready")
            if result.returncode == 0 and result.stdout.strip() == "true":
                break
            if self.process.poll() is not None:
                break
            time.sleep(0.02)
        self.assertEqual(result.stdout.strip(), "true", self.logs())

    def stop(self):
        self.process.terminate()
        try:
            self.process.wait(timeout=3)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait(timeout=3)

    def configure(self, **options):
        self.options.write_text(json.dumps(options))

    def logs(self):
        self.log.flush()
        self.log.seek(0)
        return self.log.read()

    def call(self, target, method, *args):
        return subprocess.run(
            [
                shutil.which("quickshell"),
                "ipc",
                "--path",
                str(self.config),
                "call",
                "--",
                target,
                method,
                *map(str, args),
            ],
            env=self.env,
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )

    def snapshot(self):
        state = json.loads(self.call("fixture", "snapshot").stdout)
        self.assertEqual(state["nativeWrites"], 0, "wpctl must be the only write owner")
        calls = [json.loads(line) for line in self.calls.read_text().splitlines()]
        state["writes"] = sum(call[0] == "set-volume" for call in calls)
        return state

    def admit(self, action="audio-output", value=5, monitor=""):
        return self.call("osd", "admitV1", action, value, "", monitor).stdout.strip()

    def settled(self):
        deadline = time.monotonic() + 3
        while time.monotonic() < deadline:
            state = self.snapshot()
            if not state["pending"] and not state["active"]:
                return state
            time.sleep(0.01)
        self.fail(self.logs())

    def test_admission_does_not_claim_success_before_delayed_read(self):
        self.configure(delay=0.2)
        self.assertEqual(self.admit(), "accepted")
        state = self.snapshot()
        self.assertLessEqual(state["writes"], 1)  # Admission may precede exec.
        self.assertFalse(state["shown"])
        state = self.settled()
        self.assertTrue(state["shown"], self.logs())
        self.assertEqual(state["reading"]["level"], 0.55)
        self.assertEqual(state["writes"], 1)

    def test_burst_counts_every_delta_coalesces_reads_rejects_old_ticket(self):
        self.configure(delay=0.15, output="Volume: 0.60")
        # Ten Python startups must not consume the production readback deadline.
        writer = self.call("fixture", "fastWriter")
        self.assertEqual(writer.returncode, 0, writer.stderr)
        self.call("fixture", "burst", 10)
        state = self.settled()
        self.assertEqual(state["writes"], 10)
        self.assertTrue(state["shown"], self.logs())
        self.assertEqual(state["reading"]["level"], 0.6)
        self.assertEqual(state["attempts"], 1)  # final admission's one fresh read
        calls = [json.loads(line) for line in self.calls.read_text().splitlines()]
        self.assertEqual(sum(call[0] == "get-volume" for call in calls), 1)
        targets = [float(call[2]) for call in calls if call[0] == "set-volume"]
        self.assertEqual([round(value * 100) for value in targets], list(range(51, 61)))

    def test_quantized_hardware_displays_actual_readback_not_requested_target(self):
        self.configure(output="Volume: 0.50 [MUTED]")
        self.assertEqual(self.admit(), "accepted")
        state = self.settled()
        self.assertTrue(state["shown"], self.logs())
        self.assertTrue(state["reading"]["muted"])
        self.assertEqual(state["reading"]["level"], 0.5)
        self.assertEqual(state["writes"], 1)
        self.assertEqual(state["attempts"], 1)

    def test_shown_readback_calls_key_readback_once_with_muted_bool(self):
        for count, muted in enumerate((True, False), start=1):
            with self.subTest(muted=muted):
                self.configure(output="Volume: 0.55" + (" [MUTED]" if muted else ""))
                self.assertEqual(self.admit(), "accepted")
                state = self.settled()
                self.assertTrue(state["shown"], self.logs())
                self.assertEqual(state["confirmationStatus"], "shown")
                self.assertEqual(state["confirmations"], count)
                self.assertEqual(state["keyReadbacks"], count)
                self.assertIs(state["keyReadbackMuted"], muted)
                self.assertIs(state["reading"]["muted"], muted)

    def test_stale_confirmation_does_not_call_key_readback(self):
        self.configure(output="Volume: 0.55 [MUTED]")
        result = self.call("fixture", "staleConfirm")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.admit(), "accepted")
        state = self.settled()
        self.assertFalse(state["shown"])
        self.assertEqual(state["confirmations"], 1)
        self.assertEqual(state["confirmationStatus"], "stale")
        self.assertEqual(state["keyReadbacks"], 0)
        self.assertIsNone(state["keyReadbackMuted"])
        self.assertEqual(state["attempts"], 1)

    def test_invalid_unavailable_and_removed_monitor_are_predispatch(self):
        self.assertEqual(self.admit(value=101), "invalid")
        self.assertEqual(self.admit(value=1.5), "invalid")
        self.assertEqual(self.admit(action="execute"), "invalid")
        self.assertEqual(self.admit(monitor="removed"), "rejected")
        self.call("fixture", "unavailable")
        self.assertEqual(self.admit(), "rejected")
        self.call("fixture", "comparison")
        self.assertEqual(self.admit(), "unavailable")
        self.assertEqual(self.snapshot()["writes"], 0)

    def test_device_removal_discards_inflight_observation(self):
        self.configure(delay=0.3)
        self.assertEqual(self.admit(), "accepted")
        self.call("fixture", "removeDevice")
        state = self.settled()
        self.assertFalse(state["shown"])
        self.assertEqual(state["writes"], 1)

    def test_screen_removal_discards_inflight_observation(self):
        self.configure(delay=0.3)
        self.assertEqual(self.admit(), "accepted")
        self.call("fixture", "removeScreen")
        self.assertFalse(self.settled()["shown"])

    def test_failed_read_is_logged_without_display_or_replay(self):
        self.configure(fail=True)
        self.assertEqual(self.admit(), "accepted")
        state = self.settled()
        self.assertFalse(state["shown"])
        self.assertEqual(state["writes"], 1)
        self.assertEqual(state["confirmations"], 0)
        self.assertEqual(state["keyReadbacks"], 0)
        self.assertIsNone(state["keyReadbackMuted"])
        self.assertIn("reason=read_failed", self.logs())

    def test_invalid_read_never_confirms(self):
        self.configure(output="Volume: nonsense")
        self.assertEqual(self.admit(), "accepted")
        state = self.settled()
        self.assertFalse(state["shown"])
        self.assertEqual(state["writes"], 1)
        self.assertEqual(state["confirmations"], 0)
        self.assertEqual(state["keyReadbacks"], 0)
        self.assertIsNone(state["keyReadbackMuted"])
        self.assertIn("reason=invalid_readback", self.logs())

    def test_display_supersedes_inflight_audio_without_another_write(self):
        self.configure(delay=0.3)
        self.assertEqual(self.admit(), "accepted")
        self.assertEqual(self.admit("present-keyboard", 0.3), "accepted")
        state = self.settled()
        self.assertTrue(state["shown"])
        self.assertEqual(state["reading"]["kind"], "keyboard")
        self.assertEqual(state["writes"], 1)

    def test_zero_only_observes_no_mutation(self):
        self.assertEqual(self.admit(value=0), "accepted")
        state = self.settled()
        self.assertTrue(state["shown"], self.logs())
        self.assertEqual(state["writes"], 0)

    def test_slow_reader_is_bounded_without_display_or_replay(self):
        self.configure(delay=5)
        self.assertEqual(self.admit(), "accepted")
        state = self.settled()
        self.assertFalse(state["shown"])
        self.assertEqual(state["writes"], 1)
        self.assertIn("reason=read_failed", self.logs())

    def test_failed_write_never_reads_or_replays(self):
        self.configure(write_fail=True)
        self.assertEqual(self.admit(), "accepted")
        state = self.settled()
        self.assertFalse(state["shown"])
        self.assertEqual(state["writes"], 1)
        self.assertNotIn("get-volume", self.calls.read_text())
        self.assertIn("reason=write_failed", self.logs())

    def test_missing_write_executable_is_logged_without_native_fallback(self):
        self.call("fixture", "missingWriter")
        self.assertEqual(self.admit(), "accepted")
        state = self.settled()
        self.assertFalse(state["shown"])
        self.assertEqual(state["writes"], 0)
        self.assertIn("reason=write_failed", self.logs())

    def test_queued_old_device_writes_are_not_sent_to_replacement(self):
        self.configure(write_delay=0.3)
        self.call("fixture", "burst", 5)
        self.call("fixture", "removeDevice")
        state = self.settled()
        self.assertEqual(state["writes"], 1)
        self.assertFalse(state["shown"])
        self.assertIn("reason=device_changed_before_write", self.logs())

    def test_superseded_feedback_does_not_cancel_admitted_writes(self):
        self.configure(write_delay=0.1)
        self.call("fixture", "burst", 3)
        self.assertEqual(self.admit("present-keyboard", 0.3), "accepted")
        state = self.settled()
        self.assertEqual(state["writes"], 3)
        self.assertEqual(state["reading"]["kind"], "keyboard")
        self.assertNotIn("get-volume", self.calls.read_text())

    def test_overload_rejects_before_dispatch_and_preserves_all_admitted_writes(self):
        replies = json.loads(self.call("fixture", "burstReplies", 34).stdout)
        self.assertEqual(replies.count("accepted"), 33)
        self.assertEqual(replies.count("busy"), 1)
        state = self.settled()
        self.assertEqual(state["writes"], 33)

    def test_expired_feedback_does_not_drop_queued_delta_accumulator(self):
        self.configure(write_delay=0.03)
        self.call("fixture", "burst", 20)
        time.sleep(0.72)
        self.assertEqual(self.admit(value=1), "accepted")
        state = self.settled()
        self.assertEqual(state["writes"], 21)
        calls = [json.loads(line) for line in self.calls.read_text().splitlines()]
        targets = [float(call[2]) for call in calls if call[0] == "set-volume"]
        self.assertAlmostEqual(targets[-1], 0.71)


if __name__ == "__main__":
    unittest.main()
