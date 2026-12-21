"""Bounded session launcher and read-only readiness probes. No shell evaluation."""

import json
import ctypes
import functools
import os
import re
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time


MAX_REQUEST = 2048
SESSION_ACTIONS = {
    "session.lock": ["hyprctl", "dispatch", "hl.dsp.exec_cmd('harmony-lock')"],
    "session.logout": ["uwsm", "stop"],
    "session.suspend": ["systemctl", "suspend"],
    "session.restart": ["systemctl", "reboot", "--no-wall"],
    "session.shutdown": ["systemctl", "poweroff", "--no-wall"],
}
CONFIRMED_ACTIONS = {"session.logout", "session.restart", "session.shutdown"}


def launcher_setup(parent):
    # GNU timeout forwards TERM to its owned group, then enforces kill-after.
    # Unlike killing the direct child only, this also cleans up its descendants.
    libc = ctypes.CDLL(None, use_errno=True)
    if libc.prctl(1, signal.SIGTERM, 0, 0, 0) != 0:
        raise OSError(ctypes.get_errno(), "Could not set launcher parent-death signal")
    if os.getppid() != parent:
        os._exit(1)


class SessionError(RuntimeError):
    def __init__(self, code, detail, message=None):
        super().__init__(detail if message is None else message)
        self.code = code
        self.detail = detail


