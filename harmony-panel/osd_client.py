"""Bounded, opt-in compatibility router. Never replay an ambiguous mutation."""

from __future__ import annotations

import argparse
import json
import os
import re
import signal
import subprocess
import sys
import time
import unicodedata
from pathlib import Path

IPC_CONFIG = Path.home() / ".config/quickshell/panel.qml"
ICONS = {
    "display-brightness-symbolic": "brightness",
    "keyboard-brightness-symbolic": "keyboard",
    "input-touchpad-symbolic": "touchpad",
    "touchpad-disabled-symbolic": "touchpad",
    "device-support-touch-symbolic": "touchscreen",
    "touch-disabled-symbolic": "touchscreen",
    "audio-input-microphone-symbolic": "input",
    "microphone-sensitivity-muted-symbolic": "input",
    **{
        f"sink-volume-{state}-symbolic": "output-muted"
        if state == "muted"
        else "output"
        for state in ("muted", "low", "medium", "high")
    },
}
PLAYERS = {"play-pause", "play", "pause", "stop", "next", "previous", "prev"}


def run(argv: list[str], timeout: float = 2) -> subprocess.CompletedProcess:
    # Helpers may own children. Cancellation reaps our whole process group so a
    # timed-out wrapper cannot leave a hardware command running behind it.
    with subprocess.Popen(
        argv,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        start_new_session=True,
    ) as process:
        try:
            stdout, stderr = process.communicate(timeout=timeout)
        except BaseException:
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.communicate()
            raise
        return subprocess.CompletedProcess(argv, process.returncode, stdout, stderr)


def rpc(method: str, *args: object) -> str:
    result = run(
        [
            "quickshell",
            "ipc",
            "--path",
            str(IPC_CONFIG),
            "call",
            "--",
            "osd",
            method,
            *map(str, args),
        ]
    )
    if result.returncode:
        raise RuntimeError(
            f"IPC {method} failed; exit={result.returncode}; {result.stderr.strip()}"
        )
    return result.stdout.strip()


def ipc(method: str, *args: object) -> bool:
    if rpc(method, *args) != "true":
        print(
            f"harmony-osd: IPC {method} rejected",
            file=sys.stderr,
        )
        return False
    return True


def enabled() -> bool:
    override = os.environ.get("HARMONY_NATIVE_OSD")
    if override is not None:
        return override == "1"
    config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    return (config / "harmony-panel/native-osd").is_file()


def legacy(args: list[str]) -> int:
    monitor = []
    if "--monitor" not in args:
        focused = run(["hyprland-monitor-focused"])
        if focused.returncode == 0 and focused.stdout.strip():
            monitor = ["--monitor", focused.stdout.strip()]
        else:
            print("harmony-osd: legacy focused monitor unavailable", file=sys.stderr)
    result = run(["swayosd-client", *monitor, *args], timeout=4)
    if result.stdout:
        print(result.stdout, end="")
    if result.stderr:
        print(result.stderr.rstrip(), file=sys.stderr)
    return result.returncode


def parse(args: list[str]) -> argparse.Namespace | None:
    parser = argparse.ArgumentParser(add_help=False, exit_on_error=False)
    for name in (
        "output-volume",
        "input-volume",
        "brightness",
        "playerctl",
        "monitor",
        "custom-message",
        "custom-icon",
        "custom-progress",
        "custom-progress-text",
    ):
        parser.add_argument("--" + name)
    try:
        options, extra = parser.parse_known_args(args)
    except (argparse.ArgumentError, SystemExit):
        return None
    actions = [
        options.output_volume,
        options.input_volume,
        options.brightness,
        options.playerctl,
    ]
    if extra or sum(value is not None for value in actions) > 1:
        return None
    if any(value is not None for value in actions) and (
        options.custom_message is not None or options.custom_progress is not None
    ):
        return None
    for action in (options.output_volume, options.input_volume):
        if (
            action is not None
            and action not in ("raise", "lower", "mute-toggle")
            and not re.fullmatch(r"[+-]\d{1,3}", action)
        ):
            return None
    if options.playerctl is not None and options.playerctl not in PLAYERS:
        return None
    if (
        options.brightness is not None
        and options.brightness not in ("raise", "lower")
        and not re.fullmatch(r"[+-]\d{1,3}", options.brightness)
    ):
        return None
    return options


