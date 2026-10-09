"""Bounded, expression-only Numbat evaluation with a launcher-owned offline profile."""

import os
from pathlib import Path
import re
import subprocess
import sys
import tomllib

TIMEOUT = 0.750
MAX_QUERY = 512
MAX_RESULT = 4096
PROFILE_PARENT = Path(__file__).resolve().parent / "calculator"
ARGV = [
    "numbat", "--no-init", "--color", "never", "--pretty-print", "never",
    "--intro-banner", "off", "/dev/stdin",
]
FUNCTIONS = frozenset({
    "sqrt", "cbrt", "sin", "cos", "tan", "asin", "acos", "atan", "atan2",
    "ln", "log", "log10", "log2", "exp", "abs", "floor", "ceil", "round",
    "min", "max",
})
DECLARATIONS = {"use", "let", "fn", "unit", "struct"}
TEMPERATURES = {"°C", "°F", "celsius", "fahrenheit", "degree_celsius", "degree_fahrenheit"}
TOKEN = re.compile(
    r"\s+|(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?"
    r"|°[CF]?|[^\W\d]\w*|->|[+*/^%(),!\-]"
)
IDENTIFIER = re.compile(r"(?:°[CF]?|[^\W\d]\w*)\Z")
NONFINITE = re.compile(r"(?<!\w)(?:nan|inf|infinity)(?!\w)|∞", re.IGNORECASE)
MESSAGES = {
    "unavailable": "Calculator is unavailable.",
    "timeout": "Calculation timed out.",
    "error": "Calculation failed.",
}


def _result(status, value=None):
    result = {"status": status, "rows": [] if value is None else [{"value": value}]}
    if status in MESSAGES:
        result["message"] = MESSAGES[status]
    return result


def _diagnostic(operation):
    # Never include queries, child stderr, or exception messages.
    print(f"calculator: operation={operation}", file=sys.stderr)


def _expression(query):
    if not isinstance(query, str) or not query.strip() or len(query) > MAX_QUERY:
        return None
    if any(not char.isprintable() for char in query):
        return None
    query = query.translate(str.maketrans({"×": "*", "÷": "/", "−": "-", "→": "->"}))
    tokens = []
    position = 0
    for match in TOKEN.finditer(query):
        if match.start() != position:
            return None
        position = match.end()
        if not match.group().isspace():
            tokens.append(match.group())
    if position != len(query) or not tokens:
        return None
    for index, token in enumerate(tokens):
        if token in DECLARATIONS:
            return None
        if token == "(" and index:
            previous = tokens[index - 1]
            if previous == ")" or (
                IDENTIFIER.fullmatch(previous) and previous not in FUNCTIONS and previous != "to"
            ):
                return None
    # Numbat's conversion operator can call arbitrary functions. Force ordinary
    # targets to be quantities, not function values; offset temperatures are special.
    conversions = [index for index, token in enumerate(tokens) if token in {"->", "to"}]
    if conversions:
        if len(conversions) != 1:
            return None
        index = conversions[0]
        left, right = tokens[:index], tokens[index + 1:]
        if not left or not right:
            return None
        depth = 0
        for token in left:
            depth += (token == "(") - (token == ")")
            if depth < 0:
                return None
        if depth != 0:
            return None
        target = " ".join(right)
        if target not in TEMPERATURES:
            target = f"(1 * ({target}))"
        return f"{' '.join(left)} -> {target}"
    return " ".join(tokens)


def _validate_profile():
    with (PROFILE_PARENT / "numbat" / "config.toml").open("rb") as stream:
        profile = tomllib.load(stream)
    # Reject additional settings too: validation must cover everything Numbat reads.
    if profile != {
        "exchange-rates": {"fetching-policy": "never"},
        "formatting": {"significant-digits": 12, "digit-separator": ""},
    } or type(profile["formatting"]["significant-digits"]) is not int:
        raise ValueError("invalid offline profile")


def _kill_and_reap(process):
    try:
        process.kill()
    except ProcessLookupError:
        pass
    finally:
        process.wait()


def _response(output):
    if len(output) > MAX_RESULT:
        _diagnostic("result-size")
        return _result("error")
    value = output.removesuffix("\n")
    if not value or NONFINITE.search(value):
        return _result("invalid")
    if not all(char.isprintable() for char in value):
        _diagnostic("result-format")
        return _result("error")
    # Function values, booleans, and other non-quantity results are not actionable.
    if not re.match(r"^[+\-−]?(?:[0-9]|\.[0-9])", value):
        return _result("invalid")
    return _result("ok", value)


def evaluate(query: str) -> dict:
    expression = _expression(query)
    if expression is None:
        return _result("invalid")
    try:
        _validate_profile()
    except (OSError, ValueError):
        _diagnostic("offline-profile")
        return _result("unavailable")
    environment = os.environ.copy()
    environment["XDG_CONFIG_HOME"] = str(PROFILE_PARENT)
    try:
        with subprocess.Popen(
            ARGV, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            text=True, encoding="utf-8", env=environment, cwd=PROFILE_PARENT,
        ) as process:
            try:
                output, _ = process.communicate(expression, timeout=TIMEOUT)
            except subprocess.TimeoutExpired:
                _kill_and_reap(process)
                _diagnostic("evaluate-timeout")
                return _result("timeout")
            except BaseException:
                _kill_and_reap(process)
                raise
            if process.returncode < 0:
                _diagnostic("evaluate-signal")
                return _result("error")
            if process.returncode == 1:
                return _result("invalid")
            if process.returncode != 0:
                _diagnostic("evaluate-exit")
                return _result("error")
        return _response(output)
    except FileNotFoundError:
        _diagnostic("executable-missing")
        return _result("unavailable")
    except (OSError, UnicodeError):
        _diagnostic("evaluate-io")
        return _result("error")
