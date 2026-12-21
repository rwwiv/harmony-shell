"""Command-line implementation for the resident Harmony launcher."""

import argparse
import json
import os
from pathlib import Path
import re
import select
import signal
import socket
import subprocess
import sys
import time

SHARE = Path(os.environ.get("HARMONY_SHARE_ROOT") or Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "harmony")
CONFIG = Path(os.environ.get("HARMONY_DMENU_CONFIG") or SHARE / "dmenu")
LAUNCHER = Path(os.environ.get("HARMONY_LAUNCHER_CONFIG") or CONFIG / "Launcher.qml")
SHELL_UNIT = "harmony-shell.service"
THEME = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "harmony/current/theme/walker.css"
ICON_THEME = THEME.parent / "icons.theme"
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
        print(f"harmony-launcher: cannot read Walker palette, using defaults: {error}", file=sys.stderr)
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
        print(f"harmony-launcher: cannot read icon theme, using hicolor: {error}", file=sys.stderr)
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
            print(f"harmony-launcher: cannot scan standalone icons in {directory}: {error}", file=sys.stderr)
    return icons


def add_display_options(parser, prompt):
    parser.add_argument("-p", "--prompt", default=prompt)
    parser.add_argument("--width", type=int, default=528, help="panel width in logical pixels")
    parser.add_argument("--minheight", type=int, help="minimum list height (set equal to --maxheight for fixed sizing)")
    parser.add_argument("--maxheight", type=int, default=366, help="maximum list height")


def parse_display_args(parser, argv):
    args = parser.parse_args(argv)
    if args.minheight is None:
        args.minheight = args.maxheight
    if not 160 <= args.width <= 4096:
        parser.error("--width must be between 160 and 4096")
    if not 0 <= args.minheight <= args.maxheight <= 2160:
        parser.error("require 0 <= --minheight <= --maxheight <= 2160")
    return args


def parse_launcher_args(argv):
    parser = argparse.ArgumentParser(prog="harmony-launcher", description="Toggle the Spotlight-style launcher. Start preloads its user service; stop shuts it down.")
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
    action.add_argument("--selection-motion", choices=("snap", "slide"), help="change selection motion in the running launcher")
    action.add_argument("--refresh-icons", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--watch-icons", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--service-action", choices=("run", "ready", "stop"), help=argparse.SUPPRESS)
    add_display_options(parser, "Search…")
    parser.set_defaults(program="harmony-launcher", minheight=0)
    args = parse_display_args(parser, argv)
    if args.selection_motion is not None and args.command != "toggle":
        parser.error("--selection-motion cannot be combined with start or stop")
    if (args.launch_app is not None or args.open_file is not None or args.search_files or args.search_contents or args.calculate or args.preview_clipboard or args.copy_clipboard is not None or args.refresh_icons or args.watch_icons or args.service_action) and args.command != "toggle":
        parser.error("private helper actions cannot be combined with start or stop")
    return args


def run_owned(command, *, timeout=None, **kwargs):
    with subprocess.Popen(command, **kwargs) as process:
        try:
            returncode = process.wait(timeout=timeout)
        except BaseException:
            # Popen's KeyboardInterrupt cleanup may skip reaping after its
            # short grace period. Explicitly reap the handoff process.
            process.kill()
            process.wait()
            raise
        return subprocess.CompletedProcess(command, returncode)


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


def launcher_ipc(method, argument=None, *, pid=None):
    instance = ["--pid", str(pid)] if pid is not None else ["--path", str(LAUNCHER)]
    command = ["quickshell", "ipc", *instance, "call", "launcher", method]
    if argument is not None:
        command.append(argument)
    # Never retry a timed-out toggle: the remote side may already have applied it.
    return subprocess.run(command, capture_output=True, text=True, timeout=2, check=False)


def ipc_detail(response):
    return (response.stderr + response.stdout).strip() or f"exit status {response.returncode}"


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
        raise ValueError(f"launcher {method} was not acknowledged: {ipc_detail(response)}")
    return False


def launcher_options(args):
    options = {"width": args.width, "minHeight": args.minheight, "maxHeight": args.maxheight, "prompt": args.prompt}
    if args.mode != "auto":
        options["mode"] = args.mode
    return options


def run_launcher_service(args):
    request = launcher_options(args) | {
        "options": [], "inputOnly": False, "apps": True,
        "palette": read_palette(), "looseIcons": read_loose_icons(),
    }
    env = os.environ | {
        "QS_ICON_THEME": read_icon_theme(),
        "QS_LAUNCHER_REQUEST": json.dumps(request),
    }
    command = ["/usr/bin/quickshell", "--no-duplicate", "--path", str(LAUNCHER)]
    os.execve(command[0], command, env)


