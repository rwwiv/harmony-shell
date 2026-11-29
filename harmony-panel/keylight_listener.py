"""Resident, serial Keylight command boundary. Import the manual CLI's behavior."""

import argparse
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
import json
import os
from pathlib import Path
import signal
import sys


MAX_FRAME = 4096
OPERATION_TIMEOUT = 10
ACTIONS = {
    "toggle": ("toggle_light", None, 1),
    "brightness": ("set_brightness", "level", 1),
    "b": ("set_brightness", "level", 1),
    "brightness-up": ("adjust_brightness", "delta", 1),
    "bu": ("adjust_brightness", "delta", 1),
    "brightness-down": ("adjust_brightness", "delta", -1),
    "bd": ("adjust_brightness", "delta", -1),
    "temperature": ("set_temperature", "temperature", 1),
    "t": ("set_temperature", "temperature", 1),
    "temperature-up": ("adjust_temperature", "delta", 1),
    "tu": ("adjust_temperature", "delta", 1),
    "temperature-down": ("adjust_temperature", "delta", -1),
    "td": ("adjust_temperature", "delta", -1),
}


def load_implementation(path):
    loader = SourceFileLoader("harmony_keylight_implementation", str(path))
    spec = spec_from_loader(loader.name, loader)
    implementation = module_from_spec(spec)
    loader.exec_module(implementation)
    return implementation


def validate(request):
    if (not isinstance(request, dict) or request.get("version") != 1
            or type(request.get("id")) is not int or request["id"] < 1
            or not isinstance(request.get("action"), str)
            or request["action"] not in ACTIONS
            or type(request.get("value")) is not int):
        raise ValueError("invalid keylight request")


def execute(implementation, action, value):
    # Discover only on demand. Reusing CLI functions preserves Kelvin rounding,
    # signed steps, brightness saturation and independent per-light toggles.
    hosts = implementation.discover_lights()
    if not hosts:
        raise RuntimeError("No lights found via Avahi")
    name, argument, sign = ACTIONS[action]
    operation = getattr(implementation, name)
    results = []
    for host in hosts:
        result = operation(host, **({argument: sign * value} if argument else {}))
        results.append(result)
    failures = [result for result in results if not result.endswith("] Success")]
    if failures:
        raise RuntimeError("; ".join(failures))
    return len(hosts)


def emit(value, output):
    print(json.dumps({"version": 1, **value}), file=output, flush=True)


def expired(_signum, _frame):
    raise RuntimeError("Keylight operation deadline exceeded; outcome unconfirmed")


def terminate(_signum, _frame):
    # BaseException unwinds subprocess.run too, killing and reaping discovery.
    raise SystemExit(0)


def serve(implementation, source, output):
    emit({"ready": True, "pid": os.getpid()}, output)
    for frame in iter(lambda: source.readline(MAX_FRAME + 1), ""):
        if len(frame) > MAX_FRAME or not frame.endswith("\n"):
            raise ValueError("invalid request frame")
        request = None
        try:
            request = json.loads(frame)
            validate(request)
            signal.setitimer(signal.ITIMER_REAL, OPERATION_TIMEOUT)
            count = execute(implementation, request["action"], request["value"])
            emit({"id": request["id"], "ok": True, "lights": count}, output)
        except Exception as exc:
            # A failed/partial mutation is never retried. The next event performs
            # fresh discovery and readback in the same interpreter.
            identifier = request.get("id", 0) if isinstance(request, dict) else 0
            reason = "invalid_request" if isinstance(exc, ValueError) else "operation_failed"
            detail = str(exc)[:1024]
            emit({"id": identifier, "ok": False, "code": reason, "error": detail}, output)
            print(json.dumps({"domain": "keylight", "event": reason,
                              "id": identifier, "error": detail}), file=sys.stderr, flush=True)
        finally:
            signal.setitimer(signal.ITIMER_REAL, 0)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--implementation", type=Path,
                        default=Path.home() / ".local/bin/keylight-ctl")
    arguments = parser.parse_args()
    signal.signal(signal.SIGALRM, expired)
    signal.signal(signal.SIGTERM, terminate)
    try:
        implementation = load_implementation(arguments.implementation)
        serve(implementation, sys.stdin, sys.stdout)
    except (OSError, ValueError, RuntimeError, ImportError) as exc:
        print(json.dumps({"domain": "keylight", "event": "listener_failed",
                          "error": str(exc)[:1024]}), file=sys.stderr, flush=True)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
