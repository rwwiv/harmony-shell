"""Private process supervision shared by the owner-run dummy greeter previews."""

import os
from pathlib import Path
import signal
import subprocess
import sys
import time


def wait_ready(child, ready, operation):
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline:
        code = child.poll()
        if code is not None:
            raise RuntimeError(f"{operation} exited before readiness, status={code}")
        if ready():
            return
        time.sleep(0.05)
    raise RuntimeError(f"{operation} readiness timed out")


def stop_children(children, label):
    # No compositor exec commands: every child belongs to a supervised group.
    for child in reversed(children):
        try:
            os.killpg(child.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
    for child in reversed(children):
        try:
            child.wait(timeout=3)
        except subprocess.TimeoutExpired:
            print(f"harmony-{label} operation=stop result=timeout pid={child.pid}", file=sys.stderr)
        try:
            os.killpg(child.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        child.wait(timeout=3)


def environment(base, scaling, factor):
    env = {
        "PATH": "/usr/bin:/bin", "HOME": str(base), "LC_ALL": "C.UTF-8",
        "QT_QPA_PLATFORM": "wayland", "QS_DISABLE_CRASH_HANDLER": "1",
        "HARMONY_NESTED_SCALING": scaling, "HARMONY_NESTED_FACTOR": str(factor),
    }
    for key, name in (("XDG_RUNTIME_DIR", "runtime"), ("XDG_CONFIG_HOME", "config"),
                      ("XDG_CACHE_HOME", "cache"), ("XDG_STATE_HOME", "state"),
                      ("XDG_DATA_HOME", "data")):
        path = base / name
        path.mkdir(mode=0o700)
        env[key] = str(path)
    return env


def print_controls():
    print("Use dummy text only. No authentication, session launch or power actions.", flush=True)
    print("F2 greeter | F3 session startup | F4 retry | F5 light | F6 Caps Lock", flush=True)
    print("F7 visible response | F8 security-key instruction | F9 unavailable | F10 primary", flush=True)
    print("F11 fingerprint login | F12 compare inline/separate progress", flush=True)
    print("Ctrl+Shift+Esc exits the preview; Ctrl+C in the launch terminal also stops it.", flush=True)


def run_session(source, base, env, config=None, label="nested", prelaunch=None,
                quickshell="/usr/bin/quickshell"):
    if config is None:
        config = Path(__file__).resolve().with_name("nested-sway.conf")
    children = []

    def start(command, child_env):
        child = subprocess.Popen(command, env=child_env, cwd=source, start_new_session=True)
        children.append(child)
        return child

    def interrupted(_signum, _frame):
        raise KeyboardInterrupt

    previous = {sig: signal.signal(sig, interrupted)
                for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)}
    try:
        bus_socket = base / "runtime/bus"
        address = f"unix:path={bus_socket}"
        bus = start(["/usr/bin/dbus-daemon", "--session", "--nofork", "--nopidfile",
                     f"--address={address}"], env)
        wait_ready(bus, bus_socket.is_socket, "private bus")
        env["DBUS_SESSION_BUS_ADDRESS"] = address
        if prelaunch is not None:
            prelaunch()
        compositor = start(["/usr/bin/sway", "--config", str(config)], env)
        runtime = Path(env["XDG_RUNTIME_DIR"])
        wait_ready(compositor, lambda: any(p.is_socket() for p in runtime.glob("wayland-*"))
                   and any(p.is_socket() for p in runtime.glob("sway-ipc.*.sock")),
                   f"{label} Sway")
        displays = [p for p in runtime.glob("wayland-*") if p.is_socket()]
        if len(displays) != 1:
            raise RuntimeError("expected exactly one private Wayland display")
        ipc = [p for p in runtime.glob("sway-ipc.*.sock") if p.is_socket()]
        if len(ipc) != 1:
            raise RuntimeError("expected exactly one private Sway IPC socket")
        ui_env = dict(env, WAYLAND_DISPLAY=str(displays[0]), SWAYSOCK=str(ipc[0]))
        ui = start([quickshell, "--path", str(source / "nested-preview.qml")], ui_env)
        while True:
            code = ui.poll()
            if code is not None:
                if code:
                    print(f"harmony-{label} operation=ui result=failed status={code}", file=sys.stderr)
                return code if code >= 0 else 128 - code
            code = compositor.poll()
            if code is not None:
                return code if code >= 0 else 128 - code
            if bus.poll() is not None:
                raise RuntimeError("private bus exited while the preview was running")
            time.sleep(0.05)
    except KeyboardInterrupt:
        return 130
    finally:
        for sig in previous:
            signal.signal(sig, signal.SIG_IGN)
        try:
            stop_children(children, label)
        finally:
            for sig, handler in previous.items():
                signal.signal(sig, handler)
