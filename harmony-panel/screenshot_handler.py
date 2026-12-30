"""Frozen-frame screenshot export and desktop notification actions."""

import json
import fcntl
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys
import syslog
import tempfile
import re
import select
import time
import socket
import ctypes
import array
import threading
import stat
import zlib
from datetime import datetime

from PIL import Image

GUARDIAN = None
SCREENSHOT_NAME = re.compile(r"screenshot-\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}-\d{6}\.png")


def intersect(a, b):
    left, top = max(a[0], b[0]), max(a[1], b[1])
    right, bottom = min(a[2], b[2]), min(a[3], b[3])
    return (left, top, right, bottom) if right > left and bottom > top else None


def pixel_round(value):
    # Match QML's Math.round, including half-pixels at 1.5×.
    return math.floor(value + 0.5)


def export(request):
    """Composite frozen outputs in logical space, at the highest selected density."""
    started = time.monotonic()
    rect = request["rect"]
    x, y, width, height = (rect[k] for k in ("x", "y", "width", "height"))
    if not all(math.isfinite(v) for v in (x, y, width, height)) or min(width, height) <= 0:
        raise ValueError("Invalid selection rectangle")
    bounds = (x, y, x + width, y + height)
    pieces = []
    for source in request["sources"]:
        sx, sy, sw, sh = (source[k] for k in ("x", "y", "width", "height"))
        overlap = intersect(bounds, (sx, sy, sx + sw, sy + sh))
        if overlap:
            pieces.append((source, overlap))
    if not pieces:
        raise ValueError("Selection does not intersect a display")
    scale = max(source["pixelWidth"] / source["width"] for source, _ in pieces)
    size = (max(1, pixel_round(width * scale)), max(1, pixel_round(height * scale)))
    if size[0] * size[1] > 150_000_000:
        raise ValueError("Screenshot exceeds the 150 megapixel limit")
    output = None
    for source, overlap in pieces:
        with Image.open(source["path"], formats=["BMP"]) as image:
            if image.size != (source["pixelWidth"], source["pixelHeight"]):
                # Qt's integer logical grab size cannot represent every physical
                # size at fractional DPR. Normalize the at-most-one-logical-pixel
                # oversample before cropping in the original buffer coordinates.
                expected = (source["pixelWidth"], source["pixelHeight"])
                if any(actual < wanted or actual - wanted > math.ceil(source["pixelWidth"] / source["width"])
                       for actual, wanted in zip(image.size, expected)):
                    raise ValueError("Frozen frame dimensions changed")
                image = image.resize(expected, Image.Resampling.LANCZOS)
            left, top, right, bottom = overlap
            dx = source["pixelWidth"] / source["width"]
            dy = source["pixelHeight"] / source["height"]
            crop = ((left - source["x"]) * dx, (top - source["y"]) * dy,
                    (right - source["x"]) * dx, (bottom - source["y"]) * dy)
            target = (pixel_round((left - x) * scale), pixel_round((top - y) * scale),
                      pixel_round((right - x) * scale), pixel_round((bottom - y) * scale))
            target_size = (target[2] - target[0], target[3] - target[1])
            if min(target_size) > 0:
                if crop == (0, 0, *image.size) and target_size == image.size:
                    image.load()
                    tile = image
                elif all(value.is_integer() for value in crop) and target_size == (int(crop[2] - crop[0]), int(crop[3] - crop[1])):
                    tile = image.crop(crop)
                else:
                    tile = image.resize(target_size, Image.Resampling.LANCZOS, box=crop)
                if tile.mode != "RGB":
                    tile = tile.convert("RGB")
                if len(pieces) == 1 and target == (0, 0, *size):
                    output = tile
                    output.info.clear()  # Don't export transport metadata.
                else:
                    if output is None:
                        output = Image.new("RGB", size)
                    output.paste(tile, target[:2])
    if output is None:
        raise ValueError("Selection does not cover a pixel")
    composed = time.monotonic()
    directory = Path(tempfile.mkdtemp(prefix="harmony-shot-", dir=runtime_directory()))
    path = directory / (datetime.now().strftime("screenshot-%Y-%m-%d_%H-%M-%S-%f") + ".png")
    try:
        with path.open("xb") as stream:
            os.chmod(path, 0o600)
            output.save(stream, format="PNG", compress_level=1, compress_type=zlib.Z_RLE)
    except BaseException:
        shutil.rmtree(directory)
        raise
    encoded = time.monotonic()
    # The complete original now has an independent owner before wl-copy can
    # block or either shell/listener can die. No interpreter is executed.
    try:
        recover_later(str(path))
    except (OSError, RuntimeError) as exc:
        recovery = save_staged(str(path))
        raise RuntimeError(f"Screenshot guardian unavailable; original saved at {recovery}") from exc
    registered = time.monotonic()
    warning = ""
    try:
        with path.open("rb") as stream:
            subprocess.run(["wl-copy", "--type", "image/png"], stdin=stream, timeout=10, check=True)
    except (OSError, subprocess.SubprocessError) as exc:
        warning = "Could not copy the screenshot to clipboard"
        syslog.syslog(syslog.LOG_ERR, f"harmony screenshot clipboard: {exc}")
    copied = time.monotonic()
    if not request.get("deferSave", False):
        path = save_staged(str(path))
    finished = time.monotonic()
    return {"path": str(path), "warning": warning, "timings": {
        "composeMs": round((composed - started) * 1000, 1),
        "pngMs": round((encoded - composed) * 1000, 1),
        "guardianMs": round((registered - encoded) * 1000, 1),
        "clipboardMs": round((copied - registered) * 1000, 1),
        "saveMs": round((finished - copied) * 1000, 1),
        "totalMs": round((finished - started) * 1000, 1),
    }}


