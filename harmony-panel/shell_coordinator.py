"""Supervise Harmony's Quickshell residents."""

import argparse
import asyncio
import logging
import os
from pathlib import Path
import shutil
import signal
import stat
import subprocess
import sys


RETRY_SECONDS = 3
STOP_SECONDS = 3
LAUNCHER_READY_SECONDS = 6
LAUNCHER_IPC_SECONDS = 2
LAUNCHER_REQUESTS = {
    b"launcher toggle auto\n": ("toggle", '{"mode":"auto"}'),
    b"launcher toggle clipboard\n": ("toggle", '{"mode":"clipboard"}'),
    b"launcher toggle emoji\n": ("toggle", '{"mode":"emoji"}'),
    b"launcher motion snap\n": ("setSelectionMotion", "snap"),
    b"launcher motion slide\n": ("setSelectionMotion", "slide"),
}
LOG = logging.getLogger("harmony-shell")


def uwsm_active():
    uwsm = shutil.which("uwsm")
    if uwsm is None:
        return False
    try:
        result = subprocess.run(
            [uwsm, "check", "is-active", "compositor-only"],
            capture_output=True, text=True, timeout=1,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        LOG.warning("UWSM session check failed, using generic application scopes: %s", error)
        return False
    if result.returncode and result.stderr.strip():
        LOG.warning("UWSM session check failed: %s", result.stderr.strip()[:512])
    return result.returncode == 0


class Resident:
    def __init__(self, name, command, *, env, umask=-1, shutdown=None, socket=None, ready_probe=None):
        self.name = name
        self.command = command
        self.env = {**os.environ, "QS_DISABLE_CRASH_HANDLER": "1", **env}
        self.umask = umask
        self.shutdown = shutdown
        self.socket = socket
        self.ready_probe = ready_probe
        self.wake = asyncio.Event()
        self.ready = asyncio.Event()
        self.process = None
        self.stopping = False

    def stop(self):
        self.stopping = True
        self.wake.set()
        self.ready.set()

    def restart(self):
        if not self.stopping:
            self.wake.set()

    async def graceful_stop(self, process):
        try:
            helper = await asyncio.create_subprocess_exec(
                *self.shutdown, env={**self.env, "MAINPID": str(process.pid)})
            try:
                status = await asyncio.wait_for(helper.wait(), 19)
                if status:
                    LOG.warning("resident=%s graceful stop failed status=%d", self.name, status)
            finally:
                if helper.returncode is None:
                    try:
                        helper.kill()
                    except ProcessLookupError:
                        pass
                    await helper.wait()
        except (OSError, TimeoutError) as error:
            LOG.warning("resident=%s graceful stop failed: %s", self.name, error)

    async def stop_process(self, process):
        if process.returncode is not None:
            return
        if self.shutdown:
            await self.graceful_stop(process)
        if process.returncode is not None:
            return
        try:
            process.terminate()
        except ProcessLookupError:
            pass
        try:
            await asyncio.wait_for(process.wait(), STOP_SECONDS)
        except TimeoutError:
            LOG.warning("resident=%s pid=%d stop timed out; killing", self.name, process.pid)
            try:
                process.kill()
            except ProcessLookupError:
                pass
            await process.wait()

    async def backoff(self):
        try:
            await asyncio.wait_for(self.wake.wait(), RETRY_SECONDS)
        except TimeoutError:
            pass

    async def probe_readiness(self, process):
        loop = asyncio.get_running_loop()
        deadline = loop.time() + LAUNCHER_READY_SECONDS
        slow = False
        while not self.wake.is_set() and process.returncode is None:
            try:
                ready = await self.ready_probe(process.pid)
            except (OSError, TimeoutError) as error:
                result = str(error) or type(error).__name__
            else:
                if ready:
                    if not self.wake.is_set() and process.returncode is None:
                        self.ready.set()
                        LOG.info("resident=%s pid=%d ready", self.name, process.pid)
                    return
                result = "not ready"
            if not slow and loop.time() >= deadline:
                slow = True
                LOG.warning("resident=%s pid=%d readiness delayed: %s; probing every %ss",
                            self.name, process.pid, result, RETRY_SECONDS)
            await asyncio.sleep(RETRY_SECONDS if slow else 0.1)

    async def wait_ready(self):
        async with asyncio.timeout(LAUNCHER_READY_SECONDS):
            while not self.stopping:
                # The process can exit or begin shutting down after the probe.
                process = self.process
                if (self.ready.is_set() and not self.wake.is_set()
                        and process is not None and process.returncode is None):
                    return process
                self.ready.clear()
                await self.ready.wait()
        return None

    async def run(self):
        while not self.stopping:
            self.wake.clear()
            try:
                if self.socket is not None:
                    self.remove_previous_socket()
                process = await asyncio.create_subprocess_exec(*self.command, env=self.env, umask=self.umask)
            except OSError as error:
                LOG.error("resident=%s launch failed: %s", self.name, error)
                await self.backoff()
                continue

            self.process = process
            LOG.info("resident=%s pid=%d started", self.name, process.pid)
            exited = asyncio.create_task(process.wait())
            requested = asyncio.create_task(self.wake.wait())
            probe = asyncio.create_task(self.probe_readiness(process)) if self.ready_probe else None
            watched = (exited, requested, probe) if probe else (exited, requested)
            try:
                done, _ = await asyncio.wait(watched, return_when=asyncio.FIRST_COMPLETED)
                if probe in done:
                    probe.result()
                    await asyncio.wait((exited, requested), return_when=asyncio.FIRST_COMPLETED)
            finally:
                self.process = None
                self.ready.clear()
                requested.cancel()
                if probe:
                    probe.cancel()
                await self.stop_process(process)
                await asyncio.gather(*watched, return_exceptions=True)

            if self.stopping:
                LOG.info("resident=%s pid=%d stopped", self.name, process.pid)
            elif self.wake.is_set():
                LOG.info("resident=%s pid=%d restarting by request", self.name, process.pid)
            else:
                LOG.warning("resident=%s pid=%d exited status=%s; retrying in %ss",
                            self.name, process.pid, process.returncode, RETRY_SECONDS)
                await self.backoff()

    def remove_previous_socket(self):
        # Only after the previous resident has been reaped, never unlink an
        # unrelated file occupying this path in the private runtime directory.
        try:
            mode = self.socket.lstat().st_mode
        except FileNotFoundError:
            return
        if not stat.S_ISSOCK(mode):
            raise OSError(f"not a socket: {self.socket}")
        self.socket.unlink()


async def launcher_ipc(quickshell, pid, method, *args):
    process = await asyncio.create_subprocess_exec(
        quickshell, "ipc", "--pid", str(pid), "call", "--", "launcher", method, *args,
        stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL,
    )
    try:
        stdout, _ = await asyncio.wait_for(process.communicate(), LAUNCHER_IPC_SECONDS)
    except (TimeoutError, asyncio.CancelledError):
        try:
            process.kill()
        except ProcessLookupError:
            pass
        await process.communicate()
        raise
    return process.returncode, stdout.strip()


async def probe_launcher(quickshell, pid):
    return await launcher_ipc(quickshell, pid, "ping") == (0, b"ready")


async def launcher_control(launcher, quickshell, request_lock, reader, writer):
    method = "read"
    try:
        request = await asyncio.wait_for(reader.readline(), 2)
        if request not in LAUNCHER_REQUESTS:
            reply = b"unsupported\n"
        elif request_lock.locked():
            reply = b"busy\n"
        else:
            method, argument = LAUNCHER_REQUESTS[request]
            async with request_lock:
                try:
                    process = await launcher.wait_ready()
                except TimeoutError:
                    LOG.warning("resident=launcher operation=%s result=readiness-timeout", method)
                    reply = b"unavailable\n"
                else:
                    if process is None or launcher.stopping or reader.at_eof():
                        reply = b"unavailable\n"
                    else:
                        try:
                            status, response = await launcher_ipc(quickshell, process.pid, method, argument)
                        except TimeoutError:
                            LOG.warning("resident=launcher operation=%s result=ipc-timeout not_retried=true", method)
                            reply = b"timeout\n"
                        else:
                            accepted = {b"opened", b"closed"} if method == "toggle" else {argument.encode()}
                            if status == 0 and response in accepted:
                                reply = b"ok\n"
                            else:
                                LOG.warning("resident=launcher operation=%s result=not-acknowledged status=%s not_retried=true",
                                            method, status)
                                reply = b"not-acknowledged\n"
        writer.write(reply)
        await asyncio.wait_for(writer.drain(), 2)
    except (OSError, ValueError, TimeoutError) as error:
        LOG.warning("resident=launcher operation=%s result=control-error error=%s", method, error)
    finally:
        writer.close()


async def supervise(quickshell, setpriv, root, launcher_helper, socket_path):
    def qs(name):
        return (quickshell, "--no-duplicate", "--path", str(root / (name + ".qml")))

    idle_socket = socket_path.with_name("idle.sock")
    # Check only the compositor unit, not a generic graphical-session target.
    # This runs before starting any residents, never on a key or click path.
    uwsm = "1" if uwsm_active() else "0"
    panel = Resident("panel", qs("panel"), env={
        "HARMONY_PANEL_PRIMARY": "1",
        "HARMONY_WALLPAPER_EXTERNAL": "1",
        "HARMONY_SHELL_CONTROL_SOCKET": str(socket_path),
        "HARMONY_IDLE_CONTROL_SOCKET": str(idle_socket),
        "HARMONY_UWSM_ACTIVE": uwsm,
    })
    wallpaper = Resident("wallpaper", qs("wallpaper"), env={})
    # The existing shell drop-in is for panel icons, not launcher icons.
    launcher = Resident("launcher", (sys.executable, "-B", str(launcher_helper), "--service-action", "run"),
                        env={"QS_ICON_THEME": "", "HARMONY_SHARE_ROOT": str(root), "HARMONY_UWSM_ACTIVE": uwsm},
                        shutdown=(sys.executable, "-B", str(launcher_helper), "--service-action", "stop"),
                        ready_probe=lambda pid: probe_launcher(quickshell, pid))
    notifications = Resident("notifications", (setpriv, "--no-new-privs", "--", *qs("notifications")),
                             env={"QS_ICON_THEME": ""}, umask=0o077)
    residents = [
        wallpaper, panel,
        Resident("idle", qs("idle"), env={"HARMONY_IDLE_CONTROL_SOCKET": str(idle_socket)}, socket=idle_socket),
        launcher, notifications,
    ]
    loop = asyncio.get_running_loop()

    def stop():
        for resident in residents:
            resident.stop()

    loop.add_signal_handler(signal.SIGTERM, stop)
    loop.add_signal_handler(signal.SIGINT, stop)
    loop.add_signal_handler(signal.SIGUSR1, panel.restart)
    loop.add_signal_handler(signal.SIGUSR2, wallpaper.restart)

    request_lock = asyncio.Lock()
    server = await asyncio.start_unix_server(
        lambda reader, writer: launcher_control(launcher, quickshell, request_lock, reader, writer),
        path=socket_path, limit=64)
    async with server:
        async with asyncio.TaskGroup() as tasks:
            for resident in residents:
                tasks.create_task(resident.run())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("config_root", type=Path)
    parser.add_argument("launcher_helper", type=Path)
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(name)s: %(levelname)s %(message)s")
    quickshell = shutil.which("quickshell")
    setpriv = shutil.which("setpriv")
    runtime = os.environ.get("RUNTIME_DIRECTORY")
    if not quickshell or not setpriv or not runtime or not os.environ.get("WAYLAND_DISPLAY"):
        LOG.error("quickshell, setpriv, a systemd runtime directory and a Wayland session are required")
        return 1
    if not args.launcher_helper.is_file() or not (args.config_root / "dmenu/Launcher.qml").is_file():
        LOG.error("launcher entrypoint missing")
        return 1
    for filename in ("panel.qml", "wallpaper.qml", "idle.qml", "notifications.qml"):
        if not (args.config_root / filename).is_file():
            LOG.error("resident config missing: %s", args.config_root / filename)
            return 1
    # Start watchers against an existing parent directory even on a fresh login.
    state_home = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
    try:
        (state_home / "harmony").mkdir(parents=True, exist_ok=True)
        asyncio.run(supervise(quickshell, setpriv, args.config_root, args.launcher_helper,
                              Path(runtime) / "control.sock"))
    except OSError as error:
        LOG.error("coordinator failed: %s", error)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
