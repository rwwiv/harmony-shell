import contextlib
import importlib.util
import io
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch


MODULE = Path(__file__).resolve().parents[1] / "calculator.py"
spec = importlib.util.spec_from_file_location("calculator", MODULE)
assert spec is not None and spec.loader is not None
calculator = importlib.util.module_from_spec(spec)
spec.loader.exec_module(calculator)


class CalculatorTests(unittest.TestCase):
    def setUp(self):
        self.stderr = io.StringIO()
        self.enterContext(contextlib.redirect_stderr(self.stderr))

    def process(self, output="42\n", returncode=0):
        process = Mock(returncode=returncode)
        process.__enter__ = Mock(return_value=process)
        process.__exit__ = Mock(return_value=False)
        process.communicate.return_value = (output, None)
        return process

    def test_disallowed_input_never_spawns(self):
        queries = [
            None, "", " ", "1" * 513, "1\0", "1\n2", "1\r2", "1\u20282",
            "1\ud800", "1;2", "\"hello\"", "'hello'", "`id`", "[1,2]", "{x: 1}",
            "use math", "let x = 2", "fn f() = 2", "unit foo", "struct Foo",
            "print(1)", "print (1)", "random()", "now()", "read_file(1)",
            "sum(1)", "(print)(1)", "(sin)(0)", "2 |> print", "1 # comment",
            "2 -> print(1)", "2 -> (print)(1)", "1 ->", "(1 -> m)",
        ]
        with patch.object(calculator.subprocess, "Popen") as popen:
            for query in queries:
                with self.subTest(query=query):
                    self.assertEqual(calculator.evaluate(query), {"status": "invalid", "rows": []})
            popen.assert_not_called()
        self.assertEqual(self.stderr.getvalue(), "")

    def test_stdin_argv_environment_and_deadline(self):
        process = self.process()
        with patch.dict(os.environ, {"XDG_CONFIG_HOME": "/personal/config"}), patch.object(
            calculator.subprocess, "Popen", return_value=process,
        ) as popen:
            self.assertEqual(calculator.evaluate("6 × 7"), {"status": "ok", "rows": [{"value": "42"}]})
        self.assertEqual(popen.call_args.args[0], [
            "numbat", "--no-init", "--color", "never", "--pretty-print", "never",
            "--intro-banner", "off", "/dev/stdin",
        ])
        options = popen.call_args.kwargs
        self.assertEqual(options["env"]["XDG_CONFIG_HOME"], str(calculator.PROFILE_PARENT))
        self.assertEqual(options["cwd"], calculator.PROFILE_PARENT)
        self.assertFalse(options.get("shell", False))
        self.assertEqual(options["stderr"], subprocess.DEVNULL)
        process.communicate.assert_called_once_with("6 * 7", timeout=0.750)

    def test_missing_malformed_or_unsafe_profile_fails_closed(self):
        with tempfile.TemporaryDirectory() as directory:
            parent = Path(directory)
            (parent / "numbat").mkdir()
            config = parent / "numbat" / "config.toml"
            valid = (calculator.PROFILE_PARENT / "numbat" / "config.toml").read_text()
            cases = [None, "[", "", valid.replace("never", "on-startup"),
                     valid.replace("never", "on-first-use"), valid.replace("12", "12.0"),
                     valid.replace("12", "6"), valid + "extra = 1\n"]
            with patch.object(calculator, "PROFILE_PARENT", parent), patch.object(
                calculator.subprocess, "Popen",
            ) as popen:
                for content in cases:
                    with self.subTest(content=content):
                        if content is not None:
                            config.write_text(content)
                        self.assertEqual(calculator.evaluate("2+2")["status"], "unavailable")
                popen.assert_not_called()
        self.assertNotIn("2+2", self.stderr.getvalue())

    def test_missing_binary_and_io_failures_have_generic_diagnostics(self):
        for exception, expected in [(FileNotFoundError("secret"), "unavailable"),
                                    (PermissionError("secret"), "error")]:
            with self.subTest(exception=exception), patch.object(
                calculator.subprocess, "Popen", side_effect=exception,
            ):
                response = calculator.evaluate("12345+1")
                self.assertEqual(response["status"], expected)
                self.assertEqual(response["rows"], [])
                self.assertNotIn("secret", str(response))
        self.assertNotIn("secret", self.stderr.getvalue())
        self.assertNotIn("12345", self.stderr.getvalue())

    def test_timeout_kills_and_reaps(self):
        process = self.process()
        process.communicate.side_effect = subprocess.TimeoutExpired("secret", 0.750)
        with patch.object(calculator.subprocess, "Popen", return_value=process):
            self.assertEqual(calculator.evaluate("2+2")["status"], "timeout")
        self.assertEqual([call[0] for call in process.method_calls], ["communicate", "kill", "wait"])
        self.assertNotIn("secret", self.stderr.getvalue())

    def test_cancellation_including_wrapper_sigterm_kills_and_reaps(self):
        class Terminated(BaseException):
            pass

        for exception in (KeyboardInterrupt, SystemExit, Terminated):
            for already_exited in (False, True):
                process = self.process()
                process.communicate.side_effect = exception()
                if already_exited:
                    process.kill.side_effect = ProcessLookupError()
                with self.subTest(exception=exception, already_exited=already_exited), patch.object(
                    calculator.subprocess, "Popen", return_value=process,
                ), self.assertRaises(exception):
                    calculator.evaluate("2+2")
                process.kill.assert_called_once_with()
                process.wait.assert_called_once_with()

    def test_invalid_child_exit_is_quiet_but_signal_is_an_error(self):
        with patch.object(calculator.subprocess, "Popen", return_value=self.process(returncode=1)):
            self.assertEqual(calculator.evaluate("1+"), {"status": "invalid", "rows": []})
        self.assertEqual(self.stderr.getvalue(), "")
        with patch.object(calculator.subprocess, "Popen", return_value=self.process(returncode=-9)):
            self.assertEqual(calculator.evaluate("1+1")["status"], "error")
        self.assertIn("operation=evaluate-signal", self.stderr.getvalue())
        with patch.object(calculator.subprocess, "Popen", return_value=self.process(returncode=101)):
            self.assertEqual(calculator.evaluate("1+1")["status"], "error")
        self.assertIn("operation=evaluate-exit", self.stderr.getvalue())

    def test_nonfinite_and_nonquantity_results_are_not_actionable(self):
        for output in ("NaN\n", "0 NaN\n", "inf\n", "-inf m\n", "∞\n", "1 ∞\n",
                       "Infinity\n", "true\n", "<function>\n", ""):
            with self.subTest(output=output), patch.object(
                calculator.subprocess, "Popen", return_value=self.process(output),
            ):
                self.assertEqual(calculator.evaluate("1+1"), {"status": "invalid", "rows": []})
        self.assertEqual(self.stderr.getvalue(), "")

    def test_multiline_ansi_control_and_oversized_results_fail(self):
        for output in ("1\n2\n", "Welcome\n1\n", "\x1b[31m1\x1b[0m\n", "1\0\n",
                       "1\r\n", "1" * (calculator.MAX_RESULT + 1)):
            with self.subTest(output=output[:30]), patch.object(
                calculator.subprocess, "Popen", return_value=self.process(output),
            ):
                self.assertEqual(calculator.evaluate("1+1")["status"], "error")


