#!/usr/bin/env python3
"""Check source syntax without importing helpers or starting desktop services."""

import ast
import os
from pathlib import Path
import shutil
import subprocess
import sys


def main():
    root = Path(__file__).resolve().parents[1]
    formatter = os.environ.get("QMLFORMAT") or shutil.which("qmlformat6")
    if not formatter and Path("/usr/lib/qt6/bin/qmlformat").is_file():
        formatter = "/usr/lib/qt6/bin/qmlformat"
    formatter = formatter or shutil.which("qmlformat")
    if formatter is None:
        print("check: Qt 6 qmlformat is required (Arch: qt6-declarative)", file=sys.stderr)
        return 2
    try:
        version = subprocess.run([formatter, "--version"], check=True,
                                 capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.SubprocessError) as error:
        print(f"check: cannot identify qmlformat: {error}", file=sys.stderr)
        return 2
    if "qmlformat 6." not in version.stdout:
        print("check: QMLFORMAT must select Qt 6 qmlformat, not the Qt 5 tool", file=sys.stderr)
        return 2
    lua = shutil.which("luac")
    if lua is None:
        print("check: luac is required (Arch: lua)", file=sys.stderr)
        return 2
    counts = {"Python": 0, "shell": 0, "QML": 0, "Lua": 0}
    failed = False
    for path in sorted(root.rglob("*")):
        relative = path.relative_to(root)
        if relative.parts[0] in {"pkg", "src"} or any(part.startswith(".") or part in {"__pycache__", "dist", "build"}
               for part in relative.parts) or not path.is_file():
            continue
        try:
            with path.open("rb") as stream:
                first_line = stream.readline(256)
            if path.suffix == ".py" or (relative.parts[0] == "bin" and b"python" in first_line):
                ast.parse(path.read_bytes(), filename=str(relative))
                counts["Python"] += 1
            elif path.name == "PKGBUILD" or path.suffix == ".sh" or (relative.parts[0] == "bin" and first_line.startswith(b"#!") and b"sh" in first_line):
                interpreter = "bash" if path.name == "PKGBUILD" or b"bash" in first_line else "sh"
                subprocess.run([interpreter, "-n", str(path)], check=True, timeout=15)
                counts["shell"] += 1
            elif path.suffix == ".qml":
                subprocess.run([formatter, "--normalize", str(path)], check=True,
                               stdout=subprocess.DEVNULL, timeout=30)
                counts["QML"] += 1
            elif path.suffix == ".lua":
                subprocess.run([lua, "-p", str(path)], check=True, timeout=15)
                counts["Lua"] += 1
        except (OSError, SyntaxError, subprocess.SubprocessError) as error:
            print(f"check: {relative}: {error}", file=sys.stderr)
            failed = True
    print("Syntax checked: " + ", ".join(f"{count} {name}" for name, count in counts.items()))
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