def present(kind: str, level: float, text: str, monitor: str) -> bool:
    return ipc("present", kind, level, text, monitor)


def checked(argv: list[str], timeout: float = 4) -> str:
    result = run(argv, timeout)
    if result.returncode:
        raise RuntimeError(
            f"{argv[0]} failed; exit={result.returncode}; {result.stderr.strip()}"
        )
    return result.stdout


def audio(direction: str, delta: int, monitor: str) -> bool:
    reply = rpc("audio", direction, delta, monitor)
    if not reply:
        raise RuntimeError("audio action unavailable")
    action = json.loads(reply)
    if (
        not isinstance(action, dict)
        or not isinstance(action.get("ticket"), int)
        or not isinstance(action.get("node"), int)
    ):
        raise TypeError("invalid audio ticket")
    deadline = time.monotonic() + 0.65
    while True:
        output = checked(["wpctl", "get-volume", str(action["node"])], timeout=2)
        match = re.fullmatch(
            r"Volume:\s+([0-9]+(?:\.[0-9]+)?)(\s+\[MUTED\])?\s*", output
        )
        if not match:
            raise RuntimeError("audio readback invalid")
        status = rpc(
            "confirm",
            action["ticket"],
            float(match[1]),
            "true" if match[2] else "false",
        )
        if status in ("shown", "stale"):
            return True
        if status != "pending" or time.monotonic() >= deadline:
            raise RuntimeError("audio readback not confirmed before deadline")
        time.sleep(0.03)


def media_metadata(timeout: float = 0.5) -> tuple[str, ...] | None:
    try:
        output = checked(
            [
                "playerctl",
                "metadata",
                "--format",
                "{{status}}\x1f{{playerName}}\x1f{{mpris:trackid}}\x1f{{artist}}\x1f{{title}}",
            ],
            timeout=timeout,
        )
    except (OSError, subprocess.TimeoutExpired, RuntimeError, UnicodeError):
        return None
    fields = tuple(output.removesuffix("\n").split("\x1f"))
    if len(fields) != 5 or fields[0] not in ("Playing", "Paused", "Stopped"):
        return None
    return fields


def media_settled(
    action: str, before: tuple[str, ...], after: tuple[str, ...]
) -> str | None:
    if action in ("next", "previous"):
        return f"media-{action}" if after[2:] != before[2:] else None
    expected = {"play": "Playing", "pause": "Paused", "stop": "Stopped"}
    status = expected.get(action, "Paused" if before[0] == "Playing" else "Playing")
    if after[0] != status:
        return None
    return {"Playing": "media", "Paused": "media-pause", "Stopped": "media-stop"}[status]


def media_text(metadata: tuple[str, ...]) -> str:
    player, artist, title = (
        " ".join(
            "".join(
                " " if unicodedata.category(char) in ("Cc", "Cf") else char
                for char in value
            ).split()
        )
        for value in (metadata[1], metadata[3], metadata[4])
    )
    text = f"{artist} - {title}" if artist and title else artist or title or player
    # QML's string length counts UTF-16 units, not Python code points.
    remaining = 160
    for index, char in enumerate(text):
        units = 2 if ord(char) > 0xFFFF else 1
        if units > remaining:
            return text[:index]
        remaining -= units
    return text


