"""Shared implementation for harmony-launcher and the one-shot qs-dmenu picker."""

import argparse
from contextlib import contextmanager
import fcntl
import json
import os
from pathlib import Path
import re
import signal
import stat
import subprocess
import sys
import tempfile
import time

SHARE = Path(os.environ.get("HARMONY_SHARE_ROOT") or Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "harmony")
CONFIG = Path(os.environ.get("HARMONY_DMENU_CONFIG") or SHARE / "dmenu")
LAUNCHER = Path(os.environ.get("HARMONY_LAUNCHER_CONFIG") or CONFIG / "Launcher.qml")
THEME = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "harmony/current/theme/walker.css"
ICON_THEME = THEME.parent / "icons.theme"
MAX_INPUT = 4 * 1024 * 1024
PALETTE = {
    "base": "#1C1917",
    "text": "#888F94",
    "border": "#B4BDC3",
    "selected-text": "#E0E0E0",
}


def read_palette():
    try:
        css = THEME.read_text(encoding="utf-8")
        colors = dict(re.findall(r"@define-color\s+([\w-]+)\s+(#[0-9a-fA-F]{6})\s*;", css))
        return {key: colors[key] for key in PALETTE}
    except (OSError, UnicodeError, KeyError) as error:
        print(f"qs-dmenu: cannot read Walker palette, using defaults: {error}", file=sys.stderr)
        return PALETTE.copy()


def read_icon_theme():
    if os.environ.get("QS_ICON_THEME"):
        return os.environ["QS_ICON_THEME"]
    try:
        theme = ICON_THEME.read_text(encoding="utf-8").strip()
        if not theme:
            raise ValueError("empty icon theme name")
        return theme
    except (OSError, UnicodeError, ValueError) as error:
        print(f"qs-dmenu: cannot read icon theme, using hicolor: {error}", file=sys.stderr)
        return "hicolor"


