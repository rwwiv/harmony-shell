"""Bounded session launcher and read-only readiness probes. No shell evaluation."""

import json
import os
import re
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time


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
    # The helper, not this process, owns successfully launched desktop windows.
    with tempfile.TemporaryFile() as output:
        # Independent deadline survives even SIGKILL of this supervisor on reload.
        child = subprocess.Popen(["timeout", "--kill-after=1s", f"{timeout}s", *argv], stdin=subprocess.DEVNULL, stdout=output,
                                 stderr=output, start_new_session=True)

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
                if code in (124, 137):
                    raise SessionError("timeout", message, message + (": " + detail if detail else ""))
                if needs_suspend:
                    inhibitor = re.search(r'inhibited by "([^"]+)".*reason is "([^"]*)"', detail, re.DOTALL)
                    if inhibitor:
                        raise SessionError("suspend-inhibited", f"{inhibitor[1]}: {inhibitor[2]}")
                raise SessionError("exit", message, message + (": " + detail if detail else ""))
        finally:
            signal.signal(signal.SIGTERM, previous)


def open_menu(target="session", method="toggle"):
    config = str(Path.home() / ".config/quickshell/panel.qml")
    base = ["quickshell", "ipc", "--path", config, "call", "--", target]

    def call(method):
        return subprocess.run(base + [method], capture_output=True, text=True,
                              timeout=2, check=False)

    def ready():
        result = call("ready")
        return result.returncode == 0 and result.stdout.strip() == "true"

    if not ready():
        subprocess.run(["systemctl", "--user", "start", "--no-block", "harmony-panel.service"],
                       check=True, capture_output=True, text=True, timeout=3)
        deadline = time.monotonic() + 5
        while not ready():
            if time.monotonic() >= deadline:
                raise RuntimeError("Harmony panel not ready; inspect harmony-panel.service logs")
            time.sleep(0.1)
    result = call(method)
    if result.returncode or result.stdout.strip() != "true":
        raise RuntimeError("Could not open Harmony " + target + " menu")


def main():
    try:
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