def native(options: argparse.Namespace) -> int:
    monitor = options.monitor or ""
    for direction, action in (
        ("output", options.output_volume),
        ("input", options.input_volume),
    ):
        if action is None:
            continue
        if action == "mute-toggle":
            # Existing synchronous helpers own hardware LEDs and display-only +0.
            checked(
                ["mic-mute-toggle" if direction == "input" else "vol-mute-toggle"],
                timeout=8,
            )
            return 0
        deltas = {"raise": 5, "lower": -5}
        if action in deltas:
            delta = deltas[action]
        elif re.fullmatch(r"[+-]\d{1,3}", action):
            delta = int(action)
        else:
            raise ValueError("unsupported audio action")
        if abs(delta) > 100:
            raise ValueError("audio delta outside -100..100")
        if delta == 0:
            try:
                audio(direction, 0, monitor)
            except (
                OSError,
                subprocess.TimeoutExpired,
                ValueError,
                TypeError,
                RuntimeError,
            ) as error:
                print(f"harmony-osd: audio feedback failed: {error}", file=sys.stderr)
            return 0
        return 0 if audio(direction, delta, monitor) else 1
    if options.playerctl is not None:
        action = options.playerctl
        if action not in PLAYERS:
            raise ValueError("unsupported player action")
        action = "previous" if action == "prev" else action
        before = media_metadata()
        checked(["playerctl", action])
        if before is None:
            print(
                "harmony-osd: media readback: initial reading unavailable",
                file=sys.stderr,
            )
            return 0
        deadline = time.monotonic() + 0.65
        while (remaining := deadline - time.monotonic()) > 0:
            after = media_metadata(timeout=min(0.5, remaining))
            if after is None:
                if time.monotonic() >= deadline:
                    break
                print("harmony-osd: media readback: reading unavailable", file=sys.stderr)
                return 0
            kind = media_settled(action, before, after)
            if kind and time.monotonic() <= deadline:
                feedback(kind, -1.0, media_text(after), monitor)
                return 0
            time.sleep(min(0.03, max(0, deadline - time.monotonic())))
        print("harmony-osd: media readback: not confirmed before deadline", file=sys.stderr)
        return 0
    if options.brightness is not None:
        action = {"raise": "+5", "lower": "-5"}.get(
            options.brightness, options.brightness
        )
        if not re.fullmatch(r"[+-]\d{1,3}", action) or abs(int(action)) > 100:
            raise ValueError("unsupported brightness delta")
        step = f"{abs(int(action))}%{'+' if int(action) >= 0 else '-'}"
        output = checked(
            [
                "brightnessctl",
                "--class=backlight",
                "--min-value=1",
                "--machine-readable",
                "set",
                step,
            ]
        )
        rows = [row.split(",") for row in output.strip().splitlines()]
        if not rows or len(rows[0]) < 4 or not re.fullmatch(r"\d+%", rows[0][3]):
            raise RuntimeError("brightness readback missing")
        level = int(rows[0][3][:-1]) / 100
        # Presentation failure must not turn a successful hardware action into failure.
        feedback("brightness", level, "", monitor)
        return 0
    kind = ICONS.get(options.custom_icon, "info")
    if options.custom_icon in (
        "audio-input-microphone-symbolic",
        "microphone-sensitivity-muted-symbolic",
    ):
        options.input_volume = "+0"
        return native(options)
    level = -1.0
    if options.custom_progress is not None:
        level = float(options.custom_progress)
        # Legacy brightness helpers used .01 to stand in for zero. The numeric
        # readback, when present, is authoritative; native progress supports zero.
        if options.custom_progress_text and re.fullmatch(
            r"\d{1,3}%", options.custom_progress_text
        ):
            level = int(options.custom_progress_text[:-1]) / 100
        if not 0 <= level <= 1:
            raise ValueError("progress outside 0..1")
    text = options.custom_message or ""
    if level < 0 and not text:
        raise ValueError("missing presentation")
    feedback(kind, level, text[:160], monitor)
    return 0


def feedback(kind: str, level: float, text: str, monitor: str) -> None:
    try:
        present(kind, level, text, monitor)
    except (OSError, subprocess.TimeoutExpired, RuntimeError) as error:
        print(
            f"harmony-osd: feedback failed after hardware action: {error}",
            file=sys.stderr,
        )


def main(args: list[str]) -> int:
    try:
        if not enabled():
            return legacy(args)
        options = parse(args)
        if options is None:
            return legacy(args)
        if options.playerctl is not None:
            return native(options)
        # This read-only preflight is the only fallback boundary. A timeout here
        # cannot have mutated hardware; never fallback after native dispatch.
        try:
            ready = ipc("ready")
        except (OSError, subprocess.TimeoutExpired, RuntimeError):
            ready = False
        if not ready:
            return legacy(args)
        return native(options)
    except (
        OSError,
        subprocess.TimeoutExpired,
        ValueError,
        TypeError,
        RuntimeError,
    ) as error:
        print(f"harmony-osd: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