def suspend_available():
    result = subprocess.run(
        ["busctl", "--system", "--timeout=2s", "call", "org.freedesktop.login1",
         "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "CanSuspend"],
        capture_output=True, text=True, timeout=3, check=False,
        preexec_fn=functools.partial(launcher_setup, os.getpid()),
    )
    if result.returncode:
        raise RuntimeError("Could not read logind suspend capability")
    answer = result.stdout.strip()
    if not answer.startswith('s "') or not answer.endswith('"'):
        raise RuntimeError("Invalid logind suspend capability")
    answer = answer[3:-1]
    if answer not in ("yes", "challenge", "no", "na", "inhibited",
                      "inhibitor-blocked", "challenge-inhibitor-blocked"):
        raise RuntimeError("Unknown logind suspend capability")
    return answer


def probe(commands):
    context = {"commands": {name: shutil.which(name) is not None for name in commands},
               "features": {}}
    try:
        context["features"]["suspend"] = suspend_available() not in ("no", "na")
        error = ""
    except (OSError, subprocess.TimeoutExpired, RuntimeError) as exc:
        error = str(exc)
    return {"context": context, "error": error}


def execute(argv, needs_suspend=False, timeout=10):
    if not argv or not all(isinstance(arg, str) and arg for arg in argv):
        raise ValueError("Invalid session command")
    if not shutil.which(argv[0]):
        raise SessionError("command-missing", argv[0], "Command unavailable: " + argv[0])
    if argv == SESSION_ACTIONS["session.lock"] and not shutil.which("harmony-lock"):
        raise SessionError("command-missing", "harmony-lock", "Command unavailable: harmony-lock")
    if needs_suspend:
        try:
            answer = suspend_available()
        except (OSError, subprocess.SubprocessError, RuntimeError) as exc:
            raise SessionError("suspend-check-failed", str(exc)) from exc
        if answer in ("no", "na"):
            raise SessionError("suspend-unsupported", answer)
        if answer in ("inhibited", "inhibitor-blocked", "challenge-inhibitor-blocked"):
            raise SessionError("suspend-blocked", answer)
    # Detached descendants must not hold a PIPE open after launcher completion.
    # The compositor/session manager owns successfully launched desktop windows.
    with tempfile.TemporaryFile() as output:
        # Independent deadline survives even SIGKILL of this supervisor on reload.
        child = subprocess.Popen(["timeout", "--kill-after=1s", f"{timeout}s", *argv], stdin=subprocess.DEVNULL, stdout=output,
                                 stderr=output, start_new_session=True,
                                 preexec_fn=functools.partial(launcher_setup, os.getpid()))

        def stop():
            try:
                os.killpg(child.pid, signal.SIGTERM)
            except ProcessLookupError:
                pass
            try:
                child.wait(timeout=1)
            except subprocess.TimeoutExpired:
                pass
            try:
                os.killpg(child.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            child.wait(timeout=2)

        def terminated(_signum, _frame):
            raise InterruptedError("Session launcher interrupted")

        previous = signal.signal(signal.SIGTERM, terminated)
        try:
            try:
                code = child.wait(timeout=timeout + 2)
            except (subprocess.TimeoutExpired, InterruptedError):
                stop()
                raise SessionError("timeout", "Session launcher timed out or was interrupted") from None
            if code:
                output.seek(0)
                detail = output.read(4096).decode(errors="replace").strip()
                message = f"{argv[0]} exited {code}"
                if code in (124, 137, -signal.SIGKILL):
                    raise SessionError("timeout", message, message + (": " + detail if detail else ""))
                if needs_suspend:
                    inhibitor = re.search(r'inhibited by "([^"]+)".*reason is "([^"]*)"', detail, re.DOTALL)
                    if inhibitor:
                        raise SessionError("suspend-inhibited", f"{inhibitor[1]}: {inhibitor[2]}")
                raise SessionError("exit", message, message + (": " + detail if detail else ""))
        finally:
            signal.signal(signal.SIGTERM, previous)


def open_menu(target="session", method="toggle"):
    config = os.environ.get("HARMONY_PANEL_CONFIG") or str(Path(os.environ.get("HARMONY_SHARE_ROOT") or Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "harmony") / "panel.qml")
    base = ["quickshell", "ipc", "--path", config, "call", "--", target]

    def call(method):
        return subprocess.run(base + [method], capture_output=True, text=True,
                              timeout=2, check=False)

    def ready():
        result = call("ready")
        return result.returncode == 0 and result.stdout.strip() == "true"

    if not ready():
        subprocess.run(["systemctl", "--user", "start", "--no-block", "harmony-shell.service"],
                       check=True, capture_output=True, text=True, timeout=3)
        deadline = time.monotonic() + 5
        while not ready():
            if time.monotonic() >= deadline:
                raise RuntimeError("Harmony panel not ready; inspect harmony-shell.service logs")
            time.sleep(0.1)
    result = call(method)
    if result.returncode or result.stdout.strip() != "true":
        raise RuntimeError("Could not open Harmony " + target + " menu")


def listener_request(value, previous_id):
    if (not isinstance(value, dict)
            or set(value) != {"version", "id", "action", "confirmed", "deadline"}
            or type(value.get("version")) is not int or value["version"] != 1
            or type(value.get("id")) is not int or not previous_id < value["id"] <= 2147483647
            or not isinstance(value.get("action"), str) or value["action"] not in SESSION_ACTIONS
            or type(value.get("confirmed")) is not bool
            or type(value.get("deadline")) is not int):
        raise SessionError("invalid-request", "Invalid session request")
    if value["action"] in CONFIRMED_ACTIONS and not value["confirmed"]:
        raise SessionError("confirmation-required", "Session action requires confirmation")
    remaining = value["deadline"] - time.time_ns() // 1000000
    if not 0 < remaining <= 2000:
        raise SessionError("expired", "Session request expired or has an invalid deadline")


def serve(input_stream=None, output_stream=None):
    input_stream = sys.stdin if input_stream is None else input_stream
    output_stream = sys.stdout if output_stream is None else output_stream

    def emit(value):
        print(json.dumps({"version": 1, **value}, ensure_ascii=False), file=output_stream, flush=True)

    emit({"ready": True})
    previous_id = 0
    while line := input_stream.readline(MAX_REQUEST + 1):
        if len(line) > MAX_REQUEST or not line.endswith("\n"):
            print("harmony-panel session: invalid listener frame", file=sys.stderr, flush=True)
            return 1
        value = None
        identity = None
        try:
            value = json.loads(line)
            if isinstance(value, dict) and type(value.get("id")) is int:
                identity = value["id"]
            try:
                listener_request(value, previous_id)
            finally:
                # Even rejected IDs are consumed. No ambiguous/rejected request replays.
                if identity is not None and 0 < identity <= 2147483647:
                    previous_id = max(previous_id, identity)
            action = value["action"]
            execute(SESSION_ACTIONS[action], needs_suspend=action == "session.suspend")
            emit({"id": identity, "ok": True})
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
            code = exc.code if isinstance(exc, SessionError) else "exit"
            detail = exc.detail if isinstance(exc, SessionError) else str(exc)
            emit({"id": identity, "ok": False, "code": code, "detail": detail[:512]})
    return 0


def main():
    try:
        if sys.argv[1:] == ["--serve"]:
            return serve()
        mode = sys.argv[1]
        if mode == "open":
            open_menu()
        elif mode == "probe":
            print(json.dumps(probe(json.loads(sys.argv[2]))), flush=True)
        elif mode == "run":
            execute(json.loads(sys.argv[2]), sys.argv[3] == "suspend")
        else:
            raise ValueError("Unknown session-menu mode")
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        if len(sys.argv) > 1 and sys.argv[1] == "run":
            code = exc.code if isinstance(exc, SessionError) else "exit"
            detail = exc.detail if isinstance(exc, SessionError) else str(exc)
            print(json.dumps({"code": code, "detail": detail}), file=sys.stderr, flush=True)
        else:
            print("harmony-panel session: " + str(exc), file=sys.stderr, flush=True)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
