"""Discover a brightness device or apply one absolute target, returning readback."""

import argparse
import functools
import json
import os
from pathlib import Path
import re
import subprocess
import sys

from audio_mute_led import child_setup
from compositor_backend import display_serial
from keyboard_backlight import THINKPAD_LED, read_thinkpad


ERRORS = (OSError, ValueError, TypeError, RuntimeError, subprocess.SubprocessError)
MAX_REQUEST = 16384


def command(argv, timeout=5):
    # Quickshell can SIGKILL its worker on reload. Reap the hardware child then too.
    result = subprocess.run(argv, capture_output=True, text=True, timeout=timeout,
                            env=os.environ | {"LC_ALL": "C"},
                            preexec_fn=functools.partial(child_setup, os.getpid()))
    if result.returncode:
        raise RuntimeError(f"{argv[0]} exit={result.returncode}: {result.stderr.strip()[:400]}")
    return result.stdout.strip()


def ddc_display(serial):
    if not serial:
        raise ValueError("output serial unavailable for DDC")
    output = command(["ddcutil-client", "list"])
    matches = []
    for display in ("\n" + output).split("\ndisplay: ")[1:]:
        fields = {}
        for line in display.splitlines():
            key, _, value = line.strip().partition(":")
            fields[key] = value.strip()
        if fields.get("serial_number") == serial:
            matches.append(fields.get("edid_base64_encoded"))
    if len(matches) > 1:
        raise ValueError("ambiguous DDC serial; brightness unchanged")
    if not matches:
        raise ValueError("no DDC display matches the output serial")
    if not matches[0]:
        raise ValueError("DDC EDID unavailable")
    return matches[0]


def ddc_read(display):
    output = command(["ddcutil-client", "--edid=" + display, "getvcp", "0x10"])
    current = re.search(r"vcp_current_value:\s+(\d+)", output)
    maximum = re.search(r"vcp_max_value:\s+(\d+)", output)
    if not current or not maximum:
        raise ValueError("DDC brightness readback missing")
    current, maximum = int(current[1]), int(maximum[1])
    if maximum <= 0 or not 0 <= current <= maximum:
        raise ValueError("invalid DDC brightness range")
    return current, maximum


def backlight_read(device=None):
    prefix = ["brightnessctl", "--device=" + device] if device else ["brightnessctl", "--class=backlight"]
    output = command(prefix + ["--machine-readable"])
    rows = output.splitlines()
    fields = rows[0].split(",") if len(rows) == 1 else []
    if len(fields) != 5 or not fields[0] or fields[1] != "backlight":
        raise ValueError("backlight readback missing")
    return {"backend": "backlight", "device": fields[0], "current": int(fields[2]),
            "maximum": int(fields[4]), "minimum": 1}


def keyboard_read(led_root):
    devices = sorted(led_root.glob("*kbd_backlight*"))
    if not devices:
        raise ValueError("keyboard backlight unavailable")
    led = devices[0]
    device = led.name
    if device == THINKPAD_LED:
        current, maximum = read_thinkpad(led)
    else:
        prefix = ["brightnessctl", "--device=" + device]
        maximum = int(command(prefix + ["max"]))
        current = int(command(prefix + ["get"]))
    return {"backend": "keyboard", "device": device, "current": current,
            "maximum": maximum, "minimum": 0}


def validate_reading(reading):
    if (not isinstance(reading, dict) or reading.get("backend") not in {"backlight", "ddc", "keyboard"}
            or not isinstance(reading.get("device"), str) or not reading["device"]
            or any(type(reading.get(key)) is not int for key in ("minimum", "maximum"))
            or not (("current" in reading and reading["current"] is None
                     and reading["backend"] == "keyboard" and reading["device"] == THINKPAD_LED)
                    or (type(reading.get("current")) is int and 0 <= reading["current"] <= reading["maximum"]))
            or not 0 <= reading["minimum"] <= reading["maximum"] or reading["maximum"] <= 0):
        raise ValueError("invalid brightness device/range")
    return reading