def runtime_directory():
    value = os.environ.get("XDG_RUNTIME_DIR", "")
    if not value or not Path(value).is_absolute():
        raise RuntimeError("XDG_RUNTIME_DIR is unavailable")
    return Path(value)


def staged_path(value):
    path = Path(value)
    runtime = runtime_directory()
    if (path.parent.parent != runtime
            or not re.fullmatch(r"harmony-shot-[A-Za-z0-9_-]+", path.parent.name)
            or not SCREENSHOT_NAME.fullmatch(path.name)
            or path.parent.is_symlink() or path.is_symlink()):
        raise ValueError("Invalid staged screenshot path")
    return path


def destination(path):
    return Path.home() / "Pictures" / "Screenshots" / path.name


def persist_image(path, target=None):
    """Publish a complete file without overwriting an existing screenshot."""
    target = target or destination(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(prefix=".harmony-save-", dir=target.parent) as output:
        with path.open("rb") as source:
            shutil.copyfileobj(source, output)
        output.flush()
        os.fsync(output.fileno())
        os.link(output.name, target)
    return target


def save_staged(value):
    path = staged_path(value)
    if not path.parent.exists():
        # Repeated dismissal/reload requests are harmless after completion.
        if destination(path).is_file():
            return destination(path)
        raise FileNotFoundError("Staged screenshot is unavailable: " + str(path))
    with (path.parent / "owner.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return None  # An annotation/save owner already holds this capture.
        if not path.exists() and destination(path).is_file():
            return destination(path)
        target = persist_image(path)
        shutil.rmtree(path.parent)
        syslog.syslog(syslog.LOG_INFO, "harmony screenshot saved: " + str(target))
        return target


def report_failure(summary, detail):
    syslog.syslog(syslog.LOG_ERR, summary + ": " + detail)
    try:
        subprocess.run(["/usr/bin/notify-send", "--app-name=Harmony Screenshot",
                        "--urgency=critical", "--", summary, detail], timeout=5, check=True)
    except (OSError, subprocess.SubprocessError) as error:
        syslog.syslog(syslog.LOG_ERR, f"harmony screenshot error notification: {error}")


def identity(info):
    if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_uid != os.geteuid():
        raise RuntimeError("Expected a private screenshot file")
    return info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns


def validate_edit(file):
    # verify() checks PNG integrity without decoding the pixels.
    with Image.open(file, formats=["PNG"]) as image:
        if image.width * image.height > 150_000_000:
            raise ValueError("Oversized Satty output")
        image.verify()
    file.seek(0)
    with Image.open(file, formats=["PNG"]) as image:
        image.load()


def check_editor_result(code, log):
    # Satty can report a failed Save and still exit successfully on Escape.
    # Do not mistake that for intentional cancellation and delete the original.
    log.seek(0)
    save_error = ""
    tail = ""
    for raw in log:
        line = raw.decode(errors="replace")
        tail = (tail + line)[-4096:]
        if any(marker in line for marker in ("Error while saving file:", "Error while saving file '",
                                             "Error serializing image:", "Error writing image to stdout:")):
            save_error = line.strip()[:2048]
    if code:
        raise RuntimeError(f"Satty exited {code}: {tail.strip()}")
    if save_error:
        raise RuntimeError(save_error)


def publish_edit(candidate, target, original):
    with os.fdopen(os.open(candidate, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as file:
        identity(os.fstat(file.fileno()))
        os.fchmod(file.fileno(), 0o600)
        stamp = identity(os.fstat(file.fileno()))
        try:
            validate_edit(file)
        except (OSError, SyntaxError, ValueError, Image.DecompressionBombError, zlib.error) as error:
            raise RuntimeError("Satty output is incomplete or invalid: " + str(error)) from error
        os.fsync(file.fileno())
        if identity(candidate.lstat()) != stamp:
            raise RuntimeError("Satty output changed during validation")
        if original is None:
            os.link(candidate, target)
        else:
            if identity(target.lstat()) != original:
                raise RuntimeError("Saved screenshot changed during editing")
            os.replace(candidate, target)


def run_editor(value, held_lock=None, accepted=None, original=None):
    path = Path(value)
    staged = path.parent.name.startswith("harmony-shot-")
    if staged:
        path = staged_path(value)
    # Detached supervisor owns the input and the editor lifetime. In particular,
    # Satty's stdout/stderr never inherit pipes closed by the preview helper.
    with held_lock if held_lock is not None else (path.parent / "owner.lock").open("a") if staged else tempfile.TemporaryFile() as lock:
        if staged:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                return
        target = destination(path) if staged else path
        try:
            if not staged and original is None:
                original = identity(path.lstat())
            if accepted is not None:
                # The guardian now holds the stage lock and owns recovery.
                accepted()
            satty = shutil.which("satty")
            if not satty:
                raise RuntimeError("Satty is not installed")
            target.parent.mkdir(parents=True, exist_ok=True)
            # A private sibling keeps Satty away from the original and allows
            # atomic publication without copying the validated output again.
            with tempfile.TemporaryDirectory(prefix=".harmony-edit-", dir=target.parent) as work:
                candidate = Path(work) / "candidate.png"
                config = Path(work) / "satty.toml"
                config.write_text("[general]\nsave-after-copy = false\n")
                command = [satty, "--filename", "-", "--output-filename", str(candidate),
                           "--copy-command", "/usr/bin/wl-copy", "--actions-on-escape", "exit",
                           "--config", str(config)]
                with path.open("rb") as image, tempfile.TemporaryFile() as log:
                    if not staged and identity(os.fstat(image.fileno())) != original:
                        raise RuntimeError("Saved screenshot changed before editing")
                    child = subprocess.Popen(command, stdin=image, stdout=log, stderr=log)
                    syslog.syslog(syslog.LOG_INFO, f"harmony screenshot editor started: pid={child.pid}")
                    try:
                        code = child.wait(timeout=86400)
                    except BaseException:
                        child.kill()
                        child.wait(timeout=5)
                        raise
                    check_editor_result(code, log)
                if candidate.exists():
                    publish_edit(candidate, target, original)
                elif staged:
                    persist_image(path, target)
            if staged:
                shutil.rmtree(path.parent)
            syslog.syslog(syslog.LOG_INFO, "harmony screenshot editor closed: " + str(target))
        except (OSError, RuntimeError, subprocess.SubprocessError) as error:
            recovery = str(path)
            if staged and path.exists():
                try:
                    recovery_target = target
                    if target.exists():
                        recovery_target = target.with_name(datetime.now().strftime("screenshot-%Y-%m-%d_%H-%M-%S-%f") + ".png")
                    recovery = str(persist_image(path, recovery_target))
                    shutil.rmtree(path.parent)
                except OSError as save_error:
                    syslog.syslog(syslog.LOG_ERR, f"harmony screenshot recovery save: {save_error}")
            report_failure("Screenshot editor failed", f"{error}\nOriginal preserved at {recovery}")


def detach(keep):
    """Continue accepted image ownership, never inherit a panel/socket pipe."""
    os.setsid()
    ctypes.CDLL(None).prctl(1, 0)
    for entry in Path("/proc/self/fd").iterdir():
        fd = int(entry.name)
        if fd > 2 and fd != keep:
            try:
                os.close(fd)
            except OSError:
                pass
    with open(os.devnull, "r+b") as null:
        for fd in (0, 1, 2):
            os.dup2(null.fileno(), fd)


def recover_later(path, grace=60):
    """Register with the independent guardian that predates every action."""
    if GUARDIAN is None:
        raise RuntimeError("The startup screenshot guardian is unavailable")
    GUARDIAN.submit("recover", {"path": path, "grace": grace})


MAX_FRAME = 65536


class Guardian:
    """Started before readiness. Threads own accepted images across shell death."""

    def __init__(self):
        self.channel, child = socket.socketpair(socket.AF_UNIX, socket.SOCK_SEQPACKET)
        self.lock = threading.Lock()
        self.sequence = 0
        self.failed = False
        self.pid = os.fork()  # Startup only, before any connection threads exist.
        if self.pid == 0:
            try:
                self.channel.close()
                detach(child.fileno())
                guardian_loop(child)
            finally:
                os._exit(0)
        child.close()
        self.channel.settimeout(6)
        if self.channel.recv(4096) != b"READY":
            raise RuntimeError("Screenshot guardian did not become ready")

    def submit(self, operation, args, ownership=None):
        with self.lock:
            self.sequence += 1
            ident = self.sequence
            message = json.dumps({"id": ident, "operation": operation, "args": args}).encode()
            ancillary = []
            if ownership is not None:
                ancillary = [(socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array("i", [ownership.fileno()]))]
            try:
                if self.channel.sendmsg([message], ancillary) != len(message):
                    raise RuntimeError("Incomplete guardian request; not replayed")
                reply = json.loads(self.channel.recv(MAX_FRAME))
                if reply.get("id") != ident or type(reply.get("ok")) is not bool:
                    raise RuntimeError("Invalid guardian response")
            except (OSError, ValueError, RuntimeError):
                self.failed = True
                self.channel.close()  # Never reuse an ambiguously written channel.
                raise
            if not reply["ok"]:
                raise RuntimeError(reply.get("error", "Screenshot guardian rejected action"))
            return reply.get("result", {})

    def close(self):
        self.channel.close()


def guardian_loop(channel):
    """No process creation here: recovery bookkeeping plus bounded action threads."""
    global GUARDIAN
    GUARDIAN = None
    recoveries = {}
    directories = set()
    jobs = set()
    jobs_lock = threading.Lock()
    write_lock = threading.Lock()
    admission = threading.BoundedSemaphore(8)
    connected = True

    def reply(ident, success=True, error="", result=None):
        with write_lock:
            try:
                channel.send(json.dumps({"id": ident, "ok": success, "error": error, "result": result or {}}).encode())
            except OSError as exc:
                syslog.syslog(syslog.LOG_ERR, f"harmony screenshot guardian reply: {exc}")

    def action(request, ownership):
        acknowledged = False
        def accepted():
            nonlocal acknowledged
            acknowledged = True
            reply(request["id"])
        try:
            args = request["args"]
            if request["operation"] == "annotate":
                run_editor(args["path"], held_lock=ownership, accepted=accepted)
                if not acknowledged:
                    reply(request["id"], False, "Screenshot editor did not accept ownership")
            else:
                accepted()
                notify(args["path"], args.get("warning", ""))
        except Exception as exc:
            # Thread boundary: an unexpected failure must reach syslog too,
            # never disappear into a detached resident's stderr.
            report_failure("Screenshot action failed", str(exc))
            if not acknowledged:
                reply(request["id"], False, str(exc)[:2048])
        finally:
            if ownership is not None:
                ownership.close()
            with jobs_lock:
                jobs.discard(threading.current_thread())
            admission.release()

    channel.send(b"READY")
    while connected or recoveries or jobs:
        readable = select.select([channel] if connected else [], [], [], .25)[0]
        if readable:
            frame, ancillary, flags, _ = channel.recvmsg(MAX_FRAME + 1, socket.CMSG_SPACE(array.array("i").itemsize))
            if not frame:
                connected = False
                for directory in tuple(directories):
                    try:
                        cleanup(directory)
                    except (OSError, ValueError) as exc:
                        syslog.syslog(syslog.LOG_ERR, f"harmony screenshot guardian cleanup directory={directory}: {exc}")
                    directories.discard(directory)
                for recovery in recoveries.values():
                    recovery["next"] = 0
            else:
                ownership = None
                request = {}
                try:
                    if flags & (socket.MSG_TRUNC | socket.MSG_CTRUNC) or len(frame) > MAX_FRAME:
                        raise ValueError("Oversized guardian request")
                    request = json.loads(frame)
                    for level, kind, data in ancillary:
                        if level == socket.SOL_SOCKET and kind == socket.SCM_RIGHTS:
                            descriptors = array.array("i")
                            descriptors.frombytes(data[:descriptors.itemsize])
                            ownership = os.fdopen(descriptors[0], "a")
                    operation = request["operation"]
                    if operation == "prepare":
                        if len(directories) >= 64:
                            raise RuntimeError("Screenshot temporary directory limit reached")
                        directory = tempfile.mkdtemp(prefix="harmony-screenshot-", dir=runtime_directory())
                        directories.add(directory)
                        reply(request["id"], result={"directory": directory})
                    elif operation == "cleanup":
                        directory = request["args"]["directory"]
                        if directory in directories:
                            cleanup(directory)
                            directories.remove(directory)
                        reply(request["id"])
                    elif operation == "recover":
                        path = str(staged_path(request["args"]["path"]))
                        if len(recoveries) >= 64:
                            # Direct saves can finish long before their grace expires.
                            recoveries = {p: r for p, r in recoveries.items() if Path(p).exists()}
                        if len(recoveries) >= 64 and path not in recoveries:
                            raise RuntimeError("Screenshot recovery queue is full")
                        recoveries[path] = {"next": time.monotonic() + min(60, max(0, request["args"].get("grace", 60))), "errors": 0}
                        reply(request["id"])
                    elif operation in ("annotate", "notify"):
                        if not admission.acquire(blocking=False):
                            raise RuntimeError("Screenshot action queue is full")
                        thread = threading.Thread(target=action, args=(request, ownership))
                        with jobs_lock:
                            jobs.add(thread)
                        try:
                            thread.start()
                        except RuntimeError:
                            with jobs_lock:
                                jobs.discard(thread)
                            admission.release()
                            raise
                        ownership = None
                    else:
                        raise ValueError("Unknown guardian action")
                except (OSError, ValueError, KeyError, TypeError, RuntimeError) as exc:
                    reply(request.get("id"), False, str(exc)[:2048])
                finally:
                    if ownership is not None:
                        ownership.close()
        now = time.monotonic()
        for path, recovery in tuple(recoveries.items()):
            if now < recovery["next"]:
                continue
            try:
                if not Path(path).exists() or save_staged(path) is not None:
                    del recoveries[path]
                    continue
            except (OSError, ValueError, RuntimeError) as exc:
                recovery["errors"] += 1
                report_failure("Screenshot recovery failed", f"{exc}\nOriginal at {path}")
                if recovery["errors"] >= 3:
                    del recoveries[path]
                    continue
            recovery["next"] = now + 1
    channel.close()


def dispatch(request, leases, directories):
    operation = request.get("operation")
    args = request.get("args", {})
    if not isinstance(args, dict):
        raise ValueError("Invalid screenshot arguments")
    if operation == "prepare":
        if GUARDIAN is None:
            raise RuntimeError("The startup screenshot guardian is unavailable")
        # Creation and registration are one guardian operation. A hard kill
        # before this response cannot strand private full-frame pixels.
        directory = GUARDIAN.submit("prepare", {})["directory"]
        directories.add(directory)
        return {"directory": directory}
    if operation == "export":
        for index, source in enumerate(args["sources"]):
            frame = Path(source["path"])
            if (str(frame.parent) not in directories or frame.name != f"{index}.bmp"
                    or frame.is_symlink() or not frame.is_file()):
                raise ValueError("Invalid frozen frame path")
        result = export(args)
        # Hand off the notification before replying so it survives a worker exit.
        if args.get("notify") and not args.get("deferSave"):
            try:
                GUARDIAN.submit("notify", {"path": result["path"], "warning": result["warning"]})
            except (OSError, ValueError, RuntimeError) as exc:
                # The file is already saved. Never replay an ambiguous handoff.
                print(f"harmony screenshot operation=notify id={request.get('id')}: {exc}",
                      file=sys.stderr, flush=True)
        return result
    if operation == "cleanup":
        directory = args["directory"]
        if directory not in directories:
            raise ValueError("Screenshot temporary directory is not owned by this client")
        if GUARDIAN is None:
            raise RuntimeError("The startup screenshot guardian is unavailable")
        GUARDIAN.submit("cleanup", {"directory": directory})
        directories.discard(directory)
        return {}
    if operation not in ("save", "annotate", "notify", "adopt"):
        raise NotImplementedError("Unknown screenshot operation")
    path = args["path"]
    if not isinstance(path, str) or len(path) > 4096:
        raise ValueError("Invalid screenshot path")
    if operation == "annotate" and Path(path).parent.name.startswith("harmony-shot-"):
        staged_path(path)
    elif operation in ("annotate", "notify"):
        saved = Path(path)
        if saved != destination(saved) or not SCREENSHOT_NAME.fullmatch(saved.name):
            raise ValueError("Invalid saved screenshot path")
        identity(saved.lstat())
    if operation == "adopt":
        stage = staged_path(path)
        lock = (stage.parent / "owner.lock").open("a")
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            identity(stage.lstat())
        except BaseException:
            lock.close()
            raise
        old = leases.pop(path, None)
        if old:
            old.close()
        leases[path] = lock
        return {}
    lock = leases.pop(path, None)
    if operation == "annotate":
        try:
            if not Path(path).is_file():
                raise FileNotFoundError("Screenshot input is unavailable: " + path)
            GUARDIAN.submit("annotate", {"path": path}, lock)
        finally:
            if lock is not None:
                lock.close()
        return {}
    if lock:
        lock.close()
    if operation == "save":
        result = save_staged(path)
        return {"path": str(result) if result else ""}
    if not Path(path).is_file():
        raise FileNotFoundError("Screenshot input is unavailable: " + path)
    if GUARDIAN is None:
        raise RuntimeError("The startup screenshot guardian is unavailable")
    warning = args.get("warning", "")
    if not isinstance(warning, str) or len(warning) > 2048:
        raise ValueError("Invalid screenshot notification warning")
    GUARDIAN.submit("notify", {"path": path, "warning": warning})
    return {}


class Session:
    """Own frozen frames and preview leases for one ordered client."""

    def __init__(self):
        self.leases = {}
        self.directories = set()

    def dispatch(self, request):
        return dispatch(request, self.leases, self.directories)

    def close(self):
        for lock in self.leases.values():
            lock.close()
        for directory in self.directories:
            try:
                GUARDIAN.submit("cleanup", {"directory": directory})
            except (OSError, RuntimeError, ValueError) as exc:
                print(f"harmony screenshot cleanup directory={directory}: {exc}", file=sys.stderr, flush=True)


def notify(path, warning=""):
    original = identity(Path(path).lstat())
    result = subprocess.run(
        ["notify-send", "--app-name=Harmony Screenshot", "--icon=camera-photo-symbolic",
         "--hint=string:image-path:" + path, "--expire-time=10000",
         "--action=default=default", "--action=annotate=Annotate",
         "Screenshot saved" if warning else "Screenshot saved and copied",
         warning],
        capture_output=True, text=True, timeout=86400, check=True,
    )
    if result.stdout.strip() in ("default", "annotate"):
        run_editor(path, original=original)


def cleanup(directory):
    path = Path(directory)
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    if path.parent != runtime or not path.name.startswith("harmony-screenshot-"):
        raise ValueError("Invalid screenshot temporary directory")
    if path.exists():
        shutil.rmtree(path)