@unittest.skipUnless(shutil.which("numbat"), "Numbat is not installed")
class RealNumbatTests(unittest.TestCase):
    def test_dev_stdin_arithmetic_units_temperature_and_formatting(self):
        cases = {
            "2+3*4": "14", "(2+3)*4": "20", "2^3": "8", "1/3": "0.333333333333",
            "1000000+1": "1000001", "pi": "3.14159265359", "2 × 3 ÷ 2 − 1": "2",
            "1 m -> cm": "100 cm", "1 m to cm": "100 cm", "1 m → cm": "100 cm",
            "1 in -> cm": "2.54 cm", "36 km/h -> m/s": "10 m/s", "1e3 m -> km": "1 km",
            "25 °C -> °F": "77", "0 celsius -> K": "273.15 K",
        }
        for query, value in cases.items():
            with self.subTest(query=query):
                self.assertEqual(calculator.evaluate(query), {"status": "ok", "rows": [{"value": value}]})

    def test_fahrenheit_freezing_point_retains_numbat_precision(self):
        result = calculator.evaluate("32 °F -> °C")
        self.assertEqual(result["status"], "ok")
        self.assertEqual(len(result["rows"]), 1)
        self.assertAlmostEqual(float(result["rows"][0]["value"]), 0, delta=1e-10)

    def test_parenthesized_unit_conversion_targets(self):
        for query in ("30 km/h to (mi/h)", "30 km/h to ((mi/h))", "30 km/h -> (mi/h)"):
            with self.subTest(query=query):
                self.assertEqual(calculator.evaluate(query), {
                    "status": "ok", "rows": [{"value": "18.6411357671 mi/h"}],
                })

    def test_supported_default_math_calls(self):
        cases = {
            "sqrt(9)": "3", "cbrt(8)": "2", "sin(0)": "0", "cos(0)": "1", "tan(0)": "0",
            "asin(0)": "0", "acos(1)": "0", "atan(0)": "0", "atan2(0,1)": "0",
            "ln(1)": "0", "log(1)": "0", "log10(100)": "2", "log2(8)": "3",
            "exp(0)": "1", "abs(-2)": "2", "floor(1.2)": "1", "ceil(1.2)": "2",
            "round(1.2)": "1", "sqrt(abs(-9))": "3", "sin(30°)": "0.5",
        }
        for query, value in cases.items():
            with self.subTest(query=query):
                self.assertEqual(calculator.evaluate(query), {"status": "ok", "rows": [{"value": value}]})

    def test_partials_nonfinite_currency_and_function_conversion_are_quiet(self):
        stderr = io.StringIO()
        with contextlib.redirect_stderr(stderr):
            for query in ("1+", "sqrt(", "1 m -> unknown_unit", "1 m + 1 s", "sqrt(-1)",
                          "1/0", "0/0", "1 USD -> EUR", "2 -> print", "2 to print",
                          "2 -> (print)", "2 -> type", "min(1,2)", "max(1,2)",
                          "2 to (print)", "2 to ((print))", "2 to (print)(1)",
                          "2 to (print(1))", "2 to (type)", "2 to (sin)", "°(1)"):
                with self.subTest(query=query):
                    self.assertEqual(calculator.evaluate(query), {"status": "invalid", "rows": []})
        self.assertEqual(stderr.getvalue(), "")

    def test_no_init_and_personal_configuration_is_ignored(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            profile = root / "profile"
            (profile / "numbat").mkdir(parents=True)
            original = calculator.PROFILE_PARENT / "numbat" / "config.toml"
            (profile / "numbat" / "config.toml").write_bytes(original.read_bytes())
            (profile / "numbat" / "init.nbt").write_text('print("INIT MUST NOT RUN")\n')
            personal = root / "personal"
            (personal / "numbat").mkdir(parents=True)
            config = personal / "numbat" / "config.toml"
            config.write_text("invalid personal configuration")
            with patch.object(calculator, "PROFILE_PARENT", profile), patch.dict(
                os.environ, {"XDG_CONFIG_HOME": str(personal)},
            ):
                self.assertEqual(calculator.evaluate("2+2"), {"status": "ok", "rows": [{"value": "4"}]})
            self.assertEqual(config.read_text(), "invalid personal configuration")


if __name__ == "__main__":
    unittest.main()