def wait_for_launcher(pid=None):
    deadline = time.monotonic() + 8
    while True:
        response = launcher_ipc("ping", pid=pid)
        if ipc_acknowledged(response, "ping"):
            return 0
        if time.monotonic() >= deadline:
            raise ValueError(f"launcher IPC did not become ready: {ipc_detail(response)}")
        time.sleep(0.05)


def stop_launcher_service(pid):
    if not pid:
        return 0
    try:
        descriptor = os.pidfd_open(pid)
    except ProcessLookupError:
        return 0
    try:
        response = launcher_ipc("quit", pid=pid)
        if not ipc_acknowledged(response, "quit") and not select.select([descriptor], [], [], 0)[0]:
            raise ValueError(f"launcher quit failed: {ipc_detail(response)}")
        # systemd signals the remaining cgroup as soon as ExecStop exits.
        # Give the launcher time to finish its active handoff first.
        if not select.select([descriptor], [], [], 17)[0]:
            raise ValueError("launcher did not exit after accepting quit")
    finally:
        os.close(descriptor)
    return 0


def control_launcher_service(command):
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    if not runtime:
        raise ValueError("XDG_RUNTIME_DIR is unavailable")
    path = Path(runtime) / "harmony-shell/control.sock"

    def request():
        with socket.socket(socket.AF_UNIX) as client:
            client.settimeout(25 if command == "stop" else 3)
            client.connect(str(path))
            client.sendall(f"launcher {command}\n".encode())
            with client.makefile("rb") as reply:
                if reply.readline(64) != b"ok\n":
                    raise ValueError(f"launcher {command} was not acknowledged by {SHELL_UNIT}")

    try:
        request()
    except (FileNotFoundError, ConnectionRefusedError):
        if command == "stop":
            return 0
        response = subprocess.run(["systemctl", "--user", "start", SHELL_UNIT],
                                  capture_output=True, text=True, timeout=15, check=False)
        if response.returncode:
            raise ValueError(f"cannot start {SHELL_UNIT}: {ipc_detail(response)}") from None
        request()
    return wait_for_launcher() if command == "start" else 0


def toggle_launcher(args):
    if args.service_action == "run":
        return run_launcher_service(args)
    if args.service_action == "ready":
        pid = int(os.environ.get("MAINPID") or 0)
        if not pid:
            raise ValueError("launcher process exited before IPC startup")
        return wait_for_launcher(pid)
    if args.service_action == "stop":
        return stop_launcher_service(int(os.environ.get("MAINPID") or 0))
    if args.command != "toggle":
        return control_launcher_service(args.command)

    argument = json.dumps(launcher_options(args))
    response = launcher_ipc("toggle", argument)
    if ipc_acknowledged(response, "toggle"):
        return 0
    if response.returncode not in (1, 255):
        raise ValueError(f"launcher toggle failed: {ipc_detail(response)}")

    # Start the same supervised launcher and wait for its IPC before toggling.
    control_launcher_service("start")
    response = launcher_ipc("toggle", argument)
    if not ipc_acknowledged(response, "toggle"):
        raise ValueError(f"launcher toggle failed: {ipc_detail(response)}")
    return 0


def closed_stdout(message):
    # Prevent Python from retrying the failed buffered write at shutdown.
    with open(os.devnull, "w") as sink:
        os.dup2(sink.fileno(), sys.stdout.fileno())
    print(message, file=sys.stderr)
    return 2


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
        if args.selection_motion is not None:
            response = launcher_ipc("setSelectionMotion", args.selection_motion)
            if response.returncode or response.stdout.strip() != args.selection_motion:
                raise ValueError(f"launcher selection motion was not acknowledged: {ipc_detail(response)}")
            print(args.selection_motion)
            return 0
        if args.launch_app is not None:
            launch_application(args.launch_app)
            return 0
        return toggle_launcher(args)
    except KeyboardInterrupt:
        return 130
    except subprocess.TimeoutExpired as error:
        print(f"{args.program}: launcher operation timed out after {error.timeout}s; not retried", file=sys.stderr)
        return 2
    except BrokenPipeError:
        return closed_stdout(f"{args.program}: stdout pipe closed before the response was delivered")
    except (OSError, ValueError, UnicodeError) as error:
        print(f"{args.program}: {error}", file=sys.stderr)
        return 2


def interrupted(_signum, _frame):
    raise KeyboardInterrupt


def install_signal_handlers():
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGHUP, interrupted)