def read(kind, monitor, led_root=Path("/sys/class/leds"), *, compositor="default"):
    if kind not in {"brightness", "keyboard"} or not monitor:
        raise ValueError("invalid brightness request")
    if kind == "keyboard":
        return validate_reading(keyboard_read(led_root))
    internal_panel = monitor.startswith(("eDP", "LVDS", "DSI"))
    if not internal_panel and compositor == "default":
        raise ValueError("no brightness control for the selected output")
    serial = display_serial(compositor, monitor, command)
    if internal_panel:
        return validate_reading(backlight_read())
    display = ddc_display(serial)
    current, maximum = ddc_read(display)
    return validate_reading({"backend": "ddc", "device": display, "current": current,
                             "maximum": maximum, "minimum": 0})


def write(kind, monitor, expected, target, led_root=Path("/sys/class/leds"), *, compositor="default"):
    validate_reading(expected)
    if type(target) is not int or not expected["minimum"] <= target <= expected["maximum"]:
        raise ValueError("invalid absolute brightness target")
    # Revalidate identity/range before writing. A changed EDID, backlight,
    # range or removed monitor must not receive an old device's absolute target.
    actual = read(kind, monitor, led_root, compositor=compositor)
    identity = ("backend", "device", "minimum", "maximum")
    if any(actual[key] != expected[key] for key in identity):
        raise ValueError("brightness device/range changed; target discarded")
    if actual["current"] == target:
        return actual
    device = actual["device"]
    if actual["backend"] == "ddc":
        command(["ddcutil-client", "--edid=" + device, "setvcp", "0x10", str(target)])
        actual["current"], actual["maximum"] = ddc_read(device)
    else:
        command(["brightnessctl", "--device=" + device, "set", str(target)])
        if actual["backend"] == "backlight":
            actual = backlight_read(device)
        else:
            actual = keyboard_read(led_root)
    validate_reading(actual)
    if any(actual[key] != expected[key] for key in identity):
        raise ValueError("brightness device/range changed during write")
    return actual


def request(value):
    if (not isinstance(value, dict) or type(value.get("version")) is not int or value["version"] != 1
            or type(value.get("id")) is not int or not 0 < value["id"] <= 2147483647
            or value.get("operation") not in {"read", "write"}
            or value.get("kind") not in {"brightness", "keyboard"}
            or not isinstance(value.get("monitor"), str) or not 0 < len(value["monitor"]) <= 256):
        raise ValueError("invalid brightness request")
    # An older, still-running panel does not send this field.
    compositor = value.get("compositor", "hyprland")
    if value["operation"] == "read":
        return read(value["kind"], value["monitor"], compositor=compositor)
    return write(value["kind"], value["monitor"], value.get("expected"), value.get("target"), compositor=compositor)


def serve(input_stream=None, output_stream=None):
    input_stream = sys.stdin if input_stream is None else input_stream
    output_stream = sys.stdout if output_stream is None else output_stream

    def emit(value):
        print(json.dumps(value), file=output_stream, flush=True)

    emit({"version": 1, "ready": True})
    while line := input_stream.readline(MAX_REQUEST + 1):
        # A broken/oversized frame cannot be resynchronized safely as a request.
        if len(line) > MAX_REQUEST or not line.endswith("\n"):
            print(json.dumps({"operation": "osd_brightness_listener", "error": "invalid request frame"}),
                  file=sys.stderr, flush=True)
            return 1
        value = None
        try:
            value = json.loads(line)
            result = request(value)
            emit({"version": 1, "id": value["id"], "ok": True, "reading": result})
        except ERRORS as error:
            identity = value.get("id") if isinstance(value, dict) and type(value.get("id")) is int else None
            emit({"version": 1, "id": identity, "ok": False, "error": str(error)[:512]})
    return 0


def main():
    if sys.argv[1:] == ["--serve"]:
        return serve()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("read", "write"))
    parser.add_argument("kind", choices=("brightness", "keyboard"))
    parser.add_argument("monitor")
    parser.add_argument("--compositor", choices=("default", "hyprland"), default="default")
    parser.add_argument("--expected", type=json.loads)
    parser.add_argument("--target", type=int)
    args = parser.parse_args()
    try:
        if args.operation == "read":
            result = read(args.kind, args.monitor, compositor=args.compositor)
        else:
            result = write(args.kind, args.monitor, args.expected, args.target, compositor=args.compositor)
        print(json.dumps(result))
        return 0
    except ERRORS as error:
        print(json.dumps({"operation": "osd_brightness_" + args.operation, "kind": args.kind,
                          "monitor": args.monitor, "error": str(error)}), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
