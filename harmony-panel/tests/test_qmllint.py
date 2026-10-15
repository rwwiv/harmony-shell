"""Metadata correction must preserve strict missing-property diagnostics."""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import qmllint


def core_metadata():
    blocks = []
    for name, members in qmllint.COLLISIONS.items():
        properties = "".join(
            f'        Property {{ name: "{member}"; type: "int" }}\n'
            for member in sorted(members)
        )
        blocks.append(f'    Component {{\n        name: "{name}"\n{properties}    }}\n')
    return "Module {\n" + "".join(blocks) + "}\n"


class QmlLintTests(unittest.TestCase):
    def test_standalone_lint_creates_temporary_root_and_cleans_import_tree(self):
        with tempfile.TemporaryDirectory(
            prefix="harmony-lint-test-", dir="/tmp/opencode"
        ) as directory:
            temporary = Path(directory) / "missing-root"
            with patch.object(qmllint, "TEMP_ROOT", temporary):
                self.assertEqual(qmllint.main(["--version"]), 0)
            self.assertTrue(temporary.is_dir())
            self.assertEqual(list(temporary.iterdir()), [])

    def test_missing_concrete_provider_member_rejects_correction(self):
        with self.assertRaisesRegex(ValueError, "QuickshellScreenInfo"):
            qmllint.concrete_types(
                core_metadata().replace('name: "width"', 'name: "unrelated"')
            )

    def test_only_proven_opaque_collisions_are_removed(self):
        with tempfile.TemporaryDirectory(
            prefix="harmony-lint-test-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            installed = root / "installed"
            installed.mkdir()
            (installed / "quickshell-core.qmltypes").write_text(core_metadata())
            (installed / "qmldir").write_text(
                "module Quickshell\ntypeinfo quickshell-core.qmltypes\n"
            )
            child = installed / "Child"
            child.mkdir()
            (child / "qmldir").write_text(
                "module Quickshell.Child\ndepends Quickshell\n"
            )
            unknown = '    Component { isTypeOpaque: true; name: "Unrelated"; accessSemantics: "value" }\n'
            collision = '    Component { isTypeOpaque: true; name: "Margins"; accessSemantics: "value" }\n'
            (child / "child.qmltypes").write_text(
                "Module {\n" + collision + unknown + "}\n"
            )
            destination = root / "imports"
            with patch.object(qmllint, "QUICKSHELL", installed):
                qmllint.prepare_imports(destination)
            self.assertEqual(
                (destination / "Quickshell/Child/child.qmltypes").read_text(),
                "Module {\n" + unknown + "}\n",
            )
            self.assertEqual(
                (destination / "Quickshell/quickshell-core.qmltypes").read_text(),
                core_metadata(),
            )
            self.assertFalse((destination / "Quickshell/Child/qmldir").is_symlink())

    def test_real_unknown_member_still_fails_strict_lint(self):
        with tempfile.TemporaryDirectory(
            prefix="harmony-lint-test-", dir="/tmp/opencode"
        ) as directory:
            source = Path(directory) / "Probe.qml"
            valid = "import QtQuick\nimport Quickshell\nQtObject { property ShellScreen target; property int value: target ? target.width : 0 }\n"
            source.write_text(valid)
            command = [
                sys.executable,
                "-B",
                str(Path(qmllint.__file__)),
                "-W",
                "0",
                str(source),
            ]
            result = subprocess.run(
                command, capture_output=True, text=True, timeout=30, check=False
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            source.write_text(
                valid.replace("target.width", "target.notARealScreenMember")
            )
            result = subprocess.run(
                command, capture_output=True, text=True, timeout=30, check=False
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("notARealScreenMember", result.stdout + result.stderr)
            self.assertIn("[missing-property]", result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