def icon_search_paths():
    home = Path.home()
    data_home = Path(os.environ.get("XDG_DATA_HOME") or home / ".local/share")
    data_dirs = [Path(p) for p in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") if p]
    return [data_home / "icons", home / ".icons"] + [p / "icons" for p in data_dirs] + [p / "pixmaps" for p in [data_home, *data_dirs]]


def read_loose_icons(*, strict=False):
    """Index only unthemed files directly in icon roots, not whole theme trees."""
    icons = {}
    for directory in icon_search_paths():
        try:
            entries = sorted(directory.iterdir())
            for extension in (".svg", ".png", ".xpm"):
                for path in entries:
                    if path.suffix == extension and path.is_file():
                        source = path.absolute().as_uri()
                        icons.setdefault(path.stem, source)
                        icons.setdefault(path.name, source)
        except FileNotFoundError:
            continue
        except OSError as error:
            if strict:
                raise OSError(f"cannot scan standalone icons in {directory}: {error}") from error
            print(f"qs-dmenu: cannot scan standalone icons in {directory}: {error}", file=sys.stderr)
    return icons


def add_display_options(parser, prompt):
    parser.add_argument("-p", "--prompt", default=prompt)
    parser.add_argument("--width", type=int, default=644, help="panel width in logical pixels")
    parser.add_argument("--minheight", type=int, help="minimum list height (defaults to --maxheight for fixed sizing)")
    parser.add_argument("--maxheight", type=int, default=350, help="maximum list height")


def parse_display_args(parser, argv):
    args = parser.parse_args(argv)
    if args.minheight is None:
        args.minheight = args.maxheight
    if not 160 <= args.width <= 4096:
        parser.error("--width must be between 160 and 4096")
    if not 0 <= args.minheight <= args.maxheight <= 2160:
        parser.error("require 0 <= --minheight <= --maxheight <= 2160")
    return args


def parse_args(argv):
    parser = argparse.ArgumentParser(prog="qs-dmenu", description="Select a stdin line or return typed text using Quickshell.")
    parser.add_argument("--dmenu", action="store_true", help="accepted for Walker compatibility")
    parser.add_argument("--inputonly", action="store_true", help="return typed text instead of a choice")
    add_display_options(parser, "Search…")
    parser.set_defaults(apps=False, launch_app=None, program="qs-dmenu")
    return parse_display_args(parser, argv)


def parse_launcher_args(argv):
    parser = argparse.ArgumentParser(prog="harmony-launcher", description="Toggle the Spotlight-style launcher. Start preloads it in the background; stop shuts it down.")
    parser.add_argument("command", nargs="?", choices=("toggle", "start", "stop"), default="toggle")
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--launch-app", metavar="ID", help=argparse.SUPPRESS)
    action.add_argument("--open-file", metavar="PATH", help=argparse.SUPPRESS)
    action.add_argument("--search-files", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--search-contents", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--calculate", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--preview-clipboard", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--copy-clipboard", metavar="ID", help=argparse.SUPPRESS)
    parser.add_argument("--mode", choices=("auto", "clipboard", "emoji"), default="auto")
    action.add_argument("--refresh-icons", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--watch-icons", action="store_true", help=argparse.SUPPRESS)
    add_display_options(parser, "Search…")
    parser.set_defaults(apps=True, inputonly=False, program="harmony-launcher")
    args = parse_display_args(parser, argv)
    if (args.launch_app is not None or args.open_file is not None or args.search_files or args.search_contents or args.calculate or args.preview_clipboard or args.copy_clipboard is not None or args.refresh_icons or args.watch_icons) and args.command != "toggle":
        parser.error("private helper actions cannot be combined with start or stop")
    args.warmup = args.command == "start"
    args.stop = args.command == "stop"
    return args


def read_options(stream):
    if stream.isatty():
        raise ValueError("pipe newline-separated options on stdin, or use --inputonly")
    text = stream.read(MAX_INPUT + 1)
    if len(text) > MAX_INPUT:
        raise ValueError("stdin exceeds 4 Mi characters")
    if "\0" in text:
        raise ValueError("NUL bytes are not supported")
    if not text:
        return []
    lines = text.split("\n")
    if lines[-1] == "":
        lines.pop()
    if len(lines) > 10000:
        raise ValueError("stdin exceeds 10000 options")
    return lines


def run_owned(command, *, timeout=None, **kwargs):
    with subprocess.Popen(command, **kwargs) as process:
        try:
            returncode = process.wait(timeout=timeout)
        except BaseException:
            # Popen's KeyboardInterrupt cleanup may skip reaping after its
            # short grace period. Explicitly reap our private UI process.
            process.kill()
            process.wait()
            raise
        return subprocess.CompletedProcess(command, returncode)


@contextmanager
def application_instance(enabled, wait=False):
    if not enabled:
        yield True
        return
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    if not runtime or not Path(runtime).is_absolute():
        raise ValueError("harmony-launcher requires XDG_RUNTIME_DIR for its instance lock")
    directory = Path(runtime) / "harmony"
    directory.mkdir(mode=0o700, exist_ok=True)
    info = directory.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o022:
        raise ValueError(f"unsafe application runtime directory: {directory}")
    if info.st_mode & 0o077:
        directory.chmod(0o700, follow_symlinks=False)
    path = directory / "launcher.lock"
    descriptor = os.open(path, os.O_CREAT | os.O_RDWR | os.O_CLOEXEC | os.O_NOFOLLOW, 0o600)
    try:
        info = os.fstat(descriptor)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid():
            raise ValueError(f"unsafe application lock file: {path}")
        deadline = time.monotonic() + 8
        while True:
            try:
                fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                if not wait:
                    yield False
                    return
                if time.monotonic() >= deadline:
                    raise ValueError("timed out waiting for application launcher startup")
                time.sleep(0.025)
        yield True
    finally:
        # Closing releases the kernel lock, including on errors/signals. Do not
        # unlink: replacing the inode would let racing invocations lock different files.
        os.close(descriptor)


def run_picker(request):
    # Private per-invocation files keep options out of argv/logs and concurrent
    # calls isolated. The context also cleans up on cancellation and failures.
    with tempfile.TemporaryDirectory(prefix="qs-dmenu-") as directory:
        directory = Path(directory)
        request_path = directory / "request.json"
        response_path = directory / "response.json"
        request_path.write_text(json.dumps(request), encoding="utf-8")
        response_path.write_text("{}", encoding="utf-8")
        env = os.environ | {
            "QS_DMENU_REQUEST": str(request_path),
            "QS_DMENU_RESPONSE": str(response_path),
        }
        if request.get("apps", False):
            env["QS_ICON_THEME"] = read_icon_theme()
        # Interactive: lifetime is controlled by selection, Escape, or a signal,
        # rather than a timeout. run_owned reaps the child on interruption.
        process = run_owned(
            ["quickshell", "--path", str(CONFIG)],
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=sys.stderr,
        )
        if process.returncode != 0:
            raise ValueError(f"Quickshell exited with status {process.returncode}")
        response = json.loads(response_path.read_text(encoding="utf-8"))
        if not isinstance(response, dict) or type(response.get("accepted")) is not bool:
            raise ValueError("picker closed without a valid response; inspect Quickshell logs")
        if not response["accepted"]:
            return None
        text = response.get("text")
        if not isinstance(text, str) or "\n" in text or "\0" in text:
            raise ValueError("picker returned an invalid selection")
        if request.get("apps", False):
            validate_desktop_id(text)
        elif not request["inputOnly"] and text not in request["options"]:
            raise ValueError("picker returned an option not present in stdin")
        return text


def validate_desktop_id(desktop_id):
    if (
        not desktop_id
        or desktop_id.startswith("-")
        or "/" in desktop_id
        or "\\" in desktop_id
        or any(ord(char) < 32 or ord(char) == 127 for char in desktop_id)
    ):
        raise ValueError("picker returned an invalid desktop ID")


def launch_application(desktop_id):
    validate_desktop_id(desktop_id)
    # GTK preserves Terminal, DBusActivatable, Path, and Exec field codes.
    # Apps outlive this helper: journal streams prevent SIGPIPE when QProcess
    # closes its helper pipes. systemd-cat execs GTK, preserving handoff status.
    try:
        process = run_owned(
            ["uwsm-app", "-t", "scope", "--", "systemd-cat", "--identifier=harmony-launcher", "--", "gtk-launch", "--", desktop_id],
            start_new_session=True,
            stdin=subprocess.DEVNULL,
            stdout=sys.stderr,
            timeout=15,
        )
    except subprocess.TimeoutExpired as error:
        raise ValueError(
            f"launch handoff for {desktop_id!r} timed out; application may have started"
        ) from error
    except OSError as error:
        raise ValueError(f"cannot launch {desktop_id!r}: {error}") from error
    if process.returncode != 0:
        raise ValueError(f"launch handoff for {desktop_id!r} exited with status {process.returncode}; inspect journalctl --user -t harmony-launcher")


def launcher_ipc(method, argument=None):
    command = ["quickshell", "ipc", "--path", str(LAUNCHER), "call", "launcher", method]
    if argument is not None:
        command.append(argument)
    # Never retry a timed-out toggle: the remote side may already have applied it.
    return subprocess.run(command, capture_output=True, text=True, timeout=2, check=False)


def open_file(filename):
    path = Path(filename)
    if not path.is_absolute() or "\0" in filename:
        raise ValueError("selected file path is invalid")
    # Let the bounded GIO handoff check existence. An eager stat here can block
    # indefinitely on a stale filesystem before the handoff timeout starts.
    try:
        process = run_owned(
            ["uwsm-app", "-t", "scope", "--", "systemd-cat", "--identifier=harmony-launcher", "--", "gio", "open", "--", path.as_uri()],
            start_new_session=True, stdin=subprocess.DEVNULL, stdout=sys.stderr,
            timeout=15,
        )
    except subprocess.TimeoutExpired as error:
        raise ValueError("file-open handoff timed out; the application may have started") from error
    if process.returncode != 0:
        raise ValueError(f"file-open handoff exited with status {process.returncode}; inspect journalctl --user -t harmony-launcher")


def search_files(*, content=False):
    from file_search import search
    return query_helper((lambda query: search(query, content=True)) if content else search, "Invalid file-search request.")


def calculate():
    from calculator import evaluate
    return query_helper(evaluate, "Invalid calculation request.")


def query_helper(evaluate, invalid_message):
    try:
        request = json.loads(sys.stdin.readline(8193))
        if not isinstance(request, dict):
            raise ValueError("invalid search request")
        query = request.get("query")
        if not isinstance(query, str):
            raise ValueError("invalid search query")
    except (ValueError, UnicodeError):
        result = {"status": "error", "rows": [], "message": invalid_message}
    else:
        result = evaluate(query)
    print(json.dumps(result), flush=True)
    return 0


def ipc_acknowledged(response, method):
    expected = {"ping": {"ready"}, "toggle": {"opened", "closed"}, "quit": {"stopping"}}
    if response.returncode == 0 and response.stdout.strip() in expected[method]:
        return True
    # Quickshell can return zero for a connection whose handler failed. Never
    # replay a mutating call when the response doesn't acknowledge its result.
    if response.returncode == 0 and method != "ping":
        raise ValueError(f"launcher {method} was not acknowledged: " + response.stderr.strip() + response.stdout.strip())
    return False


def toggle_launcher(args):
    options = {"width": args.width, "minHeight": args.minheight, "maxHeight": args.maxheight, "prompt": args.prompt}
    if args.mode != "auto":
        options["mode"] = args.mode
    method = "quit" if args.stop else "ping" if args.warmup else "toggle"
    argument = json.dumps(options) if method == "toggle" else None
    response = launcher_ipc(method, argument)
    if ipc_acknowledged(response, method):
        return 0
    if args.stop:
        raise ValueError("cannot stop launcher: " + response.stderr.strip() + response.stdout.strip())

    # Only cold starts take a lock. Retest after acquiring it, since another
    # shortcut press may have finished starting the daemon while we waited.
    with application_instance(True, wait=True):
        response = launcher_ipc(method, argument)
        if ipc_acknowledged(response, method):
            return 0
        request = options | {
            "options": [], "inputOnly": False, "apps": True,
            "palette": read_palette(), "looseIcons": read_loose_icons(),
        }
        env = os.environ | {
            "QS_ICON_THEME": read_icon_theme(),
            "QS_LAUNCHER_REQUEST": json.dumps(request),
        }
        started = subprocess.run(
            ["quickshell", "--daemonize", "--no-duplicate", "--path", str(LAUNCHER)],
            env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True,
            timeout=5, check=False,
        )
        if started.returncode != 0:
            raise ValueError("launcher startup failed: " + started.stderr.strip() + started.stdout.strip())
        deadline = time.monotonic() + 3
        while True:
            ready = launcher_ipc("ping")
            if ipc_acknowledged(ready, "ping"):
                break
            if time.monotonic() >= deadline:
                raise ValueError("launcher IPC did not become ready: " + ready.stderr.strip() + ready.stdout.strip())
            time.sleep(0.025)
        if not args.warmup:
            response = launcher_ipc("toggle", argument)
            if not ipc_acknowledged(response, "toggle"):
                raise ValueError("launcher toggle failed: " + response.stderr.strip() + response.stdout.strip())
    return 0


def main(argv=None):
    return run_args(parse_args(argv))


def launcher_main(argv=None):
    return run_args(parse_launcher_args(argv))


def run_args(args):
    try:
        if getattr(args, "preview_clipboard", False):
            from clipboard_history import preview_stream

            return preview_stream()
        if getattr(args, "copy_clipboard", None) is not None:
            from clipboard_history import copy

            copy(args.copy_clipboard)
            return 0
        if getattr(args, "watch_icons", False):
            from icon_watch import watch_icons

            return watch_icons()
        if getattr(args, "refresh_icons", False):
            from icon_refresh import refresh_icons

            return refresh_icons()
        if getattr(args, "calculate", False):
            return calculate()
        if getattr(args, "search_files", False):
            return search_files()
        if getattr(args, "search_contents", False):
            return search_files(content=True)
        if getattr(args, "open_file", None) is not None:
            open_file(args.open_file)
            return 0
        if args.launch_app is not None:
            launch_application(args.launch_app)
            return 0
        if args.apps:
            return toggle_launcher(args)
        options = [] if args.inputonly else read_options(sys.stdin)
        if not options and not args.inputonly:
            return 1
        request = {
            "options": options, "inputOnly": args.inputonly, "apps": False,
            "prompt": args.prompt, "width": args.width,
            "minHeight": args.minheight, "maxHeight": args.maxheight,
            "palette": read_palette(), "looseIcons": {},
        }
        selection = run_picker(request)
        if selection is None:
            return 1
        print(selection, flush=True)
        return 0
    except KeyboardInterrupt:
        return 130
    except subprocess.TimeoutExpired as error:
        print(f"{args.program}: launcher operation timed out after {error.timeout}s; not retried", file=sys.stderr)
        return 2
    except BrokenPipeError:
        # Prevent Python from retrying the failed buffered write at shutdown.
        with open(os.devnull, "w") as sink:
            os.dup2(sink.fileno(), sys.stdout.fileno())
        print("qs-dmenu: stdout pipe closed before selection was delivered", file=sys.stderr)
        return 2
    except (OSError, ValueError, UnicodeError) as error:
        print(f"{args.program}: {error}", file=sys.stderr)
        return 2


def interrupted(_signum, _frame):
    raise KeyboardInterrupt


def install_signal_handlers():
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGHUP, interrupted)
