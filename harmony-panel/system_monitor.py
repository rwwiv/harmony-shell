#!/usr/bin/env python3
"""Panel child: stdin bytes 0/1 select hidden/expanded; stdout is JSON lines."""

import json
import math
import os
from pathlib import Path
import select
import sys
import time

# Keep the cached snapshot stable through the 180 ms disclosure animation.
EXPANSION_REFRESH_SECONDS = 0.25


class Cpu:
    def __init__(self):
        self.previous = None

    def __call__(self):
        with open("/proc/stat", encoding="ascii") as source:
            name, *fields = source.readline().split()
        if name != "cpu" or len(fields) < 4:
            raise ValueError("invalid aggregate CPU counters")
        # Guest time is already counted in user and nice.
        ticks = list(map(int, fields[:8]))
        total, idle = sum(ticks), sum(ticks[3:5])
        previous = self.previous
        self.previous = total, idle
        if previous is None:
            return {"cpu": None}
        elapsed, resting = total - previous[0], idle - previous[1]
        if elapsed <= 0 or not 0 <= resting <= elapsed:
            raise ValueError("invalid CPU delta")
        return {"cpu": 1 - resting / elapsed}


def memory():
    fields = {}
    with open("/proc/meminfo", encoding="ascii") as source:
        for line in source:
            key, value = line.split(":", 1)
            if key in ("MemTotal", "MemAvailable"):
                amount, unit = value.split()
                if unit != "kB":
                    raise ValueError("invalid memory unit")
                fields[key] = int(amount)
            if len(fields) == 2:
                break
    total, available = fields["MemTotal"], fields["MemAvailable"]
    if total <= 0 or not 0 <= available <= total:
        raise ValueError("invalid memory counters")
    return {"memory": 1 - available / total}


def uptime():
    seconds = float(Path("/proc/uptime").read_text().split()[0])
    if not math.isfinite(seconds) or seconds < 0:
        raise ValueError("invalid uptime")
    return {"uptimeSeconds": seconds}


def disk():
    fs = os.statvfs("/")
    # Match df -P: exclude reserved blocks and round up to whole percent.
    used = fs.f_blocks - fs.f_bfree
    total = used + fs.f_bavail
    if total <= 0 or not 0 <= used <= total:
        raise ValueError("invalid root filesystem counters")
    return {"disk": math.ceil(100 * used / total) / 100}


class Temperature:
    def __init__(self):
        self.sensor = None

    @staticmethod
    def supported(path):
        try:
            return (path / "name").read_text().strip() in ("coretemp", "k10temp")
        except OSError:
            return False

    def __call__(self):
        # hwmon indexes can be reassigned after device changes.
        if not self.sensor or not self.supported(self.sensor):
            self.sensor = next((path for path in sorted(Path("/sys/class/hwmon").glob("hwmon*"))
                                if self.supported(path) and (path / "temp1_input").exists()), None)
        if not self.sensor:
            raise ValueError("no supported CPU temperature sensor")
        try:
            degrees = int((self.sensor / "temp1_input").read_text()) / 1000
        except (OSError, ValueError):
            self.sensor = None
            raise
        # HIGH is optional; never substitute the critical shutdown limit.
        try:
            high = int((self.sensor / "temp1_max").read_text()) / 1000
        except (OSError, ValueError):
            high = None
        return {"temperature": degrees, "temperatureHigh": high}


class Sampler:
    def __init__(self):
        # Reader, hidden seconds, expanded seconds.
        self.sources = {
            "cpu": (Cpu(), 15, 2),
            "memory": (memory, 15, 2),
            "temperature": (Temperature(), 15, 2),
            "disk": (disk, 300, 30),
            "uptimeSeconds": (uptime, 300, 60),
        }
        self.active = False
        self.due = dict.fromkeys(self.sources, 0)
        self.failed = set()
        self.snapshot = {}

    def sample(self, now):
        sampled = False
        for name, (read, hidden, expanded) in self.sources.items():
            if self.due[name] > now:
                continue
            sampled = True
            self.due[name] = now + (expanded if self.active else hidden)
            try:
                self.snapshot.update(read())
                self.failed.discard(name)
            except (OSError, ValueError, KeyError, IndexError) as error:
                if name not in self.failed:
                    print(f"operation=sample field={name} error={error}", file=sys.stderr, flush=True)
                self.failed.add(name)
                self.snapshot[name] = None
                if name == "temperature":
                    self.snapshot["temperatureHigh"] = None
            if name == "cpu" and name not in self.failed:
                if self.snapshot[name] is None:
                    self.due[name] = now + 0.12
                elif self.due["memory"] > now:
                    # Rejoin the shared tick after the startup delta.
                    self.due[name] = self.due["memory"]
        return self.snapshot.copy() if sampled else None

    def delay(self, now):
        return max(0, min(self.due.values()) - now)

    def set_active(self, active, now):
        if active == self.active:
            return
        self.active = active
        for name, (_, hidden, _) in self.sources.items():
            # Never postpone the startup delta.
            if name == "cpu" and self.snapshot.get(name) is None and name not in self.failed:
                continue
            self.due[name] = now + (EXPANSION_REFRESH_SECONDS if active else hidden)


def main():
    sampler = Sampler()
    while True:
        snapshot = sampler.sample(time.monotonic())
        if snapshot is not None:
            print(json.dumps({"version": 1, **snapshot}, allow_nan=False, separators=(",", ":")), flush=True)

        if not select.select([sys.stdin], [], [], sampler.delay(time.monotonic()))[0]:
            continue
        command = os.read(sys.stdin.fileno(), 4096)
        if not command:
            return
        if command.strip(b"01"):
            raise ValueError("invalid visibility command")
        sampler.set_active(command.endswith(b"1"), time.monotonic())


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        pass
