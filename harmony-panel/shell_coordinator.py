"""Supervise Harmony's Quickshell residents."""

import argparse
import asyncio
from contextlib import asynccontextmanager
import logging
import os
from pathlib import Path
import shutil
import signal
import socket
import stat
import subprocess
import sys


RETRY_SECONDS = 3
STOP_SECONDS = 3
LAUNCHER_STOP_SECONDS = 17
LAUNCHER_READY_SECONDS = 6
LAUNCHER_IPC_SECONDS = 2
CONTROL_SECONDS = 2
CONTROL_FRAME_BYTES = 64
CONTROL_CLIENTS = 32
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
    def __init__(self, name, command, *, env, umask=-1, socket_path=None, launcher_ipc_path=None):
        self.name = name
        self.command = command
        self.env = {**os.environ, "QS_DISABLE_CRASH_HANDLER": "1", **env}
        self.umask = umask
        self.socket_path = socket_path
        self.launcher_ipc_path = launcher_ipc_path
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
            status, response = await launcher_ipc(self.launcher_ipc_path, process, "quit")
            if status == 0 and response == b"stopping":
                await asyncio.wait_for(process.wait(), LAUNCHER_STOP_SECONDS)
            elif process.returncode is None:
                LOG.warning("resident=%s pid=%d graceful stop not acknowledged status=%d",
                            self.name, process.pid, status)
        except (OSError, TimeoutError) as error:
            if process.returncode is None:
                LOG.warning("resident=%s pid=%d graceful stop failed: %s", self.name, process.pid,
                            str(error) or type(error).__name__)

    async def stop_process(self, process):
        if process.returncode is not None:
            return
        if self.launcher_ipc_path:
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
                ready = await launcher_ipc(self.launcher_ipc_path, process, "ping") == (0, b"ready")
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
                if self.socket_path is not None:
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
            probe = asyncio.create_task(self.probe_readiness(process)) if self.launcher_ipc_path else None
            activity = (requested, probe) if probe else (requested,)
            try:
                done, _ = await asyncio.wait((exited, *activity), return_when=asyncio.FIRST_COMPLETED)
                if probe in done:
                    probe.result()
                    await asyncio.wait((exited, requested), return_when=asyncio.FIRST_COMPLETED)
            finally:
                self.process = None
                self.ready.clear()
                for task in activity:
                    task.cancel()
                await asyncio.gather(*activity, return_exceptions=True)
                await self.stop_process(process)
                await exited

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
            mode = self.socket_path.lstat().st_mode
        except FileNotFoundError:
            return
        if not stat.S_ISSOCK(mode):
            raise OSError(f"not a socket: {self.socket_path}")
        self.socket_path.unlink()


