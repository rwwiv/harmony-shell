"""Command-line implementation for the resident Harmony launcher."""

import argparse
import json
import os
from pathlib import Path
import re
import select
import signal
import subprocess
import sys

SHARE = Path(os.environ.get("HARMONY_SHARE_ROOT") or Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "harmony")
CONFIG = Path(os.environ.get("HARMONY_DMENU_CONFIG") or SHARE / "dmenu")
LAUNCHER = Path(os.environ.get("HARMONY_LAUNCHER_CONFIG") or CONFIG / "Launcher.qml")
PROGRAM = "launcher helper"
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


def parse_launcher_args(argv):
    parser = argparse.ArgumentParser(prog=PROGRAM, description="Private launcher lifecycle and provider actions.")
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--launch-app", metavar="ID", help=argparse.SUPPRESS)
    action.add_argument("--open-file", metavar="PATH", help=argparse.SUPPRESS)
    action.add_argument("--search-files", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--search-contents", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--calculate", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--preview-clipboard", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--copy-clipboard", metavar="ID", help=argparse.SUPPRESS)
    action.add_argument("--refresh-icons", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--watch-icons", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--service-action", choices=("run", "stop"), help=argparse.SUPPRESS)
    return parser.parse_args(argv)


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


def run_launcher_service():
    request = {"palette": read_palette(), "looseIcons": read_loose_icons()}
    env = os.environ | {
        "QS_ICON_THEME": read_icon_theme(),
        "QS_LAUNCHER_REQUEST": json.dumps(request),
        "HARMONY_LAUNCHER_HELPER": str(Path(__file__).with_name("launcher_entry.py")),
    }
    command = ["/usr/bin/quickshell", "--no-duplicate", "--path", str(LAUNCHER)]
    os.execve(command[0], command, env)


def stop_launcher_service(pid):
    if not pid:
        return 0
    try:
        descriptor = os.pidfd_open(pid)
    except ProcessLookupError:
        return 0
    try:
        response = subprocess.run(
            ["/usr/bin/quickshell", "ipc", "--pid", str(pid), "call", "--", "launcher", "quit"],
            capture_output=True, text=True, timeout=2, check=False,
        )
        acknowledged = response.returncode == 0 and response.stdout.strip() == "stopping"
        if not acknowledged and not select.select([descriptor], [], [], 0)[0]:
            raise ValueError(f"launcher quit failed: {ipc_detail(response)}")
        # systemd signals the remaining cgroup as soon as ExecStop exits.
        # Give the launcher time to finish its active handoff first.
        if not select.select([descriptor], [], [], 17)[0]:
            raise ValueError("launcher did not exit after accepting quit")
    finally:
        os.close(descriptor)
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
        if args.launch_app is not None:
            launch_application(args.launch_app)
            return 0
        if args.service_action == "run":
            return run_launcher_service()
        if args.service_action == "stop":
            return stop_launcher_service(int(os.environ.get("MAINPID") or 0))
        raise ValueError("missing launcher helper action")
    except KeyboardInterrupt:
        return 130
    except subprocess.TimeoutExpired as error:
        print(f"{PROGRAM}: launcher operation timed out after {error.timeout}s; not retried", file=sys.stderr)
        return 2
    except BrokenPipeError:
        return closed_stdout(f"{PROGRAM}: stdout pipe closed before the response was delivered")
    except (OSError, ValueError, UnicodeError) as error:
        print(f"{PROGRAM}: {error}", file=sys.stderr)
        return 2


def interrupted(_signum, _frame):
    raise KeyboardInterrupt


def install_signal_handlers():
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGHUP, interrupted)
