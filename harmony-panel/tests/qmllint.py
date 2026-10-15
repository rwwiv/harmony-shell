"""Lint against Quickshell's concrete metadata, not conflicting opaque stubs."""

import re
import subprocess
import sys
import tempfile
from pathlib import Path

QT_IMPORTS = Path("/usr/lib/qt6/qml")
QUICKSHELL = QT_IMPORTS / "Quickshell"
TEMP_ROOT = Path("/tmp/opencode")
SHARED_QMLDIR = Path(__file__).resolve().parents[2] / "components/qmldir"
COLLISIONS = {
    "Margins": {"left", "right", "top", "bottom"},
    "PendingRegion": {"item"},
    "QuickshellScreenInfo": {"width", "height"},
    "UntypedObjectModel": {"values"},
}
COMPONENT = re.compile(
    r"^    Component \{.*?(?=^    Component \{|^\}$)", re.MULTILINE | re.DOTALL
)
OPAQUE = re.compile(
    r'^    Component \{ isTypeOpaque: true; name: "([^"]+)"; '
    r'accessSemantics: "value" \}\n',
    re.MULTILINE,
)


def concrete_types(source):
    """Require the actual provider's members before replacing forward stubs."""
    definitions = {}
    for block in COMPONENT.findall(source):
        name = re.search(r'^        name: "([^"]+)"$', block, re.MULTILINE)
        if name and "isTypeOpaque: true" not in block:
            definitions[name[1]] = set(
                re.findall(r'Property\s*\{\s*name: "([^"]+)"', block)
            )
    for name, members in COLLISIONS.items():
        if not members <= definitions.get(name, set()):
            raise ValueError(f"Quickshell core metadata lacks concrete {name} members")


def prepare_imports(destination):
    concrete_types((QUICKSHELL / "quickshell-core.qmltypes").read_text())
    for source in QUICKSHELL.rglob("*"):
        if not source.is_file():
            continue
        target = destination / "Quickshell" / source.relative_to(QUICKSHELL)
        target.parent.mkdir(parents=True, exist_ok=True)
        if source.suffix == ".qmltypes":
            # qmltyperegistrar emits local opaque forward declarations for
            # types already defined by the Quickshell core dependency. Qt 6.12
            # resolves those instead of the concrete provider. Remove only the
            # four proven collisions, preserving every real type/member.
            target.write_text(
                OPAQUE.sub(
                    lambda match: "" if match[1] in COLLISIONS else match[0],
                    source.read_text(),
                )
            )
        elif source.name == "qmldir":
            # A symlinked qmldir resolves typeinfo relative to the installed
            # directory, bypassing the corrected sibling metadata.
            target.write_text(source.read_text())
        else:
            target.symlink_to(source)


def main(arguments):
    try:
        TEMP_ROOT.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(
            prefix="harmony-qmllint-", dir=TEMP_ROOT
        ) as temporary:
            prepare_imports(Path(temporary))
            # --bare prevents default paths taking priority over the corrected
            # metadata. Explicit -I paths are searched in command-line order.
            shared = Path("components/qmldir")
            if not shared.is_file():
                shared = SHARED_QMLDIR
            result = subprocess.run(
                [
                    "/usr/lib/qt6/bin/qmllint",
                    "--bare",
                    "-I",
                    temporary,
                    "-I",
                    str(QT_IMPORTS),
                    "-i",
                    str(shared),
                    *arguments,
                ],
                timeout=120,
                check=False,
            )
            return result.returncode
    except (OSError, ValueError, subprocess.TimeoutExpired) as error:
        print(f"qmllint metadata preparation failed: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