async def launcher_ipc(quickshell, launcher, method, *args):
    if launcher.returncode is not None:
        raise ProcessLookupError("launcher already exited")
    process = await asyncio.create_subprocess_exec(
        quickshell, "ipc", "--pid", str(launcher.pid), "call", "--", "launcher", method, *args,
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


async def perform_launcher_request(launcher, peer, method, argument):
    try:
        process = await launcher.wait_ready()
    except TimeoutError:
        LOG.warning("resident=launcher operation=%s result=readiness-timeout", method)
        return b"unavailable\n"
    if process is None or peer.done():
        return b"unavailable\n"

    try:
        status, response = await launcher_ipc(launcher.launcher_ipc_path, process, method, argument)
    except TimeoutError:
        LOG.warning("resident=launcher operation=%s result=ipc-timeout not_retried=true", method)
        return b"timeout\n"
    except OSError as error:
        LOG.warning("resident=launcher operation=%s result=not-acknowledged error=%s not_retried=true",
                    method, error)
        return b"not-acknowledged\n"
    accepted = {b"opened", b"closed"} if method == "toggle" else {argument.encode()}
    if status == 0 and response in accepted:
        return b"ok\n"
    LOG.warning("resident=launcher operation=%s result=not-acknowledged status=%d not_retried=true",
                method, status)
    return b"not-acknowledged\n"


async def launcher_control(launcher, request_lock, reader, writer):
    method = "read"
    try:
        request = await asyncio.wait_for(reader.readuntil(), CONTROL_SECONDS)
        if request not in LAUNCHER_REQUESTS:
            reply = b"unsupported\n"
        elif request_lock.locked():
            reply = b"busy\n"
        else:
            method, argument = LAUNCHER_REQUESTS[request]
            async with request_lock:
                # A connection carries one request. Watch for disconnect or
                # extra data even while the launcher is still starting.
                peer = asyncio.create_task(reader.read(1))
                action = asyncio.create_task(perform_launcher_request(launcher, peer, method, argument))
                try:
                    done, _ = await asyncio.wait((peer, action), return_when=asyncio.FIRST_COMPLETED)
                    if peer in done:
                        peer.result()
                        return
                    reply = action.result()
                finally:
                    peer.cancel()
                    action.cancel()
                    await asyncio.gather(peer, action, return_exceptions=True)
        writer.write(reply)
        await asyncio.wait_for(writer.drain(), CONTROL_SECONDS)
    except asyncio.IncompleteReadError:
        pass
    except (OSError, asyncio.LimitOverrunError) as error:
        LOG.warning("resident=launcher operation=%s result=control-error error=%s",
                    method, str(error) or type(error).__name__)
    finally:
        writer.close()


@asynccontextmanager
async def control_socket(path):
    # asyncio can replace an existing socket by default. Bind explicitly so
    # a second coordinator cannot take over an active endpoint.
    try:
        previous = path.lstat()
    except FileNotFoundError:
        pass
    else:
        if not stat.S_ISSOCK(previous.st_mode):
            raise OSError(f"not a socket: {path}")
        with socket.socket(socket.AF_UNIX) as peer:
            peer.setblocking(False)
            try:
                await asyncio.wait_for(asyncio.get_running_loop().sock_connect(peer, str(path)), CONTROL_SECONDS)
            except ConnectionRefusedError:
                try:
                    if os.path.samestat(previous, path.lstat()):
                        path.unlink()
                except FileNotFoundError:
                    pass
            except FileNotFoundError:
                pass
            except OSError as error:
                raise OSError(f"cannot check launcher control socket {path}: {error or type(error).__name__}") from error
            else:
                raise OSError(f"launcher control socket already active: {path}")
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(str(path))
        owned = path.lstat()
        try:
            listener.listen()
            yield listener
        finally:
            try:
                if os.path.samestat(owned, path.lstat()):
                    path.unlink()
            except FileNotFoundError:
                pass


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
    # --serve execs Quickshell so readiness and shutdown use this same PID.
    launcher = Resident("launcher", (str(launcher_helper), "--serve", quickshell, str(root)),
                        env={"QS_ICON_THEME": "", "HARMONY_UWSM_ACTIVE": uwsm},
                        launcher_ipc_path=quickshell)
    notifications = Resident("notifications", (setpriv, "--no-new-privs", "--", *qs("notifications")),
                             env={"QS_ICON_THEME": ""}, umask=0o077)
    residents = [
        wallpaper, panel,
        Resident("idle", qs("idle"), env={"HARMONY_IDLE_CONTROL_SOCKET": str(idle_socket)}, socket_path=idle_socket),
        launcher, notifications,
    ]
    loop = asyncio.get_running_loop()

    stopped = asyncio.Event()

    def stop():
        stopped.set()
        for resident in residents:
            resident.stop()

    loop.add_signal_handler(signal.SIGTERM, stop)
    loop.add_signal_handler(signal.SIGINT, stop)
    loop.add_signal_handler(signal.SIGUSR1, panel.restart)
    loop.add_signal_handler(signal.SIGUSR2, wallpaper.restart)

    request_lock = asyncio.Lock()
    clients = {}
    async with control_socket(socket_path) as listener:
        async with asyncio.TaskGroup() as tasks:
            def accept(reader, writer):
                if stopped.is_set() or len(clients) >= CONTROL_CLIENTS:
                    writer.close()
                    return
                task = tasks.create_task(launcher_control(launcher, request_lock, reader, writer))
                clients[task] = writer
                task.add_done_callback(clients.pop)

            server = await asyncio.start_unix_server(accept, sock=listener, limit=CONTROL_FRAME_BYTES - 1)
            try:
                for resident in residents:
                    tasks.create_task(resident.run())
                await stopped.wait()
            finally:
                server.close()
                for task, writer in clients.items():
                    writer.close()
                    task.cancel()
        await server.wait_closed()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("config_root", type=Path)
    parser.add_argument("launcher_helper", type=Path)
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(name)s: %(levelname)s %(message)s")
    quickshell = shutil.which("quickshell")
    setpriv = shutil.which("setpriv")
    runtime = os.environ.get("RUNTIME_DIRECTORY")
    if not (quickshell and setpriv and runtime and Path(runtime).is_absolute() and os.environ.get("WAYLAND_DISPLAY")):
        LOG.error("quickshell, setpriv, a systemd runtime directory and a Wayland session are required")
        return 1
    if not args.launcher_helper.is_file() or not os.access(args.launcher_helper, os.X_OK):
        LOG.error("launcher helper missing or not executable: %s", args.launcher_helper)
        return 1
    for filename in ("dmenu/Launcher.qml", "panel.qml", "wallpaper.qml", "idle.qml", "notifications.qml"):
        if not (args.config_root / filename).is_file():
            LOG.error("resident config missing: %s", args.config_root / filename)
            return 1
    # Start watchers against an existing parent directory even on a fresh login.
    state_home = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
    try:
        (state_home / "harmony").mkdir(parents=True, exist_ok=True)
        asyncio.run(supervise(os.path.abspath(quickshell), setpriv,
                              args.config_root.absolute(), args.launcher_helper.absolute(),
                              Path(runtime) / "control.sock"))
    except OSError as error:
        LOG.error("coordinator failed: %s", error)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
