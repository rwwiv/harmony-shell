#!/usr/bin/env python3
"""Read and publish Harmony's PipeWire DND metadata."""

import functools
import json
import os
import re
import subprocess
import sys

MAX_METADATA_REQUEST = 512


def sync_metadata(enabled, run=subprocess.run):
    # WirePlumber's dnd-mode.lua consumes this exact string-valued metadata key.
    try:
        run(["pw-metadata", "-n", "default", "0", "dnd-mode",
             "true" if enabled else "false"], check=True,
            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=3)
    except subprocess.CalledProcessError as error:
        detail = (error.stderr or b"").decode(errors="replace").strip()[:1024]
        raise RuntimeError("pw-metadata: " + (detail or str(error))) from error


def read_metadata(run=subprocess.run):
    result = run(["pw-metadata", "-n", "default", "0", "dnd-mode"],
                 check=True, capture_output=True, timeout=3, text=True)
    values = re.findall(r"^update: id:0 key:'dnd-mode' value:'([^']*)' type:.*$",
                        result.stdout, re.MULTILINE)
    return bool(values and values[-1] == "true")


def metadata_error(error):
    detail = getattr(error, "stderr", None)
    if isinstance(detail, bytes):
        detail = detail.decode(errors="replace")
    return (detail or str(error)).strip() or type(error).__name__


def serve_metadata():
    from audio_mute_led import child_setup

    run = functools.partial(subprocess.run,
                            preexec_fn=functools.partial(child_setup, os.getpid()))
    print(json.dumps({"version": 1, "type": "ready"}), flush=True)
    while line := sys.stdin.buffer.readline(MAX_METADATA_REQUEST + 1):
        try:
            if len(line) > MAX_METADATA_REQUEST or not line.endswith(b"\n"):
                raise ValueError("invalid frame length")
            request = json.loads(line)
            if not isinstance(request, dict):
                raise ValueError("expected a request object")
            request_id, version, op = request.get("id"), request.get("version"), request.get("op")
            if (type(version) is not int or version != 1 or type(request_id) is not int
                    or not 0 < request_id <= 2147483647
                    or op not in ("get", "set")
                    or (op == "set" and type(request.get("enabled")) is not bool)
                    or (op == "get" and "enabled" in request)):
                raise ValueError("invalid metadata request")
        except (ValueError, RecursionError) as error:
            print(json.dumps({"level": "warning", "operation": "dnd_metadata_request",
                              "error": str(error)}), file=sys.stderr, flush=True)
            return 2

        reply = {"version": 1, "id": request_id, "op": op, "ok": True}
        try:
            if op == "get":
                reply["enabled"] = read_metadata(run)
            else:
                sync_metadata(request["enabled"], run)
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
            reply.update(ok=False, error=metadata_error(error)[:256])
        print(json.dumps(reply), flush=True)
    return 0


def main():
    arguments = sys.argv[1:]
    try:
        if arguments == ["dnd-metadata", "--serve"]:
            return serve_metadata()
        if arguments == ["dnd-metadata", "get"]:
            print(json.dumps({"enabled": read_metadata()}), flush=True)
            return 0
        if arguments in (["dnd-metadata", "set", "true"], ["dnd-metadata", "set", "false"]):
            sync_metadata(arguments[2] == "true")
            return 0
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        print("dnd metadata: " + metadata_error(error)[:1024], file=sys.stderr)
        return 1
    print("Usage: toggle_monitor.py dnd-metadata {--serve|get|set true|false}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
