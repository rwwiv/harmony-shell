import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import signal
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import ANY, Mock, call, patch


MODULE = Path.home() / ".config/quickshell/dmenu/launcher_cli.py"
spec = importlib.util.spec_from_file_location("launcher_cli", MODULE)
assert spec is not None
cli = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(cli)


class PickerCliTests(unittest.TestCase):
    def setUp(self):
        runtime = tempfile.TemporaryDirectory(prefix="qs-dmenu-test-runtime-")
        self.addCleanup(runtime.cleanup)
        environment = patch.dict(os.environ, {"XDG_RUNTIME_DIR": runtime.name})
        environment.start()
        self.addCleanup(environment.stop)

    def invoke(self, text, response, args=(), returncode=0):
        paths = []

        def run(command, **kwargs):
            self.assertEqual(command, ["quickshell", "--path", str(cli.CONFIG)])
            request_path = Path(kwargs["env"]["QS_DMENU_REQUEST"])
            response_path = Path(kwargs["env"]["QS_DMENU_RESPONSE"])
            paths.append(request_path.parent)
            self.assertEqual(request_path.parent.stat().st_mode & 0o777, 0o700)
            response_path.write_text(json.dumps(response))
            return subprocess.CompletedProcess(command, returncode)

        stdout, stderr = io.StringIO(), io.StringIO()
        with patch.object(cli.sys, "stdin", io.StringIO(text)), patch.object(cli, "read_palette", return_value=cli.PALETTE), patch.object(cli, "run_owned", side_effect=run), contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            code = cli.main(list(args))
        for path in paths:
            self.assertFalse(path.exists(), "invocation files were not cleaned up")
        return code, stdout.getvalue(), stderr.getvalue()

    def test_stdin_selection_cases_preserve_contract(self):
        cases = (
            ("unicode tabs and metacharacters", "󰒙  Audioengine\t$(not-a-command)  \n", {"accepted": True, "text": "󰒙  Audioengine\t$(not-a-command)  "}, (), (0, "󰒙  Audioengine\t$(not-a-command)  \n", "")),
            ("cancel", "one\n", {"accepted": False}, (), (1, "", "")),
            ("input only text", "", {"accepted": True, "text": "typed"}, ("--inputonly",), (0, "typed\n", "")),
            ("input only empty text", "", {"accepted": True, "text": ""}, ("--inputonly",), (0, "\n", "")),
        )
        for name, text, response, args, want in cases:
            with self.subTest(name=name):
                self.assertEqual(self.invoke(text, response, args), want)

    def test_stdin_failure_cases_surface_errors(self):
        cases = (
            ("unknown selection", "one\n", {"accepted": True, "text": "two"}, "not present in stdin"),
            ("invalid response", "one\n", {}, "without a valid response"),
        )
        for name, text, response, message in cases:
            with self.subTest(name=name):
                code, output, error = self.invoke(text, response)
                self.assertEqual((code, output), (2, ""))
                self.assertIn(message, error)

    def test_stdin_quickshell_failure_surfaces(self):
        code, output, error = self.invoke("one\n", {}, returncode=3)
        self.assertEqual((code, output), (2, ""))
        self.assertIn("status 3", error)

    def test_empty_stdin_does_not_launch(self):
        with patch.object(cli.sys, "stdin", io.StringIO("")), patch.object(cli, "run_picker") as run:
            self.assertEqual(cli.main([]), 1)
            run.assert_not_called()

    def test_stdin_input_limits_and_blank_lines(self):
        for name, text in (("nul", "\0"), ("size", "x" * (cli.MAX_INPUT + 1)), ("count", "x\n" * 10001)):
            with self.subTest(name=name):
                with self.assertRaises(ValueError):
                    cli.read_options(io.StringIO(text))
        self.assertEqual(cli.read_options(io.StringIO("\nlast")), ["", "last"])

    def test_picker_parse_dimensions_modes_and_prompts(self):
        for args in ((["--width", "0"]), (["--minheight", "400", "--maxheight", "300"]), (["--apps"]), (["--warmup"]), (["--stop"])):
            with self.subTest(args=args), contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                cli.parse_args(args)
        self.assertEqual(cli.parse_args([]).prompt, "Search…")
        self.assertEqual(cli.parse_args(["--maxheight", "500"]).minheight, 500)
        self.assertEqual(cli.parse_args(["--minheight", "0"]).minheight, 0)

    def test_launcher_parse_command_contract(self):
        cases = (
            ("default toggles", [], "toggle", False, False),
            ("start warms up", ["start"], "start", True, False),
            ("stop quits", ["stop"], "stop", False, True),
        )
        for name, argv, command, warmup, stop in cases:
            with self.subTest(name=name):
                args = cli.parse_launcher_args(argv)
                self.assertEqual((args.command, args.warmup, args.stop, args.prompt), (command, warmup, stop, "Search…"))
        for argv in (("--apps",), ("--warmup",), ("--stop",)):
            with self.subTest(argv=argv), contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                cli.parse_launcher_args(list(argv))

    def test_thin_wrapper_help_exposes_separate_public_commands(self):
        cases = (
            ("picker", Path.home() / ".local/bin/qs-dmenu", "Select a stdin line"),
            ("launcher", Path.home() / ".local/bin/harmony-launcher", "Toggle the Spotlight-style launcher"),
        )
        for name, command, description in cases:
            with self.subTest(name=name):
                process = subprocess.run([str(command), "--help"], capture_output=True, text=True, timeout=5, env=os.environ | {"PYTHONDONTWRITEBYTECODE": "1"})
                self.assertEqual(process.returncode, 0, process.stderr)
                self.assertIn(description, process.stdout)

    def test_palette_and_icon_fallbacks_are_isolated(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            palette = dict.fromkeys(cli.PALETTE, "#123456")
            css = root / "walker.css"
            css.write_text("\n".join(f"@define-color {key} {value};" for key, value in palette.items()))
            theme = root / "icons.theme"
            theme.write_text("Yaru-sage\n")
            with patch.object(cli, "THEME", css), patch.object(cli, "ICON_THEME", theme), patch.dict(os.environ, {"QS_ICON_THEME": ""}):
                self.assertEqual(cli.read_palette(), palette)
                self.assertEqual(cli.read_icon_theme(), "Yaru-sage")
                with patch.dict(os.environ, {"QS_ICON_THEME": "breeze-dark"}):
                    self.assertEqual(cli.read_icon_theme(), "breeze-dark")

    def test_missing_icon_theme_warns_and_falls_back(self):
        error = io.StringIO()
        with tempfile.TemporaryDirectory() as directory:
            with patch.object(cli, "ICON_THEME", Path(directory) / "missing"), patch.dict(os.environ, {"QS_ICON_THEME": ""}), contextlib.redirect_stderr(error):
                self.assertEqual(cli.read_icon_theme(), "hicolor")
        self.assertIn("cannot read icon theme", error.getvalue())

    def test_standalone_icons_preserve_root_precedence(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            user, system = root / "user", root / "system"
            user.mkdir(); system.mkdir()
            (user / "xpra.png").write_text("fixture")
            (system / "xpra.svg").write_text("fixture")
            (system / "theme").mkdir(); (system / "theme/inside.svg").write_text("fixture")
            with patch.object(cli, "icon_search_paths", return_value=[user, system]):
                icons = cli.read_loose_icons()
            self.assertEqual(icons["xpra"], (user / "xpra.png").as_uri())
            self.assertNotIn("inside", icons)

    def test_picker_failures_clean_temporary_files(self):
        for failure in (FileNotFoundError("quickshell"), KeyboardInterrupt()):
            paths = []
            def fail(_command, **kwargs):
                paths.append(Path(kwargs["env"]["QS_DMENU_REQUEST"]).parent)
                raise failure
            with self.subTest(failure=type(failure).__name__), patch.object(cli, "run_owned", side_effect=fail), self.assertRaises(type(failure)):
                cli.run_picker({"options": ["one"], "inputOnly": False})
            self.assertFalse(paths[0].exists())

    def test_launcher_hot_paths_do_not_read_cold_resources_or_spawn(self):
        response = subprocess.CompletedProcess([], 0, "opened\n", "")
        with patch.object(cli, "launcher_ipc", return_value=response) as ipc, patch.object(cli, "read_palette", side_effect=AssertionError("palette")), patch.object(cli, "read_icon_theme", side_effect=AssertionError("icons")), patch.object(cli, "read_loose_icons", side_effect=AssertionError("icons")), patch.object(cli.subprocess, "run", side_effect=AssertionError("spawn")):
            self.assertEqual(cli.launcher_main([]), 0)
        ipc.assert_called_once_with("toggle", json.dumps({"width": 644, "minHeight": 350, "maxHeight": 350, "prompt": "Search…"}))

    def test_launcher_cold_start_double_checks_lock_and_uses_no_duplicate(self):
        unavailable = subprocess.CompletedProcess([], 1, "", "not ready")
        ready = subprocess.CompletedProcess([], 0, "ready\n", "")
        opened = subprocess.CompletedProcess([], 0, "opened\n", "")
        with patch.object(cli, "launcher_ipc", side_effect=[unavailable, unavailable, ready, opened]) as ipc, patch.object(cli, "read_palette", return_value={"base": "#000"}) as palette, patch.object(cli, "read_icon_theme", return_value="fixture") as theme, patch.object(cli, "read_loose_icons", return_value={"app": "file:///app"}) as icons, patch.object(cli.subprocess, "run", return_value=ready) as spawn:
            self.assertEqual(cli.launcher_main(["--width", "700"]), 0)
        palette.assert_called_once(); theme.assert_called_once(); icons.assert_called_once()
        command = ["quickshell", "--daemonize", "--no-duplicate", "--path", str(cli.LAUNCHER)]
        spawn.assert_called_once()
        self.assertEqual(spawn.call_args.args[0], command)
        self.assertEqual(json.loads(spawn.call_args.kwargs["env"]["QS_LAUNCHER_REQUEST"])["width"], 700)
        self.assertEqual(ipc.call_args_list[0], call("toggle", ANY))
        self.assertEqual(ipc.call_args_list[1], call("toggle", ANY))
        self.assertEqual(ipc.call_args_list[2], call("ping"))
        self.assertEqual(ipc.call_args_list[3], call("toggle", ANY))

    def test_launcher_lock_recheck_avoids_duplicate_boot(self):
        with patch.object(cli, "launcher_ipc", side_effect=[subprocess.CompletedProcess([], 1), subprocess.CompletedProcess([], 0, "opened\n")]) as ipc, patch.object(cli.subprocess, "run") as spawn, patch.object(cli, "read_palette") as palette:
            self.assertEqual(cli.launcher_main([]), 0)
        self.assertEqual(ipc.call_count, 2)
        spawn.assert_not_called(); palette.assert_not_called()

    def test_launcher_startup_failures_surface(self):
        cases = (
            ("daemon failure", [subprocess.CompletedProcess([], 1), subprocess.CompletedProcess([], 1)], subprocess.CompletedProcess([], 3, "out", "err"), "startup failed: errout"),
            ("readiness failure", [subprocess.CompletedProcess([], 1), subprocess.CompletedProcess([], 1), subprocess.CompletedProcess([], 1, "out", "err")], subprocess.CompletedProcess([], 0), "IPC did not become ready"),
        )
        for name, ipc_responses, spawn_result, message in cases:
            error = io.StringIO()
            with self.subTest(name=name), patch.object(cli, "launcher_ipc", side_effect=ipc_responses), patch.object(cli.subprocess, "run", return_value=spawn_result), patch.object(cli, "read_palette", return_value={}), patch.object(cli, "read_icon_theme", return_value="hicolor"), patch.object(cli, "read_loose_icons", return_value={}), patch.object(cli.time, "monotonic", side_effect=[0, 0, 4]), contextlib.redirect_stderr(error):
                self.assertEqual(cli.launcher_main([]), 2)
            self.assertIn(message, error.getvalue())

    def test_ipc_timeout_is_not_retried(self):
        with patch.object(cli, "launcher_ipc", side_effect=subprocess.TimeoutExpired("quickshell", 2)) as ipc, contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(cli.launcher_main([]), 2)
        ipc.assert_called_once()

    def test_successful_ipc_error_output_does_not_spawn_or_retry(self):
        cases = (
            ("toggle", [], "operation failed\n"),
            ("stop", ["stop"], "missing handler\n"),
        )
        for name, flags, output in cases:
            error = io.StringIO()
            with self.subTest(name=name), patch.object(cli, "launcher_ipc", return_value=subprocess.CompletedProcess([], 0, output, "")) as ipc, patch.object(cli.subprocess, "run") as spawn, patch.object(cli, "read_palette") as palette, contextlib.redirect_stderr(error):
                self.assertEqual(cli.launcher_main(flags), 2)
                self.assertIn("not acknowledged", error.getvalue())
                ipc.assert_called_once()
                spawn.assert_not_called()
                palette.assert_not_called()

    def test_warmup_and_stop_route_to_ipc_without_bootstrapping(self):
        for name, flags, method, acknowledgement in (("start", ["start"], "ping", "ready\n"), ("stop", ["stop"], "quit", "stopping\n")):
            with self.subTest(name=name), patch.object(cli, "launcher_ipc", return_value=subprocess.CompletedProcess([], 0, acknowledgement)) as ipc, patch.object(cli.subprocess, "run") as spawn:
                self.assertEqual(cli.launcher_main(flags), 0)
                ipc.assert_called_once_with(method, None)
                spawn.assert_not_called()

    def test_launch_helper_validates_ids_and_never_uses_shell(self):
        invalid = ("", "../bad.desktop", "--help", "bad\tid", "bad/name")
        for desktop_id in invalid:
            with self.subTest(desktop_id=desktop_id), self.assertRaisesRegex(ValueError, "invalid desktop ID"):
                cli.launch_application(desktop_id)
        desktop_id = "org.example.Editor;not-a-command.desktop"
        with patch.object(cli, "run_owned", return_value=subprocess.CompletedProcess([], 0)) as run:
            cli.launch_application(desktop_id)
        run.assert_called_once_with(["uwsm-app", "-t", "scope", "--", "systemd-cat", "--identifier=harmony-launcher", "--", "gtk-launch", "--", desktop_id], start_new_session=True, stdin=subprocess.DEVNULL, stdout=cli.sys.stderr, timeout=15)

    def test_launch_timeouts_and_failures_surface(self):
        cases = ((subprocess.TimeoutExpired("uwsm-app", 15), "may have started"), (FileNotFoundError("uwsm-app"), "cannot launch"), (subprocess.CompletedProcess([], 3), "status 3"))
        for result, message in cases:
            with self.subTest(result=type(result).__name__), patch.object(cli, "run_owned", side_effect=result if isinstance(result, BaseException) else None, return_value=None if isinstance(result, BaseException) else result) as run:
                with self.assertRaisesRegex(ValueError, message):
                    cli.launch_application("org.example.Editor")
                run.assert_called_once()

    def test_search_files_reads_one_json_request_from_stdin(self):
        calls = []

        def search(query):
            calls.append(query)
            return {"status": "ok", "rows": []}

        module = type(sys)("file_search")
        module.search = search
        output = io.StringIO()
        with patch.dict(sys.modules, {"file_search": module}), patch.object(cli.sys, "stdin", io.StringIO('{"query":"report"}\n')), contextlib.redirect_stdout(output):
            self.assertEqual(cli.launcher_main(["--search-files"]), 0)
        self.assertEqual(calls, ["report"])
        self.assertEqual(json.loads(output.getvalue()), {"status": "ok", "rows": []})
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            cli.parse_launcher_args(["--search-files", "report"])

    def test_calculate_reads_json_stdin_without_putting_query_on_argv(self):
        calls = []

        def evaluate(query):
            calls.append(query)
            return {"status": "ok", "rows": [{"value": "4"}]}

        module = type(sys)("calculator")
        module.evaluate = evaluate
        output = io.StringIO()
        with patch.dict(sys.modules, {"calculator": module}), patch.object(cli.sys, "stdin", io.StringIO('{"query":"2+2"}\n')), contextlib.redirect_stdout(output):
            self.assertEqual(cli.launcher_main(["--calculate"]), 0)
        self.assertEqual(calls, ["2+2"])
        self.assertEqual(json.loads(output.getvalue()), {"status": "ok", "rows": [{"value": "4"}]})
        for argv in (["--calculate", "2+2"], ["start", "--calculate"], ["--calculate", "--search-files"]):
            with self.subTest(argv=argv), contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                cli.parse_launcher_args(argv)

    def test_search_contents_routes_private_request_and_rejects_other_actions(self):
        module = type(sys)("file_search")
        module.search = Mock(return_value={"status": "ok", "rows": []})
        output = io.StringIO()
        with patch.dict(sys.modules, {"file_search": module}), patch.object(cli.sys, "stdin", io.StringIO('{"query":"neutralword"}\n')), contextlib.redirect_stdout(output):
            self.assertEqual(cli.launcher_main(["--search-contents"]), 0)
        module.search.assert_called_once_with("neutralword", content=True)
        self.assertEqual(json.loads(output.getvalue()), {"status": "ok", "rows": []})
        for argv in (["start", "--search-contents"], ["--search-contents", "--calculate"], ["--search-contents", "--search-files"], ["--search-contents", "neutralword"]):
            with self.subTest(argv=argv), contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                cli.parse_launcher_args(argv)

    def test_search_files_rejects_bad_requests_without_querying(self):
        cases = ("", "not json\n", "[]\n", '{"query": 4}\n')
        for request in cases:
            with self.subTest(request=request):
                output = io.StringIO()
                with patch.object(cli.sys, "stdin", io.StringIO(request)), contextlib.redirect_stdout(output):
                    self.assertEqual(cli.search_files(), 0)
                self.assertEqual(json.loads(output.getvalue()), {
                    "status": "error", "rows": [], "message": "Invalid file-search request."
                })

    def test_open_file_requires_absolute_path_and_uses_bounded_gio_handoff(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            regular = root / "report with spaces.txt"
            regular.write_text("fixture")
            for filename in ("relative", "/invalid\0path"):
                with self.subTest(filename=filename), patch.object(cli, "run_owned") as run:
                    with self.assertRaisesRegex(ValueError, "path is invalid"):
                        cli.open_file(filename)
                    run.assert_not_called()
            with patch.object(cli, "run_owned", return_value=subprocess.CompletedProcess([], 0)) as run, patch.object(Path, "stat", side_effect=AssertionError("unbounded stat")):
                cli.open_file(str(regular))
            run.assert_called_once_with(
                ["uwsm-app", "-t", "scope", "--", "systemd-cat", "--identifier=harmony-launcher", "--", "gio", "open", "--", regular.as_uri()],
                start_new_session=True, stdin=subprocess.DEVNULL, stdout=cli.sys.stderr, timeout=15,
            )

    def test_open_file_rejects_stale_paths_and_surfaces_handoff_failures(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "stale"
            path.write_text("fixture")
            path.unlink()
            with patch.object(cli, "run_owned", return_value=subprocess.CompletedProcess([], 2)) as run, self.assertRaisesRegex(ValueError, "status 2"):
                cli.open_file(str(path))
            run.assert_called_once()
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "present"
            path.write_text("fixture")
            for result, message in ((subprocess.TimeoutExpired("gio", 15), "may have started"), (subprocess.CompletedProcess([], 4), "status 4")):
                with self.subTest(result=type(result).__name__), patch.object(cli, "run_owned", side_effect=result if isinstance(result, BaseException) else None, return_value=None if isinstance(result, BaseException) else result):
                    with self.assertRaisesRegex(ValueError, message):
                        cli.open_file(str(path))

    def test_runtime_lock_lifecycle_and_symlink_protection(self):
        with cli.application_instance(True) as first:
            self.assertTrue(first)
            with cli.application_instance(True) as second:
                self.assertFalse(second)
        with cli.application_instance(True) as reopened:
            self.assertTrue(reopened)
        runtime = Path(os.environ["XDG_RUNTIME_DIR"])
        target = runtime / "untouched"
        target.write_text("unchanged")
        (runtime / "harmony-launcher.lock").unlink()
        (runtime / "harmony-launcher.lock").symlink_to(target)
        with self.assertRaises(OSError):
            with cli.application_instance(True):
                pass
        self.assertEqual(target.read_text(), "unchanged")


@unittest.skipUnless(shutil.which("quickshell"), "quickshell is not installed")
class ResidentLauncherIpcIntegrationTests(unittest.TestCase):
    """Exercise the resident IPC daemon without creating a PanelWindow."""

    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="qs-dmenu-ipc-")
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.runtime = self.root / "runtime"
        self.runtime.mkdir(mode=0o700)
        self.launcher = self.root / "Launcher.qml"
        shutil.copyfile(Path(__file__).parents[1] / "LauncherState.qml", self.root / "LauncherState.qml")
        production = (Path(__file__).parents[1] / "Launcher.qml").read_text()
        shutdown_state = production[production.index("    property var launchQueue:"):production.index("    // A prefix parser")]
        ipc = production[production.index("    IpcHandler {"):production.index("    function chooseApplication(")]
        ipc = ipc.replace('target: "launcher"', '''target: "launcher"
        function nestStop(): void { root.reenterStop = true; }
        function holdHandoff(): void { root.handoffActive = true; }
        function releaseHandoff(): void { root.handoffActive = false; root.maybeQuit(); }''', 1)
        shutdown = production[production.index("    function stop(): string {"):production.index("    // Keep the existing bounded UWSM/GTK handoff")]
        self.launcher.write_text(
            "import QtQuick\nimport QtTest\nimport Quickshell\nimport Quickshell.Io\n"
            "Scope { id: root\n"
            "  readonly property var initialRequest: JSON.parse(Quickshell.env(\"QS_LAUNCHER_REQUEST\"))\n"
            "  TestCase { id: eventPump; when: false }\n"
            "  LauncherState { id: state; initialRequest: root.initialRequest\n"
            # Process queued callbacks during cancellation, before stop() returns.
            "    onOpenedChanged: { if (!opened && root.stopping) {\n"
            "      if (root.reenterStop) root.stop();\n"
            "      eventPump.wait(20);\n"
            "    } }\n"
            "  }\n"
            "  readonly property var launcherState: state\n"
            + shutdown_state +
            "  property bool reenterStop: false\n"
            "  QtObject { id: fileSearch; property bool busy: state.opened && !root.stopping\n"
            "    onBusyChanged: { if (!busy && root.stopping) root.maybeQuit(); }\n"
            "  }\n"
            "  QtObject { id: contentSearch; property bool busy: false }\n"
            "  QtObject { id: calculator; property bool busy: false }\n"
            "  QtObject { id: launchError; property bool running: false }\n"
            + ipc + shutdown +
            "  Timer { interval: 60000; running: true; repeat: true }\n"
            "}\n"
        )
        self.environment = patch.dict(os.environ, {
            "XDG_RUNTIME_DIR": str(self.runtime),
            "XDG_CACHE_HOME": str(self.root / "cache"),
            "XDG_STATE_HOME": str(self.root / "state"),
            "XDG_CONFIG_HOME": str(self.root / "config"),
            "QT_QPA_PLATFORM": "offscreen",
            "QT_QUICK_BACKEND": "software",
        })
        self.environment.start()
        self.addCleanup(self.environment.stop)
        self.launcher_patch = patch.object(cli, "LAUNCHER", self.launcher)
        self.launcher_patch.start()
        self.addCleanup(self.launcher_patch.stop)
        self.addCleanup(self.stop_daemon)

    def daemon_pids(self):
        result = subprocess.run(["quickshell", "list", "--all", "--json"], capture_output=True, text=True, check=True)
        if not result.stdout.strip():
            return []
        try:
            instances = json.loads(result.stdout)
        except json.JSONDecodeError:
            if "Could not open config file" in result.stdout or result.stdout.strip() == "No running instances.":
                return []
            raise AssertionError("quickshell list returned invalid JSON: " + result.stdout)
        return sorted(instance["pid"] for instance in instances if instance.get("config_path") == str(self.launcher))

    def stop_daemon(self):
        try:
            response = cli.launcher_ipc("quit")
            if response.returncode == 0 and response.stdout.strip() != "stopping":
                self.fail("fixture quit acknowledgement was not returned")
        except (OSError, subprocess.TimeoutExpired):
            pass
        deadline = time.monotonic() + 3
        while self.daemon_pids() and time.monotonic() < deadline:
            time.sleep(0.025)
        if self.daemon_pids():
            self.fail("private fixture daemon did not stop")

    def test_open_close_start_and_stop_keep_one_windowless_daemon(self):
        self.assertEqual(cli.launcher_main(["start"]), 0)
        pids = self.daemon_pids()
        self.assertEqual(len(pids), 1)
        daemon_pid = pids[0]
        self.assertEqual(cli.launcher_ipc("isOpen").stdout.strip(), "false")

        self.assertEqual(cli.launcher_main([]), 0)  # open
        self.assertEqual(cli.launcher_ipc("isOpen").stdout.strip(), "true")
        self.assertEqual(self.daemon_pids(), [daemon_pid])
        self.assertEqual(cli.launcher_main([]), 0)  # close
        self.assertEqual(cli.launcher_ipc("isOpen").stdout.strip(), "false")
        self.assertEqual(cli.launcher_main(["start"]), 0)
        self.assertEqual(self.daemon_pids(), [daemon_pid])  # start remains hidden
        self.assertEqual(cli.launcher_main(["stop"]), 0)
        deadline = time.monotonic() + 3
        while self.daemon_pids() and time.monotonic() < deadline:
            time.sleep(0.025)
        self.assertEqual(self.daemon_pids(), [])

    def test_visible_stop_acknowledges_before_reentrant_cleanup_can_quit(self):
        self.assert_visible_stop_acknowledges(nested=False)

    def test_nested_stop_acknowledges_before_outer_cleanup_can_quit(self):
        self.assert_visible_stop_acknowledges(nested=True)

    def assert_visible_stop_acknowledges(self, *, nested):
        self.assertEqual(cli.launcher_main([]), 0)
        self.assertEqual(cli.launcher_ipc("isOpen").stdout.strip(), "true")
        if nested:
            self.assertEqual(cli.launcher_ipc("nestStop").returncode, 0)
        response = cli.launcher_ipc("quit")
        self.assertEqual(response.returncode, 0, response.stderr)
        self.assertEqual(response.stdout.strip(), "stopping", response.stderr)

    def test_stop_acknowledges_but_waits_for_active_handoff(self):
        self.assertEqual(cli.launcher_main([]), 0)
        pids = self.daemon_pids()
        try:
            self.assertEqual(cli.launcher_ipc("holdHandoff").returncode, 0)
            self.assertEqual(cli.launcher_main(["stop"]), 0)
            self.assertEqual(cli.launcher_ipc("isOpen").stdout.strip(), "false")
            self.assertEqual(self.daemon_pids(), pids)
        finally:
            release = cli.launcher_ipc("releaseHandoff")
        self.assertEqual(release.returncode, 0, release.stderr)
        deadline = time.monotonic() + 3
        while self.daemon_pids() and time.monotonic() < deadline:
            time.sleep(0.025)
        self.assertEqual(self.daemon_pids(), [])


class PickerProcessTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name)
        self.marker = self.path / "started.json"
        fake = self.path / "quickshell"
        fake.write_text("#!/usr/bin/env python3\nimport json, os, time\nfrom pathlib import Path\nrequest = Path(os.environ['QS_DMENU_REQUEST'])\nPath(os.environ['TEST_MARKER']).write_text(json.dumps({'pid': os.getpid(), 'request': str(request)}))\nif os.environ.get('TEST_WAIT'): time.sleep(30)\nelse: Path(os.environ['QS_DMENU_RESPONSE']).write_text(json.dumps({'accepted': True, 'text': 'one'}))\n")
        fake.chmod(0o700)
        self.env = os.environ | {"PATH": str(self.path) + os.pathsep + os.environ["PATH"], "TEST_MARKER": str(self.marker), "PYTHONDONTWRITEBYTECODE": "1", "XDG_RUNTIME_DIR": str(self.path)}
        self.command = [sys.executable, str(Path.home() / ".local/bin/qs-dmenu")]

    def test_hangup_reaps_child_and_removes_invocation_files(self):
        with subprocess.Popen(self.command, env=self.env | {"TEST_WAIT": "1"}, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as process:
            assert process.stdin is not None
            process.stdin.write(b"one\n")
            process.stdin.close()
            process.stdin = None
            deadline = time.monotonic() + 5
            while not self.marker.exists() and time.monotonic() < deadline: time.sleep(0.01)
            self.assertTrue(self.marker.exists(), "fake picker never started")
            child = json.loads(self.marker.read_text())
            process.send_signal(signal.SIGHUP)
            output, error = process.communicate(timeout=5)
            self.assertEqual((process.returncode, output), (130, b""), error)
            self.assertFalse(Path(child["request"]).parent.exists())
            with self.assertRaises(ProcessLookupError): os.kill(child["pid"], 0)

    def test_closed_stdout_reports_error_without_shutdown_traceback(self):
        read_fd, write_fd = os.pipe()
        os.close(read_fd)
        try:
            process = subprocess.run(self.command, input=b"one\n", env=self.env, stdout=write_fd, stderr=subprocess.PIPE, timeout=5)
        finally:
            os.close(write_fd)
        self.assertEqual(process.returncode, 2)
        self.assertIn(b"stdout pipe closed", process.stderr)
        self.assertNotIn(b"Exception ignored", process.stderr)
        child = json.loads(self.marker.read_text())
        self.assertFalse(Path(child["request"]).parent.exists())


if __name__ == "__main__":
    unittest.main()
