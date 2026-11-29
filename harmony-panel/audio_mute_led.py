#!/usr/bin/env python3
"""Mirror confirmed default-device mute to keyboard LEDs, never change audio.

pactl subscribes before the initial read; subsequent server/device events and a
30-second reconciliation cover default changes, reconnects and other LED writers.
The owning shell keeps stdin open. EOF or SIGTERM stops and reaps the subscriber.
"""

import argparse
import ctypes
import functools
import json
import os
from pathlib import Path
import selectors
import signal
import subprocess
import sys
import time


CALL_TIMEOUT = 2
RECONCILE_SECONDS = 30
DEVICES = {"sink": "platform::mute", "source": "platform::micmute"}


def child_setup(parent_pid):
    # Quickshell SIGKILLs Process on reload. The helper is single-threaded, so a
    # pre-exec hook is safe; kill every child even when finally cannot run.
    libc = ctypes.CDLL(None, use_errno=True)
    if libc.prctl(1, signal.SIGKILL, 0, 0, 0) != 0:  # PR_SET_PDEATHSIG
        raise OSError(ctypes.get_errno(), "PR_SET_PDEATHSIG failed")
    if os.getppid() != parent_pid:
        os._exit(1)


def command(argv):
    result = subprocess.run(argv, capture_output=True, text=True, timeout=CALL_TIMEOUT,
                            env=os.environ | {"LC_ALL": "C"},
                            preexec_fn=functools.partial(child_setup, os.getpid()))
    if result.returncode:
        raise RuntimeError(f"{argv[0]} exit={result.returncode}: {result.stderr.strip()[:400]}")
    return result.stdout.strip()


class Mirror:
    def __init__(self, led_root):
        self.led_root = led_root
        self.errors = {}

    def report(self, direction, error):
        if self.errors.get(direction) == error:
            return
        self.errors[direction] = error
        print(json.dumps({"level": "warning" if error else "info",
                          "operation": "audio_mute_led", "direction": direction,
                          "led": DEVICES[direction], "error": error,
                          "retry_seconds": RECONCILE_SECONDS if error else 0}),
              file=sys.stderr, flush=True)

    def sync(self):
        for direction, led in DEVICES.items():
            brightness = self.led_root / led / "brightness"
            try:
                if not brightness.exists():
                    continue  # Machines without these LEDs need no permission changes.
                target = command(["pactl", "get-default-" + direction])
                if not target:
                    raise ValueError("default device unavailable; LED left unchanged")
                result = command(["pactl", "get-" + direction + "-mute", target])
                if result not in {"Mute: yes", "Mute: no"}:
                    raise ValueError("invalid mute readback; LED left unchanged")
                # Do not apply a readback from a device that stopped being default.
                if target != command(["pactl", "get-default-" + direction]):
                    continue
                value = "1" if result == "Mute: yes" else "0"
                if brightness.read_text().strip() != value:
                    # Keep the existing helper's brightnessctl/logind permission path.
                    # Avoid redundant zero writes, which can detach kernel triggers.
                    command(["brightnessctl", "--device=" + led, "set", value])
                    if brightness.read_text().strip() != value:
                        raise RuntimeError("LED write not confirmed: " + str(brightness))
                if self.errors.get(direction):
                    self.report(direction, "")
            except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
                self.report(direction, f"{type(error).__name__}: {error}")


def monitor(led_root):
    if not any((led_root / led / "brightness").exists() for led in DEVICES.values()):
        return
    stopping = False

    def stop(_signum, _frame):
        nonlocal stopping
        stopping = True

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    mirror = Mirror(led_root)
    # stderr goes to the owner, never an undrained subprocess pipe.
    subscriber = subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE,
                                  env=os.environ | {"LC_ALL": "C"},
                                  preexec_fn=functools.partial(child_setup, os.getpid()))
    try:
        with selectors.DefaultSelector() as selector:
            selector.register(sys.stdin, selectors.EVENT_READ, "owner")
            selector.register(subscriber.stdout, selectors.EVENT_READ, "events")
            pending = b""
            next_sync = 0.0
            while not stopping:
                now = time.monotonic()
                if now >= next_sync:
                    mirror.sync()
                    next_sync = time.monotonic() + RECONCILE_SECONDS
                for key, _ in selector.select(min(1.0, max(0.0, next_sync - time.monotonic()))):
                    data = os.read(key.fd, 65536)
                    if key.data == "owner":
                        if not data:
                            return
                        continue
                    if not data:
                        raise RuntimeError("pactl subscription closed; reconnect required")
                    pending += data
                    lines = pending.split(b"\n")
                    pending = lines.pop()
                    if any(b" on sink #" in line or b" on source #" in line
                           or b" on server #" in line for line in lines):
                        # Coalesce bursts without postponing an already scheduled read.
                        next_sync = min(next_sync, time.monotonic() + 0.05)
                    if len(pending) > 65536:
                        raise ValueError("oversized pactl subscription event")
    finally:
        if subscriber.poll() is None:
            subscriber.terminate()
        try:
            subscriber.wait(timeout=1)
        except subprocess.TimeoutExpired:
            subscriber.kill()
            subscriber.wait(timeout=1)
        subscriber.stdout.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--led-root", type=Path, default=Path("/sys/class/leds"))
    args = parser.parse_args()
    try:
        monitor(args.led_root)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        print(json.dumps({"level": "error", "operation": "audio_mute_led_monitor",
                          "error": f"{type(error).__name__}: {error}"}), file=sys.stderr, flush=True)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
